# PowerPath Bash

`asd` navigates directories and opens numbered entries. `dsa` lists
directories with rounded tree branches. `pp` saves file and directory
bookmarks. All three can share a numbered listing in the current Bash session.

Highlights:

- **Numbered everything, `$a1`…`$a13` variables** — every listing
  publishes entry paths, so `rm "$a3"` or `cd "$a2"` just works.
- **Compact repo tree** — `dsa -c` renders a clean codemap-style tree
  (chain flattening, column grid, run collapsing, test folding);
  `--lines` adds line counts, `-af` auto-filters noise, `-i` numbers it.
- **Isolate by type** — `-is md,py` shows only those files in `asd` and
  `dsa`; `-is bin` finds binaries (extensionless executables included)
  with sizes.
- **Exact-name search** — `-mf README 30 2` finds `README.md` modified
  in the last 30 seconds, two levels deep; `-mfd` does folders. Works
  in both `asd` (flat, numbered) and `dsa` (tree, composable).
- **Configurable colors** — file, folder and bookmark colors in
  `~/.config/powerpath-bash/colors.conf`.
- **Command bookmarks that can change your shell** — `pp run --source
  setp` runs a saved snippet in the current shell, so exports and `cd`
  persist, with a completion report.
- **Fast listings** — large directories go through one `find`+`sort`
  pipeline instead of per-entry `stat`; `asd -f` shows full names in
  `ls`-style columns.

## Install

Once release assets are published, run this in Bash to install into your
user account without cloning the repository:

```bash
curl -fsSL https://github.com/black-ether/powerpath-bash/releases/latest/download/bootstrap.sh | bash
```

This uses `curl`, `tar`, GNU coreutils, and Bash 4.4 or newer. Files live
under `${XDG_DATA_HOME:-$HOME/.local/share}/powerpath-bash/install`.

### Install from source

Clone the public repository and run the installer in the Bash environment
where you want to use PowerPath:

```bash
git clone https://github.com/black-ether/powerpath-bash.git
cd powerpath-bash
bash ./install.sh
```

If you already have the checkout open in PowerShell, you can install into
the Debian WSL environment from the repository directory:

```powershell
wsl -d Debian -- bash ./install.sh
```

Use Git Bash for a Windows Bash installation. WSL and Git Bash have separate
startup files, so run the installer in each environment where you want it.

Open a new Bash window and run `pp`, `asd`, or `dsa`. The installer adds a marked hook to
`~/.bashrc` and the first readable Bash login file (`~/.bash_profile`,
`~/.bash_login`, or `~/.profile`). That covers Git Bash login windows as
well as regular interactive Bash sessions. If no login file exists, it
creates `~/.bash_profile`. No admin access is needed.

- `bash ./install.sh --dry-run` shows the files the installer would touch.
- `bash ./install.sh --uninstall` removes its marked hooks but leaves
  manual startup entries alone. A window that already loaded the functions
  keeps them until that shell closes.
- Rerunning installation doesn't duplicate hooks. If you move the checkout,
  rerun the installer from its new location. You can also rerun it if you
  change which profile Bash reads. Symlinked startup files are not edited.
- After installing, run `source ~/.bashrc` in an open Bash window to load
  the commands and update support.

Requires Bash 4.4 or newer and GNU coreutils. The Rust metrics helper is optional.

## Colors

File, folder and bookmark name colors are shared by all three commands
through one config file, `$XDG_CONFIG_HOME/powerpath-bash/colors.conf`, or
`~/.config/powerpath-bash/colors.conf` when no absolute XDG config path is
set. The installer creates it with the defaults if it does not exist yet
and never overwrites it; uninstalling leaves it in place.

```ini
# One setting per line. These are the defaults.
file=green
folder=bold green
bookmark=bold green
```

`file` and `folder` color the names in `asd` and `dsa` listings (including
the `dsa` root folder); `bookmark` colors bookmark names in `pp ls`. A
value combines styles — `bold`, `dim`, `italic`, `underline` — with a
color: `black`, `red`, `green`, `yellow`, `blue`, `magenta`, `cyan`,
`white`, or a `bright-` variant such as `bright-blue` (`gray` is
`bright-black`). For example, `folder=bold bright-blue` and
`file=dim white`. Use `none` (or an empty value) for no color, or raw ANSI
codes such as `folder=1;34` or `file=38;5;196` for 256-color terminals.
Names are case-insensitive, `#` starts a comment, and invalid lines are
ignored, keeping the default for that setting. Changes apply to the next
listing; no reload is needed.

Set `NO_COLOR=1` to disable colors entirely. Redirected and JSON output is
always plain, and `pp ls --color` keeps its alternating row colors instead
of the `bookmark` color.

## Command help

```bash
asd --help   # navigation, saved filters, sort modes, and metrics
dsa --help   # tree depth, sort keys, exclusions, and JSON
pp --help    # bookmarks, groups, and index-based actions
```

## Update individual commands

Install from the checkout while the first release is pending. Once the
component archives are published, an installation with update support can
download and reload each command independently.

```bash
asd --update
dsa --update
pp --update
```

Updates require `curl`, `tar`, and `sha256sum`. They use three separate
archives from the latest GitHub release. Bookmarks and saved filters stay
in their existing locations. The `asd` and `dsa` archives include private
copies of the Bash metrics helper, with the GNU tools fallback available.

Maintainers can publish the archives by pushing a version tag such as
`v0.3.0`. The release workflow runs the tests and attaches the three
archives and their checksums.

## Shared numbered listings

```bash
dsa -i -l 1 ./project   # number the tree entries in display order
pp add -i 2            # bookmark entry 2
asd 2                  # enter the directory or open the file at entry 2
asd -c 2               # copy entry 2 (file or folder) to the clipboard
```

Run these commands directly in the same shell. An `asd` listing,
`dsa -i`, or `pp ls` replaces the shared numbers. A plain `dsa` listing
leaves them in place. `pp rename` and `pp remove` use the numbers from
the last bookmark listing.

Each listing also publishes its paths as `$a1`, `$a2`, … (Bash cannot set
the caller's `$1`, `$2`, … the way PowerShell does), so any command can
use an entry by number:

```bash
asd
rm "$a3"
mv "$a3" ~/archive/
cp -r "$a13" ./backup/
```

Quote the variable, as shown, so names with spaces stay one path. A new
listing overwrites the variables, and ones past the end of a shorter
listing are unset — a stale `$a5` never points at a previous listing's
entry. `pp remove INDEX` likewise unsets `$aINDEX`. Note that listing
overwrites any `a1`, `a2`, … variables of your own.

## Directory tree

```bash
dsa                   # list immediate files and directories
dsa -d                # list only immediate directories
dsa ./project -d      # list directories at a specific path
dsa -l 1              # include one level below the immediate entries
dsa -d -l 2           # show only directories, two levels below the immediate entries
dsa -i -l 1           # number entries in display order, including nested entries
dsa -j -d -l 1        # output directories as JSON with one level of children
dsa -s -l 1           # show file sizes and recursive folder sizes
dsa --lines -l 1      # show newline counts for files
dsa -a -f             # include dot-prefixed entries and show folder counts
dsa -sp df,nd         # directories first, then name descending
dsa -c ./project       # clean concise whole-repo tree
dsa -c -af ./project   # ...with codemap-style auto filter
dsa -l 2 -is '*.md'    # show only Markdown entries and their folders
dsa -mf README.md 30 2 # exact-name files modified in the last 30s, 2 levels down
dsa -c -mfd docs       # compact tree of the exact-name folder and its contents
dsa -l 2 -xf '\.log$' -xd 'node_modules' -xdr '^cache-[0-9]+$'
```

The default depth is `-l 0`. The tree uses UTF-8 line drawing and skips
traversal through directory symlinks. Use `-a` to include dot-prefixed entries.
`-f` displays immediate folder contents as `[files/directories | F/D]`
and adds `FileCount` and `DirectoryCount` in JSON. The counts include files
even with `-d` and follow the same hidden-entry visibility as the listing.

`-is PATTERN` isolates entries whose name matches a glob (`-is '*.md'`,
`-is .md` and `-is md` are equivalent), keeping the folders that lead to
them in a tree; repeat it or pass a comma list (`-is '*.md,*.py'`)
to isolate several types. `-is bin` is special: it isolates binaries —
`exe`/`dll`/`so`/`dylib`/`bin` by extension, plus extensionless
executable files, which is how Linux/macOS binaries appear (so
`dsa -c -a -is bin` finds the built binary in a gitignored `target/`).

`-mf NAME [SECONDS [DEPTH]]` / `-mfd` are the exact-name counterpart
(case-sensitive stem, optional age and search depth, as in `asd`): only
matches and the folders leading to them stay in the tree, and a
matched folder keeps its contents. The search depth sets the display
depth unless `-l` caps it. They combine with `-c`, `-i`, `-j`, `-is`,
`-af`, `--lines`, `-s`/`-f` and exclusions as an additional filter.

`-c` / `--compact` renders a clean, concise whole-repo tree modelled
on [codemap](https://github.com/JordanCoin/codemap)'s orientation
view, minus its summary panel: directories first, single-child
directory chains flattened onto one line (`metrics/src/main.rs`),
each directory's files packed into a column grid instead of one per
line, runs of similarly named siblings collapsed (`report-*.md ×4`),
and test files folded into the file they test (`helper.go (+1
test)`). No counts, sizes or header. Inside a git repo the file list
is git's (tracked plus untracked, `.gitignore` respected); elsewhere
it is a plain walk, and dot-directories are included; `-a` also
includes gitignored files such as `target/`, otherwise left out. Depth is
unlimited by default; `-l LEVEL` caps it and summarises hidden
levels. `--lines` adds line counts in dark gray, bold white over
3000 lines. `-af` / `--auto-filter` opts into codemap's auto filter:
temp, fixture, cache, `target`, `node_modules`, `vendor`,
`__pycache__` and similar build/dependency/noise directories are
skipped, only the top code extensions plus recognised source
extensions are kept, bulk binary assets are dropped, and a footer
says what was filtered; an explicit `-is` replaces the extension
part. `-i` numbers the entries in display order (down each grid
column) and publishes `$aN` as usual; collapsed runs and folded
tests get no number, since they are not single paths. `-c` cannot
combine with `-j`, `-f`, `-s` or `-sp`.

`-xf` excludes file names by regex, `-xd` excludes directory names by
glob, and `-xdr` excludes directory names by regex. Quote patterns and
repeat a flag to supply multiple patterns. Matching is case-insensitive and
uses the entry name at every depth, including in JSON. Regex patterns use
Bash extended regular expressions. Excluded directories are skipped during
tree traversal. A displayed folder's counts and sizes are calculated
independently of the exclusion filters.

`-sp` accepts comma-separated keys in priority order. These apply at each
level, with name order breaking ties.

| Keys | Sort |
| --- | --- |
| `n`, `name` / `nd` | Name ascending / descending |
| `df` / `ff` | Directories first / files first |
| `s` / `sd` | Apparent size ascending / descending |
| `dm` / `dmd` | Modified time ascending / descending |
| `dc` / `dcd` | Creation time ascending / descending, where available |
| `la` / `lad` | Access time ascending / descending |
| `fp` / `fpd` | Full path ascending / descending |
| `t` / `td` | Extension ascending / descending |

JSON output is always an array. Each entry has `Name`, `FullName` (an
absolute Bash path), and `IsDirectory`. Files have a `Length` in bytes
or `null` if unavailable. Expanded directories have a `Children` array.
Combine `-j` with `-i` to include `Index` and publish the shared numbers.
`-s` measures the apparent size of each displayed entry. Text output uses
whole units based on powers of 1024, such as `800 B` and `1 KB`. Folder totals
include descendants even when `-l` limits the display. With `-j -s`,
folders also get a numeric `Length` in bytes, or `null` if unavailable.
`--lines` displays file newline counts like `wc -l`, for example `L42`.
An unterminated last line adds zero to the count. With `-j --lines`, files
get a numeric `Lines` or `null` if unavailable. Combine `--lines` and
`-s` to show both metrics.
Measurements use the native helper when built and GNU tools otherwise.
Use `bash ./dsa.bash` with the same flags for standalone output.

## Native metrics helper

Build the helper for the environment where you run Bash, such as Windows
for Git Bash or Linux for WSL.

```bash
cargo build --release --manifest-path metrics/Cargo.toml
source ./metrics.bash
powerpath_metrics both ./README.md ./tests | tr '\0' '\n'
```

`size` returns apparent bytes. `both` returns bytes and newline counts
separated by a tab. The helper emits one NUL-terminated record per input
path, in argument order, with `?` for an unavailable result. It counts
newline bytes in regular files and includes each path in the recursive
size total, including hard-linked entries. It follows symlinks passed as
arguments and skips traversal through symlinks encountered inside a directory.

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
default, see Colors) and paths are gray. Paths under your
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

Agents: see [docs/agent-reference.md](docs/agent-reference.md) for the
short discovery/execution/receipt reference. Tasks named `list` or `run`
are run unambiguously with `pp task run list` / `pp task run run`; bare
`pp task list` always lists.

## Numbered directory navigation

```bash
asd
asd 1          # enter the folder or open the file shown as 1
asd -c 1       # copy entry 1 (file or folder) to the clipboard
asd ..         # move to the parent directory and list it
asd -          # go back using asd's recent history
asd "$HOME"    # navigate directly to a directory
```

In a terminal, `asd` uses up to four equal-width columns, fills each column
from top to bottom, and shows a file and folder count below the listing.
Long names are shortened to fit; `asd -f` (or `--full`) shows full names
in `ls`-style variable-width columns using the whole terminal width.
Piped or redirected output uses one
entry per line. The default order is **last modified, newest first**. Each
successful listing replaces the numbered list. An indexed folder changes the current directory
and shows a fresh list; an indexed file opens with the default application and
leaves the current directory and list alone. Opening a file uses Windows shell
associations from Git Bash and WSL (via PowerShell `Invoke-Item`, or
`wslview` when present), `open` on macOS, or `xdg-open` on Linux.
`asd -c INDEX` copies the file or folder itself to the clipboard, ready to
paste into Explorer, Finder, a file manager, or a browser upload: Windows
file-drop list from Git Bash/WSL, POSIX file on macOS, `text/uri-list` via
`wl-copy`/`xclip` on Linux. Bookmarks shared between Git Bash and WSL are
translated between `/c/...` and `/mnt/c/...` path forms automatically.

```bash
asd -a                 # include hidden entries this time
asd -f                 # full names, ls-style columns
asd -is '*.md'         # show only Markdown entries (also -is md)
asd -is '*.md,*.py'    # isolate several types at once
asd -df 0              # hide files; saved across sessions
asd -dd 0              # hide directories; saved across sessions
asd -df 1 -dd 1        # restore both
asd -sort n            # alphabetical for this listing
asd -s                 # show entry sizes and the current folder's total
asd --lines            # show newline counts for displayed files
asd -sort s            # largest first; measures visible folders recursively
asd -mf README.md 30 2 # exact-name files modified in the last 30s, 2 levels down
asd -mfd docs 60       # exact-name folders modified in the last 60s
```

`-mf NAME [SECONDS [DEPTH]]` finds files named `NAME` or
`NAME.<ext>` (case-sensitive stem, so `-mf README` finds `README.md`) under the current directory, modified within
`SECONDS` (0 or omitted = any age), searching `DEPTH` levels down
(0 or omitted = current directory only); `-mfd` is the same for
folders. Results are numbered newest first with their age, so
`asd INDEX` and `$aINDEX` work on them. `.git` is never searched.

| Sort modes | Order |
| --- | --- |
| `n`, `nd` | Name, ascending / descending |
| `dm`, `dmd` | Modified, oldest / newest first |
| `la`, `lad` | Accessed, oldest / newest first |
| `dc`, `dcd` | Created, oldest / newest first; unavailable timestamps go last |
| `s` | Apparent size, largest first |
| `t` | Folders first, then files by extension |

The filters are saved to `$XDG_CONFIG_HOME/powerpath-bash/asd.conf`, or
`~/.config/powerpath-bash/asd.conf` when no absolute XDG config path is set.
`asd -s` shows the apparent size of each displayed entry and a
total for the current directory, using the same size units as `dsa`.
`asd --lines` shows newline counts for displayed files.
Use `asd -s --lines` for both. The entry metrics use the same helper as
`dsa` and keep the existing navigation indices.

Regular listings don't walk directory trees to calculate sizes. Size tools
don't follow symbolic links during a recursive count. The time and size
modes target GNU coreutils on Linux, WSL, and Git Bash.

Use `asd ./3` to visit a directory literally named `3`. A failed selection
doesn't change your working directory.

## Tests

Run from the checkout:

```bash
bash tests/asd.bash
bash tests/display.bash
bash tests/dsa.bash
bash tests/pp.bash
bash tests/colors.bash
bash tests/index-vars.bash
bash tests/install.bash
bash tests/updates.bash
```
