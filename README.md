# mose

Personal development tools for coding agents. Built and tested with Blood 0.0.26 on macOS.

```sh
blood check && blood test
blood build -o mose
./mose worktree cleanup-plan "$HOME/.worktree/owner/repo/task"
```

`wt` is an alias for `worktree` on every subcommand.

## `worktree cleanup-plan <absolute-worktree-path>`

Read-only resource inventory. **Never treat a successful exit or an empty list as permission to delete.** Review the evidence and get approval separately.

- Expects a linked Git worktree at `~/.worktree/<owner>/<repo>/<task>` and a matching `~/.worktree-state/<owner>/<repo>/<task>`. Pass the exact path without a trailing slash. Checks `.worktree.json` (`worktree`, `gitDir`) against both Git pointer files.
- Derives `resource_id` from the task name and the first eight hex digits of the SHA-256 of the absolute State path. Reads nested `container_id` strings from `resources.json` only when its root `resource_id` matches. Records are claims, not proof of ownership.
- Reports `recorded_containers` separately from `compose_containers` (including stopped containers) and `compose_volumes` found by exact Compose project label in the current Docker context. Missing Docker results appear in `review`. Check the active context and shared use manually.
- Flags nonempty or unavailable State `data/` and `vagrant/` directories. Does not enumerate live VMs, snapshots, non-Compose resources, Git changes or other State files. A missing manifest does not mean no resources exist.

Output: one JSON object on stdout. Exit `0` means inspection completed (check `review`), `1` indicates blockers or execution failure, `2` indicates incorrect usage. `approval_required` is always true.
