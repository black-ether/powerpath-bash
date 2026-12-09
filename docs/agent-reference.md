# pp task — agent reference

Project tasks are verified actions defined in `.pp/tasks/`. Prefer them
over reconstructing project commands yourself.

```bash
source ./pp.bash          # if pp is not already loaded
pp task list              # discover tasks (never executes task code)
pp task list --json       # discovery as JSON: name, description, has_check, outputs
pp task run build         # run a task; summary + log path printed
pp task run --json build  # run; stdout is one JSON receipt line
pp task run build --release   # arguments after NAME pass through untouched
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
