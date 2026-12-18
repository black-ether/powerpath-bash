# dsa — directory tree

Rounded tree branches for orientation, from a single level to a clean whole-repo compact tree. See also [shared numbered listings](shared-listings.md).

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
dsa -mf '*1f767*' 0 3  # glob pattern: names containing 1f767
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

