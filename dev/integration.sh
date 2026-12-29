#!/usr/bin/env bash
# 실제 Docker 명세: A를 정리해도 B의 전용 데이터와 두 작업의 공유 데이터는 유지된다.
set -euo pipefail
umask 077
fail() { echo "integration: $*" >&2; exit 1; }
for tool in git docker jq; do command -v "$tool" >/dev/null || fail "missing $tool"; done
[[ -z ${DOCKER_HOST:-} && -z ${DOCKER_CONTEXT:-} ]] || fail 'select a local context with docker context use first'
context=$(docker context show)
endpoint=$(docker context inspect "$context" --format '{{.Endpoints.docker.Host}}')
[[ $endpoint == unix:///* ]] || fail 'local Unix socket required'
export DOCKER_CONFIG=${DOCKER_CONFIG:-$HOME/.docker} DOCKER_CONTEXT=$context
engine=$(docker info --format '{{.ID}}')
[[ -n $engine ]] || fail 'missing Docker engine ID'
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0
unset COMPOSE_FILE COMPOSE_PROJECT_NAME COMPOSE_PROFILES COMPOSE_ENV_FILES
export COMPOSE_DISABLE_ENV_FILE=1

# Never reuse a directory for setup. Keep the exact binary and plans across the approval boundary.
mode=${1:?expected plan or apply}
if [[ $mode == plan ]]; then
    docker compose version >/dev/null
    docker image inspect alpine:latest >/dev/null || fail 'preload alpine:latest first'
    run=$(mktemp -d "${TMPDIR:-/tmp}/mose-integration.XXXXXXXX")
    run=$(cd "$run" && pwd -P)
    echo "Run: $run"
    blood build -o "$run/mose"
    printf '%s\n' "$engine" > "$run/engine"
elif [[ $mode == apply ]]; then
    run=${RUN:?set RUN to the directory from make integration}
    [[ $run == /*/mose-integration.* && -O $run && ! -L $run && -x $run/mose ]] || fail 'invalid test directory'
    [[ $(<"$run/engine") == "$engine" ]] || fail 'Docker engine changed'
    [[ ${APPROVE:-} =~ ^[0-9a-f]{64}$ ]] || fail 'supply the reviewed APPROVE token'
else
    fail 'expected plan or apply'
fi
export HOME=$run/home
repo=$HOME/team/sample
mose=$run/mose
if [[ $mode == plan ]]; then
    mkdir -p "$repo"
    git -C "$repo" init -q -b main
    git -C "$repo" -c user.name=Integration -c user.email=integration@example.invalid commit -q --allow-empty -m fixture
    for side in a b; do "$mose" wt create "$repo" --json > "$run/$side.json"; done
fi
at=$(jq -er .worktree "$run/a.json"); bt=$(jq -er .worktree "$run/b.json")
a=$(jq -er .resource_id "$run/a.json"); b=$(jq -er .resource_id "$run/b.json")
as=$(jq -er .state "$run/a.json"); bs=$(jq -er .state "$run/b.json")
[[ $a != "$b" && $at != "$bt" && $at == "$HOME/.worktree/team/sample/"* && $bt == "$HOME/.worktree/team/sample/"* ]] || fail 'expected two isolated worktrees'
shared=${a}_shared; keep=${a}_keep
compose() { docker compose --project-directory "$1" -p "$2" -f "$run/$3.yaml" up -d --pull never --no-build; }
marker() { docker exec "$1" cat "/$2/marker"; }
if [[ $mode == plan ]]; then
    echo "A: $a ($at)"; echo "B: $b ($bt)"
    for project in "$a" "$b"; do
        [[ -z $(docker container ls -aq --filter "label=com.docker.compose.project=$project") ]] || fail 'container collision'
        [[ -z $(docker volume ls -q --filter "name=^${project}_") ]] || fail 'volume collision'
    done
    # No host mounts, published ports, implicit project networks or registry pulls.
    for side in a b; do
        cat > "$run/$side.yaml" <<'YAML'
services:
  probe:
    image: alpine:latest
    network_mode: none
    command: ["sleep", "7200"]
    volumes:
      - data:/data
      - shared:/shared
YAML
    done
    printf '      - keep:/keep\nvolumes:\n  data: {}\n  shared: {}\n  keep: {}\n' >> "$run/a.yaml"
    printf 'volumes:\n  data: {}\n  shared:\n    external: true\n    name: %s\n' "$shared" >> "$run/b.yaml"
    compose "$at" "$a" a
    compose "$bt" "$b" b
    for side in a b; do
        project=$(jq -er .resource_id "$run/$side.json")
        docker container ls --no-trunc -q --filter "label=com.docker.compose.project=$project" > "$run/$side.id"
    done
fi
ac=$(<"$run/a.id"); bc=$(<"$run/b.id")
[[ $ac =~ ^[0-9a-f]{64}$ && $bc =~ ^[0-9a-f]{64}$ && $ac != "$bc" ]] || fail 'expected two containers'
if [[ $mode == plan ]]; then
    docker exec "$ac" sh -ec 'echo A > /data/marker; echo shared > /shared/marker; echo keep > /keep/marker'
    docker exec "$bc" sh -ec 'echo B > /data/marker'
    docker volume inspect "$keep" --format '{{.CreatedAt}}' > "$run/keep.created"
    docker volume inspect "$shared" --format '{{.CreatedAt}}' > "$run/shared.created"
fi
[[ $(marker "$ac" data) == A && $(marker "$ac" keep) == keep && $(marker "$bc" data) == B && $(marker "$bc" shared) == shared ]] || fail 'unexpected fixture data'
"$mose" wt cleanup-plan "$at" --keep-volume "$keep" --json > "$run/plan.json" || { jq .blockers "$run/plan.json" >&2; fail 'blocked plan'; }
jq -e --arg ac "$ac" --arg data "${a}_data" --arg shared "$shared" --arg keep "$keep" '
    .blockers == [] and .remove_containers == [$ac] and .remove_volumes == [$data] and
    (.keep_volumes | sort) == ([$shared,$keep] | sort) and (.approval | length == 64)' "$run/plan.json" >/dev/null || fail 'unexpected removal set'
if [[ $mode == plan ]]; then
    jq '{worktree,state,remove_containers,remove_volumes,keep_volumes,approval}' "$run/plan.json"
    echo "Preserve B: $bc ${b}_data"
    echo "Review before running: make integration-apply RUN='$run' APPROVE=<reviewed-token>"
    exit 0
fi
[[ $(jq -er .approval "$run/plan.json") == "$APPROVE" ]] || fail 'reviewed plan changed'
# Request MORE preservation in the negative case, never less than was approved.
if "$mose" wt delete "$at" --keep-volume "$keep" --keep-volume "${a}_data" --approve "$APPROVE" --json > "$run/refused.json" 2> "$run/refused.err"; then fail 'stale approval accepted'; fi
[[ $(<"$run/refused.err") == plan-changed-or-blocked:* && $(marker "$ac" data) == A ]] || fail 'unexpected refusal'
"$mose" wt delete "$at" --keep-volume "$keep" --approve "$APPROVE" --json > "$run/deleted.json"
[[ ! -e $at && ! -e $as && -d $bt && -d $bs ]] || fail 'worktree or State isolation failed'
remaining_a=$(docker container ls -aq --filter "id=$ac")
remaining_data=$(docker volume ls -q --filter "name=^${a}_data$")
[[ -z $remaining_a && -z $remaining_data ]] || fail 'private resource remains'
[[ $(docker volume inspect "$keep" --format '{{.CreatedAt}}') == "$(<"$run/keep.created")" ]] || fail 'kept volume changed'
[[ $(docker volume inspect "$shared" --format '{{.CreatedAt}}') == "$(<"$run/shared.created")" ]] || fail 'shared volume changed'
[[ $(marker "$bc" data) == B && $(marker "$bc" shared) == shared ]] || fail 'B data lost'
"$mose" wt inspect "$bt" --json | jq -e --arg bc "$bc" --arg data "${b}_data" '.blockers == [] and .compose_containers == [$bc] and .compose_volumes == [$data]' >/dev/null
printf 'PASS: A removed; B, shared data and kept volume preserved.\nRemaining fixtures: %s %s %s %s\nRun: %s\n' "$bc" "${b}_data" "$shared" "$keep" "$run"
