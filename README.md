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
asd 1          # enter folder 1 from the latest listing
asd ..         # move to the parent directory and list it
asd -          # go back using asd's recent history
asd "$HOME"    # navigate directly to a directory
```

The list is sorted by name in byte order, omits hidden entries, and is
replaced after each successful listing. Use `asd ./3` to visit a directory
literally named `3`. A failed selection doesn't change your working
directory. Files appear in the list but can't be opened by index yet.
Bookmark and tree integration, display options, and file opening are
outside Phase 1.

Run the checks from the checkout with `bash tests/asd.bash` and
`bash tests/install.bash`.
