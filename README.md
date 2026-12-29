# mose

Personal development tools for coding agents. Built and tested with Blood 0.0.26 on macOS.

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

## `wt create [repository-root] [--json]`

```sh
./mose wt create /absolute/path/to/repo --json
./mose worktree create  # defaults to the current directory
```

Use only with trusted repositories: Git hooks and package install scripts can execute. Requires Git, an absolute `HOME`, and a repository root. With `origin`, fetches and fast-forwards the main checkout to `worktree.baseBranch` or the remote default branch. Without `origin`, uses the configured local base or current branch. Refuses dirty main checkouts, local-only base commits and concurrent preparation.

Creates `work/<timestamp>-<nonce>` and a separate State directory with `.worktree.json`, `data/` and `vagrant/`. A root lockfile triggers Bun, pnpm or npm installation, in that order. Installation failure warns on stderr and leaves the worktree usable.

Pass an existing linked checkout root to resume without fetching, switching branches or reinstalling. For unmanaged linked checkouts the State name includes a path hash; `cleanup-plan` only accepts managed paths. If State setup fails after Git creation, retry with the linked checkout path, not the main checkout.

Default output includes usage guidance. `--json` returns `worktree`, `state`, `resource_id` and `reused`. Exit `0` for success, `1` for failure, `2` for usage errors.

## `resource register <absolute-worktree-path> <container|volume> <id-or-name> [--json]`

Use the `resource_id` from `wt create` as the Compose project name (`docker compose -p "$resource_id" …`). Register each task-private resource after creation:

```sh
mose resource register "$worktree" container "$container_id" --json
mose resource register "$worktree" volume "$volume_name"
mose wt cleanup-plan "$worktree" --json
```

Registration reads the current Docker engine ID and inspects the resource. The `com.docker.compose.project` label must exactly match the worktree's derived ID. Only register private resources: a label does not prove exclusive use. Never register shared resources. Docker objects are not modified.

`State/resources.json` retains existing fields and adds `mose_docker_v1` records with `engine`, `project`, `kind`, `name`, `id` and `created`. Container IDs are full IDs. Volumes have no immutable ID: the name and creation timestamp are evidence, not proof against recreation. Repeating the same registration returns `reused: true`. Conflicting identities, unavailable Docker, an unreadable manifest or a different owner block registration. Use the same engine for a given State. The writer takes the worktree lock and atomically replaces the file. Exit `0` for success, `1` on failure, `2` for usage errors.

## `worktree cleanup-plan <absolute-worktree-path> [--json]`

Read-only resource inventory. **Never treat a successful exit or an empty list as permission to delete.** Review the evidence and get approval separately.

- Expects a linked Git worktree at `~/.worktree/<owner>/<repo>/<task>` and a matching `~/.worktree-state/<owner>/<repo>/<task>`. Pass the exact path without a trailing slash. Checks `.worktree.json` (`worktree`, `gitDir`) against both Git pointer files.
- Derives `resource_id` from the task name and the first eight hex digits of the SHA-256 of the absolute State path. Reads nested `container_id` strings from `resources.json` only when its root `resource_id` matches. Records are claims, not proof of ownership.
- Reports `recorded_containers` and `recorded_volumes` separately from `compose_containers` (including stopped containers) and `compose_volumes` found by exact Compose project label in the current Docker context. Missing Docker results appear in `review`. Check the active context and shared use manually.
- Flags nonempty or unavailable State `data/` and `vagrant/` directories. Does not enumerate live VMs, snapshots, non-Compose resources, Git changes or other State files. A missing manifest does not mean no resources exist.

Parsers previously relying on implicit JSON must now pass `--json` for the same single JSON object on stdout. Exit `0` means inspection completed (check `review`), `1` indicates blockers or execution failure, `2` indicates incorrect usage. `approval_required` is always true.
