# PowerPath Bash

`asd` lists a directory and lets you jump to a numbered folder.

## Install

From this checkout, in Bash:

```bash
bash ./install.sh
```

Open a new Bash window and run `asd`. The installer adds a marked hook to
`~/.bashrc` and the first readable Bash login file (`~/.bash_profile`,
`~/.bash_login`, or `~/.profile`). That covers Git Bash login windows as
well as regular interactive Bash sessions. If no login file exists, it
creates `~/.bash_profile`. No admin access is needed.

- `bash ./install.sh --dry-run` shows the files the installer would touch.
- `bash ./install.sh --uninstall` removes its marked hooks but leaves
  manual startup entries alone. A window that already loaded `asd` keeps
  it until that shell closes.
- Rerunning installation doesn't duplicate hooks. If you move the checkout,
  rerun the installer from its new location. You can also rerun it if you
  change which profile Bash reads. Symlinked startup files are not edited.
- To try `asd` in the current window without installing, run `source ./asd.bash`.
  Don't run `bash asd.bash`: it can't change the caller's directory.

Requires Bash 4.4 or newer. The automated checks run on Linux with Bash
5.2; Git Bash and macOS aren't covered by that test run.

## Try it

```bash
asd
asd 1          # enter the folder or open the file shown as 1
asd ..         # move to the parent directory and list it
asd -          # go back using asd's recent history
asd "$HOME"    # navigate directly to a directory
```

The default order is **last modified, newest first**. Each successful listing
replaces the numbered list. An indexed folder changes the current directory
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
doesn't change your working directory. The shared `pp` and `dsa` index is
not implemented yet.

Run the checks from the checkout with `bash tests/asd.bash`,
`bash tests/display.bash`, and `bash tests/install.bash`.
