# mose

Personal development tools for coding agents. Native binaries for Apple Silicon and Linux (x86_64, arm64).

## Install and update

```sh
curl -fsSL https://raw.githubusercontent.com/moseoh/mose/main/install.sh | sh
export PATH="$HOME/.local/bin:$PATH"
mose --help
mose --version --json
mose update --check --json
mose update
```

Review [install.sh](install.sh) before executing it. It installs the latest stable [release](https://github.com/moseoh/mose/releases/latest) to `~/.local/bin/mose` without sudo or shell profile edits. Requires curl, tar, awk, grep and sha256sum or shasum. To pin a version, use `sh -s -- 0.1.0` instead of `sh` in the pipeline. To switch an installed executable, including a downgrade, use `mose update --version 0.1.0`. A bare update only upgrades. `--check` never installs. For a pinned update, the JSON `latest` field is the requested target.

Self-update runs the embedded installer against the running `mose` path, not a remotely fetched shell script. Both paths pin the download to one tag, check the archive against that release's `SHA256SUMS.txt`, run the staged binary's version check and rename it into place. Checksums detect corruption, not a compromised release publisher. The destination directory must be writable. Worktree creation and cleanup require Git. Docker and Incus are optional.

## Discover commands

```sh
mose -h                         # Command groups and examples
mose wt -h                      # Worktree commands (alias: worktree)
mose wt delete --help           # Arguments, approval and volume preservation
mose update -h                  # Check, upgrade or select a version
mose --help-all                 # Every page in one invocation
mose wt delete -h --json        # One machine-readable command specification
mose --help-all --json | jq -r '.commands[].command'
```

Use `-h` or `--help` at any level. Help is read-only and needs no Git repository, Docker daemon or network connection. Append `--json` last. Help JSON now describes the command, its immediate subcommands, arguments, options, examples and `requires_approval` instead of wrapping a single help string. `wt` and `worktree` return the same canonical path. `mose list` suggests `mose wt list` on stderr and exits with code 2.

## Releases

Use Conventional Commits on `main`: `fix:` for patch, `feat:` for minor and `feat!:` or a `BREAKING CHANGE:` footer for major. Release Please maintains a release PR with the version, manifest and changelog. Merge that PR to tag and stage a draft. The workflow tests all three native packages before publishing the draft as latest. Retry failed jobs on the same run if the draft is incomplete. Keep Actions PR creation enabled for this repository. Changes to `install.sh` require `make embed`; `make verify` checks the generated copy. Run `sh dev/distribution.sh` after building `./mose` for offline install and update tests.

## Build from source (Blood 0.0.26)

```sh
blood check && blood test
blood build -o mose
./mose worktree cleanup-plan "$HOME/.worktree/owner/repo/task"
```

`wt` is an alias for `worktree` on every subcommand. Commands default to text. Append `--json` for scripts and parsers.

## Inspect the executable specification

Run `make spec` to read the Korean behavior specifications and `make verify` for the same checks as CI. The [development harness](dev/harness/README.md) is a separate Blood package, not part of the shipped binary.

```sh
blood map --kind test                 # behaviors by file
blood test --list mose.prepare_state  # tests reaching a function
blood show --sig mose.create          # services and possible failures
blood show --callers mose.prepare_state  # direct callers
```

## Opt-in integration test with real Docker

`make integration` creates two disposable Git worktrees in a temporary HOME, two real Compose containers and four volumes on the current **local** Docker engine. It requires Bash, jq, Git, Blood, Docker Compose and a locally available `alpine:latest`. Select a Unix-socket context with `docker context use` and leave `DOCKER_HOST` and `DOCKER_CONTEXT` unset. No ports, host mounts or image pulls are needed. This is separate from `make verify` and CI.

1. Run `make integration` once. Save the printed run directory. Each setup starts a new pair of fixtures.
2. Review `plan.json` there. Only A's worktree, State, container and private `_data` volume should be removed. A's `_shared` volume is also mounted by B; `_keep` is explicitly preserved.
3. After approval, run `make integration-apply RUN='<run directory>' APPROVE='<reviewed token>'` within two hours while the probes are running. Use only the private run directory you just created: it contains the executable under test. The test checks that changing the keep list invalidates approval, applies the approved plan, and verifies B's data, shared data and the kept volume's creation time.
4. Review the remaining test fixtures separately before cleanup. The test intentionally leaves B, its `_data` volume, A's `_keep` and `_shared` volumes, and the run directory for inspection. The probes stop after two hours; volumes persist. Keep the run directory until cleanup is complete. It contains both worktree paths (`a.json`, `b.json`), container IDs (`a.id`, `b.id`) and the Compose files.

## `wt list [--json]`

Run from any directory to list managed paths across all repositories under `~/.worktree` and `~/.worktree-state`. Rows are sorted by owner, repository and task. The text path is relative to `~/.worktree`; JSON returns `worktrees` and `warnings` with both absolute paths per row (the expected path for a missing side).

- `paired`: the State marker and both Git pointers agree and HEAD names a branch. `detached`: those links agree but HEAD is a commit ID.
- `worktree-only` / `state-only`: only one of the two managed directories exists. An external checkout can also have State only here. `unverified`: both directories exist but the links or HEAD could not be verified.
- `CTR` and `VOL` are Compose label counts in the current Docker context, including stopped containers. Two bulk queries cover all tasks. `VM`, `CT` and `SNAP` count Incus virtual machines, system containers and snapshots. All tasks share one Incus inventory. A missing or unavailable engine yields `?` (`null` in JSON), not zero. Check `docker`, `incus` and `warnings` to distinguish these states. Listing still works offline.

This is not a dirty-file or deletion safety check. Use `wt inspect` for individual resource identities and `wt cleanup-plan` before considering deletion.

## `wt create [repository-root] [--json]`

```sh
./mose wt create /absolute/path/to/repo --json
./mose worktree create  # defaults to the current directory
```

Use only with trusted repositories: Git hooks and package install scripts can execute. Requires Git, an absolute `HOME`, and a repository root. With `origin`, fetches and fast-forwards the main checkout to `worktree.baseBranch` or the remote default branch. Without `origin`, uses the configured local base or current branch. Refuses dirty main checkouts, local-only base commits and concurrent preparation.

Creates `work/<timestamp>-<nonce>` and a separate State directory with `.worktree.json` and `data/`. A root lockfile triggers Bun, pnpm or npm installation, in that order. Installation failure warns on stderr and leaves the worktree usable.

Pass an existing linked checkout root to resume without fetching, switching branches or reinstalling. For unmanaged linked checkouts the State name includes a path hash; `inspect` and `cleanup-plan` only accept managed paths. If State setup fails after Git creation, retry with the linked checkout path, not the main checkout.

Both formats report paths, re-entry status and guidance. `--json` keeps `worktree`, `state`, `resource_id` and `reused`, and adds `paths` and `guidance`. Use `paths.task` (`task.md`) for handoff notes and PR links, `paths.runtime` (`runtime.env`) for local ports and secrets, and `paths.data` (`data/`) for private data copies. Write notes only when needed and preserve existing notes on re-entry. Nonempty `data/` blocks cleanup. Approved cleanup removes the notes and runtime files, so save anything still needed elsewhere first.

Exit `0` for success, `1` for failure, `2` for usage errors.

## `wt inspect <absolute-worktree-path> [--json]`

Run Docker Compose normally, using the `resource_id` from `wt create` as the project name. No registration step or wrapper is required. For example, with `worktree` and `resource_id` set from the create output:

```sh
docker compose --project-directory "$worktree" -p "$resource_id" up -d
mose wt inspect "$worktree"
mose wt cleanup-plan "$worktree" --json
```

Both commands are read-only. They discover running and stopped containers and volumes by the exact `com.docker.compose.project` label in the current Docker context. Each result is inspected again to verify its ID, kind and project. `resources` includes the name, engine and creation time. A volume name is not an immutable ID. Unlabelled or differently labelled resources cannot be discovered this way. Keep shared resources outside the task project.

For a private Incus container or VM, set `-c user.mose.resource-id="$resource_id"` at launch. Only an exact instance-local setting counts, not a profile or name prefix. Use the same default remote and current project throughout the task. Inspect and cleanup enumerate only this scope. Use credentials that can see instance configuration and all snapshots. A different project, a hidden label or a missing CLI can leave resources behind.

`inspect` and `cleanup-plan` skip an engine if its CLI is absent from PATH. If installed, it must be reachable. Start it or correct the connection and permissions before retrying. There is no automatic startup, skip flag or registration file. Historical records still require verification.

## `wt cleanup-plan <absolute-worktree-path> [--keep-volume NAME]... [--json]`

Runs the same discovery as `inspect`, checks Git and State, and lists what `delete` would remove or keep. **Never treat a successful exit or an empty list as permission to delete.** Review the list and obtain approval separately. A blocked plan has an empty `approval`.

- Expects a linked Git worktree at `~/.worktree/<owner>/<repo>/<task>` and a matching `~/.worktree-state/<owner>/<repo>/<task>`. Pass the exact path without a trailing slash. Checks `.worktree.json` (`worktree`, `gitDir`) against both Git pointer files.
- Derives `resource_id` from the task name and the first eight hex digits of the SHA-256 of the absolute State path. Reads nested `container_id` strings from `resources.json` only when its root `resource_id` matches. Records are claims, not proof of ownership.
- Reports `recorded_containers` and `recorded_volumes` separately from `compose_containers` (including stopped containers) and `compose_volumes` found by exact Compose project label in the current Docker context. A failed Docker query, mismatched identity or unmatched historical record adds blockers. Historical `mose_docker_v1` entries are compared with live identities. Check the active context and shared use manually.
- `inspect` flags nonempty or inaccessible State `data/` and legacy `vagrant/` directories. New State directories omit `vagrant/`. `cleanup-plan` refuses nonempty directories, symlinks and unexpected State entries (including historical `resources.json` files: preserve them separately). Neither command writes the manifest.
- Review `incus.instances` and their snapshots. Cleanup checks server fingerprint, project, UUID and creation times. Protected instances, server backups, conflicting snapshot labels, missing identity or another instance's detected host disk overlapping the worktree or State block approval.

Parsers previously relying on implicit JSON must now pass `--json` for the same single JSON object on stdout. Exit `0` means inspection completed (check `review`), `1` indicates blockers or execution failure, `2` indicates incorrect usage. `approval_required` is always true.

## `wt delete <absolute-worktree-path> --approve TOKEN [--keep-volume NAME]... [--json]`

**Task-private volumes and their data are deleted by default.** To preserve a volume, use its exact Docker name in both commands. Repeat the flag for multiple names. Unrecognized names block approval.

```sh
mose wt cleanup-plan "$worktree" --keep-volume "${resource_id}_db"
# Stop here. Review the plan and get explicit approval before copying the token.
mose wt delete "$worktree" --keep-volume "${resource_id}_db" --approve '<approved-token>'
```

- Run outside the target checkout. Verify the current Docker context and stop other activity in the worktree. The token is a plan fingerprint, not authentication. `delete` takes the same repository lock as `create`, recomputes the plan and refuses changes. Do not pipe plan output directly to `delete`.
- Only Compose containers with a service label and a working directory inside the checkout are eligible. They are stopped and removed by full ID, without force or `-v`. Docker networks, images and external bind sources are not removed.
- A volume must have the exact `<resource_id>_<com.docker.compose.volume>` name, the project label, the local driver without custom options and no other container users (including stopped containers). Other names, shared volumes and explicit exceptions are preserved. Docker cannot identify all external consumers or distinguish a custom resource that mimics all these labels. Explicitly keep any volume needed later. Avoid concurrent Docker changes: inspect and removal are separate operations.
- Incus instances are stopped without force and deleted with **all their snapshots**. Attached custom storage volumes are not removed. Stop concurrent updates: Incus addresses instances by name, and verification and deletion are separate operations.
- The main checkout and Git branches are preserved. Modified tracked files, non-ignored untracked files, locked or unreferenced checkouts block removal. **All Git-ignored paths are disposable**, including local `.env` files. The `generated` array lists ignored paths as reported by Git. The token covers that list, not file contents or changes within a listed directory. State cleanup is limited to the owner marker, `task.md`, `runtime.env` and empty `data/` and `vagrant/` directories.
- Engine operations are not transactional. On failure, some resources may already be gone. Git and State removal only start after engine verification. Resolve the issue, run `cleanup-plan` again and get fresh approval. If final State cleanup fails after Git removal, inspect the remaining State manually.
