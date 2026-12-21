# pp — bookmarks, commands, and project tasks

Save paths, reusable shell snippets, and verified project tasks. See also [shared numbered listings](shared-listings.md).

## Bookmarks

```bash
pp add                            # bookmark the current directory
pp add project                    # name the current directory project
pp add notes.txt                  # bookmark an existing file
pp add "$HOME/Documents" docs      # save a path with a custom name
pp add -i 2 -N project            # bookmark entry 2 with a custom name
pp add 2 project                  # same, shorthand (INDEX NAME)
pp add -g work                    # bookmark the current directory in work
pp ls                             # show default bookmarks with their indices
pp ls -g work -s                   # show work bookmarks and apparent sizes
pp ls --color                      # alternate row colors in the terminal
pp ls -a                          # show group names
pp ls -g work
asd 1                             # enter the bookmarked directory or open the file
pp rename 1 workspace             # rename entry 1 from the last bookmark listing
pp remove 1                       # remove that bookmark
```

`pp list` is an alias for `pp ls`. When a single argument to `pp add` is an
existing path, `pp` saves that path. A bare name that does not exist names
the current directory. Use `pp add -N name` to name the current directory
explicitly, or `pp add -p path` to require a path. Adding the same path to
the same group with a custom name updates its label.

`pp ls --color` uses alternating row colors like PowerShell's color mode 2.
`pp ls` aligns the index, name, and path, with a Size column when you use
`-s`. In the terminal, names use the `bookmark` color (bold green by
default, see [Colors](getting-started.md#colors)) and paths are gray. Paths under your
home directory use `~`, and narrow terminals shorten long paths in the middle.
Piped and redirected output shows the untruncated table in plain text.

Bookmarks are stored in `bookmarks` beside `pp.bash` by default. If
`$XDG_DATA_HOME` is an absolute path, `pp` uses
`$XDG_DATA_HOME/powerpath-bash/bookmarks` instead.

### Command bookmarks

```bash
pp add -N git-status -c 'git status --short'
pp add -N greet -c 'printf "Hello, %s\n" "$1"'
pp commands
pp show git-status   # print the saved code
pp run git-status
pp run greet "Bash user"
pp add -g work -N git-status -c 'git status --short --branch'
pp commands -g work
pp run -g work git-status
```

Quote the Bash code so the current shell passes it through as written.
`pp run` runs the saved code in a child Bash process, starting in your
current directory. Extra arguments are available as `$1`, `$2`, and so on.
`pp` returns the command's exit status. `pp run --source NAME` instead
runs the code in your current shell, so `export` and `cd` persist —
the form for environment snippets such as proxy settings:

```bash
pp add -N setp -c 'export HTTP_PROXY=http://127.0.0.1:9910 HTTPS_PROXY=http://127.0.0.1:9910 NO_PROXY=localhost,127.0.0.1'
pp run --source setp
```

On a terminal, `pp run` finishes with a completion report — elapsed
time, success or failure, and the snippet that ran — like the
PowerShell version. Piped or redirected runs print no report, so
captured output stays clean.

Saving the same name replaces
its code within that group. Commands saved without `-g` use the default
group. Command bookmarks live in `bookmarks.commands` beside the path
bookmark store, with named groups under `bookmarks.commands/.groups/`.

### Project tasks

Keep project tasks under `.pp/tasks/` in the repository. For a task named
`build`, use these files:

| File | Purpose |
| --- | --- |
| `.pp/tasks/build.bash` | Bash script to run from the project root |
| `.pp/tasks/build.outputs` | Optional project-relative paths that must exist after the task, one per line |
| `.pp/tasks/build.check.bash` | Optional verification script that runs after the task exits successfully |

```bash
pp task list       # list tasks (never executes task code)
pp task list --json
pp task run build
pp task run --json build
pp task            # concise form: list
pp task build      # concise form: run
pp task --stream build   # live output even when piped
pp task --quiet build    # captured-only output even on a terminal
pp task run --json --oneshot cargo test   # ad-hoc command, same receipt, no task file
pp task --help
```

Give a task a description with a comment in its first 20 lines:

```bash
#!/usr/bin/env bash
# desc: Build the release binary
```

The listing shows each task's description and whether it declares a check
script or outputs. JSON discovery reports `name`, `description` (`null`
when undeclared), `has_check`, `outputs` (`[]` when none are declared,
`null` when the outputs file is invalid), and `error` (`null`, or why that
task's configuration is malformed). One malformed task does not block
discovery of the others.

You can invoke tasks from project subdirectories and pass arguments after
the name; flags are recognised only before the name, and arguments after it
pass through untouched. A failed task, failed verification script, or
missing required output makes the command fail.

Declared outputs are containment-validated: regular files and directories
inside the project are allowed, symlinks resolving inside the project are
allowed and disclosed in the report with their resolved path, and outputs
resolving outside the project — including escape through an intermediate
symlink — are rejected before the task runs and revalidated afterward.
Broken symlinks count as missing outputs. This is containment validation
of declared outputs, **not sandboxing**: a task script can still read or
write anywhere you can.

The JSON report keeps three independent axes. *Execution*: exit codes,
duration, starting Git revision and dirty state (captured before any run
artifacts are created), and logging status. *Verification*: the check
script result (`passed`, `failed`, `skipped`, or `absent`), declared-output
requirements, and containment. *Observation*: before/after output changes
(`created`, `modified`, `unchanged`, `removed`, `missing`, or
`indeterminate`) with size, mtime, and SHA-256 fingerprints for regular
files up to 16 MiB. Directories are observed by metadata only and never
recursively hashed; non-regular files are never read; external files are
never hashed. The report states the observation basis (`sha256`,
`metadata`, or `none`) and why any hash is absent (`omitted_size`,
`omitted_type`, `omitted_containment`, `unavailable`, or `missing`).
Observation is evidence, not correctness: *unchanged does not mean stale*,
*modified does not mean correct*, and metadata-only observation cannot see
content changes that preserve size and mtime. Use the verification script
to check freshness or contents when those matter.

The verification script itself is fingerprinted before the run and
compared before it executes: if it disappears, becomes invalid, or changes
during the run, verification is reported as `unavailable` and the run
fails. If the initial fingerprint cannot be collected, the integrity
comparison is unavailable and is skipped — that is **not** successful
integrity verification, and a passing check in that case says nothing
about whether the script changed during the run. On a terminal, task
output streams live while still being captured to the log; piped output is
captured only. `--stream` and `--quiet` force either mode, and conflicting
presentation flags (`--stream` with `--quiet` or `--json`) are rejected.
In `--json` mode stdout carries only the JSON report and the task reads
stdin from `/dev/null`, so a prompting task fails fast instead of hanging.
On failure, the summary and the JSON report include a bounded log tail
(at most 20 lines and 4096 bytes); the full log stays in `.pp/runs/`.
Logs are written to `.pp/runs/`; when `pp` creates that directory it also writes a
`.pp/runs/.gitignore` containing `*` so logs stay out of `git status`.
Symlinked `.pp`, `.pp/tasks`, or `.pp/runs` directories are refused, and a
malformed check or outputs file is an error before the task runs rather
than silently skipped verification. Task names ending in `.check` (any
case) are reserved for verification scripts: they are excluded from
discovery and cannot be run directly.

Agents: see [agent-reference.md](agent-reference.md) for the
short discovery/execution/receipt reference. Tasks named `list` or `run`
are run unambiguously with `pp task run list` / `pp task run run`; bare
`pp task list` always lists.

