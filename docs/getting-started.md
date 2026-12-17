# Getting started

Install, colors, help, and updates.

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
#bookmark-file=green
#bookmark-folder=bold green
```

`file` and `folder` color the names in `asd` and `dsa` listings (including
the `dsa` root folder); `bookmark` colors bookmark names in `pp ls`,
and `bookmark-file` / `bookmark-folder` override it for file and
folder bookmarks separately (unset kinds keep the `bookmark` color). A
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

