# asd — numbered directory navigation

List a directory, then act on entries by number. See also [shared numbered listings](shared-listings.md) and [colors](getting-started.md#colors).

## Numbered directory navigation

```bash
asd
asd 1          # enter the folder or open the file shown as 1
asd -c 1       # copy entry 1 (file or folder) to the clipboard
asd -c ./file  # copy by path instead of index
asd -cp 1      # copy entry 1's path as text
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
asd -mf '*1f767*' 0 3  # glob pattern: names containing 1f767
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

