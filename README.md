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

Pass an existing linked checkout root to resume without fetching, switching branches or reinstalling. For unmanaged linked checkouts the State name includes a path hash; `inspect` and `cleanup-plan` only accept managed paths. If State setup fails after Git creation, retry with the linked checkout path, not the main checkout.

Default output includes usage guidance. `--json` returns `worktree`, `state`, `resource_id` and `reused`. Exit `0` for success, `1` for failure, `2` for usage errors.

## `wt inspect <absolute-worktree-path> [--json]`

Run Docker Compose normally, using the `resource_id` from `wt create` as the project name. No registration step or wrapper is required. For example, with `worktree` and `resource_id` set from the create output:

```sh
docker compose --project-directory "$worktree" -p "$resource_id" up -d
mose wt inspect "$worktree"
mose wt cleanup-plan "$worktree" --json
```

Both commands are read-only. They discover running and stopped containers and volumes by the exact `com.docker.compose.project` label in the current Docker context. Each result is inspected again to verify its ID, kind and project. `resources` includes the name, engine and creation time. A volume name is not an immutable ID. Unlabelled or differently labelled resources cannot be discovered this way. Keep shared resources outside the task project.

## `worktree cleanup-plan <absolute-worktree-path> [--json]`

Runs the same discovery as `inspect` and adds review items for exclusive use and volume data preservation. **Never treat a successful exit or an empty list as permission to delete.** Review the evidence and get approval separately.

- Expects a linked Git worktree at `~/.worktree/<owner>/<repo>/<task>` and a matching `~/.worktree-state/<owner>/<repo>/<task>`. Pass the exact path without a trailing slash. Checks `.worktree.json` (`worktree`, `gitDir`) against both Git pointer files.
- Derives `resource_id` from the task name and the first eight hex digits of the SHA-256 of the absolute State path. Reads nested `container_id` strings from `resources.json` only when its root `resource_id` matches. Records are claims, not proof of ownership.
- Reports `recorded_containers` and `recorded_volumes` separately from `compose_containers` (including stopped containers) and `compose_volumes` found by exact Compose project label in the current Docker context. A failed Docker query, mismatched identity or unmatched historical record adds blockers. Historical `mose_docker_v1` entries are compared with live identities. Check the active context and shared use manually.
- Flags nonempty or unavailable State `data/` and `vagrant/` directories. Does not enumerate live VMs, snapshots, non-Compose resources, Git changes or other State files. `resources.json` is optional and neither command writes it.

Parsers previously relying on implicit JSON must now pass `--json` for the same single JSON object on stdout. Exit `0` means inspection completed (check `review`), `1` indicates blockers or execution failure, `2` indicates incorrect usage. `approval_required` is always true.
