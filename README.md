# PowerPath Bash

`pp` saves file and directory bookmarks. `asd` lists directories and opens
numbered entries from either command. `dsa` lists a directory with rounded tree branches.

## Install

From this checkout, in Bash:

```bash
bash ./install.sh
```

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
- To try the commands in the current window, run `source ./asd.bash`,
  `source ./pp.bash`, or `source ./dsa.bash`.

Requires Bash 4.4 or newer and GNU coreutils for path resolution and sizes.

## Directory tree

```bash
dsa                   # list immediate files and directories
dsa -d                # list only immediate directories
dsa ./project -d      # list directories at a specific path
dsa -l 1              # include one level below the immediate entries
dsa -d -l 2           # show only directories, two levels below the immediate entries
dsa -i -l 1           # number entries in display order, including nested entries
```

The default depth is `-l 0`. The tree uses UTF-8 line drawing, omits names
that start with a dot, and skips traversal through directory symlinks.
Source `dsa.bash` or use the installed function to share numbered paths in
the current shell. After `dsa -i`, run `asd 2` to open entry 2 or
`pp add -i 2` to bookmark it. `pp add -i` also accepts numbers from
`asd` and `pp ls`. A plain `dsa` listing leaves the shared numbers intact.
You can run `bash ./dsa.bash [-d] [-i] [-l level] [path]` to print a tree
from a separate process.

## Bookmarks

```bash
pp add                            # bookmark the current directory
pp add project                    # name the current directory project
pp add notes.txt                  # bookmark an existing file
pp add "$HOME/Documents" docs      # save a path with a custom name
pp add -g work                    # bookmark the current directory in work
pp ls                             # show default bookmarks with their indices
pp ls -g work -s                   # show work bookmarks and apparent sizes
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

`asd` uses the latest numbered listing from `pp ls` or `asd` in the current
shell. `pp rename` and `pp remove` use the last bookmark listing, even after
`asd` lists a directory. Run `pp ls` directly in the shell to select indices.

Bookmarks are stored in `bookmarks` beside `pp.bash` by default. If
`$XDG_DATA_HOME` is an absolute path, `pp` uses
`$XDG_DATA_HOME/powerpath-bash/bookmarks` instead.

## Try it

```bash
asd
asd 1          # enter the folder or open the file shown as 1
asd ..         # move to the parent directory and list it
asd -          # go back using asd's recent history
asd "$HOME"    # navigate directly to a directory
```

In a terminal, `asd` fits the numbered entries into columns and fills each
column from top to bottom, like `ls`. Piped or redirected output uses one
entry per line. The default order is **last modified, newest first**. Each
successful listing replaces the numbered list. An indexed folder changes the current directory
and shows a fresh list; an indexed file opens with the default application and
leaves the current directory and list alone. Opening a file uses Windows shell
associations from Git Bash, `xdg-open` on Linux, or `wslview` when present
in WSL. The launcher needs to be available.

```bash
asd -a                 # include hidden entries this time
asd -df 0              # hide files; saved across sessions
asd -dd 0              # hide directories; saved across sessions
asd -df 1 -dd 1        # restore both
asd -sort n            # alphabetical for this listing
asd -s                 # show total apparent bytes for this directory
asd -sort s            # largest first; measures visible folders recursively
```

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
Regular listings don't walk directory trees to calculate sizes. Size tools
don't follow symbolic links during a recursive count. The time and size
modes target GNU coreutils on Linux, WSL, and Git Bash.

Use `asd ./3` to visit a directory literally named `3`. A failed selection
doesn't change your working directory.

Run the checks from the checkout with `bash tests/asd.bash`,
`bash tests/display.bash`, `bash tests/pp.bash`, and `bash tests/install.bash`.
