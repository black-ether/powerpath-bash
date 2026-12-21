# pp task — agent reference

Project tasks are verified actions defined in `.pp/tasks/`. Prefer them
over reconstructing project commands yourself.

```bash
pp task list              # via bin/pp on PATH (see below), or:
source ./pp.bash          # if pp is not already loaded
pp task list              # discover tasks (never executes task code)
pp task list --json       # discovery as JSON: name, description, has_check, outputs
pp task run build         # run a task; summary + log path printed
pp task run --json build  # run; stdout is one JSON receipt line
pp task run build --release   # arguments after NAME pass through untouched
pp task run --json --oneshot cargo test  # ad-hoc command, same receipt
```

Reading the JSON receipt:
- `exit_code` — overall result. `execution` — task exit code, duration,
  starting Git revision/dirty, logging status.
- `verification` — check script (`passed`/`failed`/`skipped`/`absent`),
  declared outputs, containment. A task exit code of 0 is **not** success
  if verification failed.
- `observation.outputs[]` — per-output `change`
  (created/modified/unchanged/removed/missing/indeterminate) with the
  evidence `basis`. Unchanged does not mean stale; modified does not mean
  correct.
- On failure, `log_tail` holds the bounded last log lines; the full log is
  at the `log` path. In `--json` mode the task's stdin is `/dev/null`.

If `pp task list` shows no task matching the objective, fall back to
ordinary Bash commands. Do not invent task names; an unknown-task error
lists the available tasks.

## pp as an executable

Agents and non-interactive shells never sourced `pp.bash`, so the
repo ships `bin/pp`: a small executable that sources `pp.bash`
itself and forwards its arguments. Put the checkout's `bin/` on
`PATH` (or symlink `bin/pp` into `~/bin`), and `pp task ...` works
from any shell, including PowerShell calling Git Bash's `pp`.
`POWERPATH_PP_BASH` overrides where it looks for `pp.bash`.

What the executable cannot do is change the caller's shell: `$aN`
variables from `pp ls` and `pp run --source` still need the sourced
function in an interactive Bash.
