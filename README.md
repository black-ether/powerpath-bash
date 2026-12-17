<p align="center">
  <img src="assets/banner.png" alt="PowerPath Bash" width="100%">
</p>

<p align="center">
  <strong>Every listing numbered. Every path one keystroke away.</strong>
</p>

<p align="center">
  <code>asd</code> navigates. <code>dsa</code> shows the tree. <code>pp</code> remembers.
</p>

---

```bash
asd              # list, numbered
asd 2            # enter folder 2 — or open file 2
rm "$a3"         # every entry is also $a1, $a2, $a3, …
dsa -c           # the whole repo, one clean tree
pp ls            # your bookmarks, numbered
```

## Install

```bash
curl -fsSL https://github.com/black-ether/powerpath-bash/releases/latest/download/bootstrap.sh | bash
```

Or from source: `git clone` this repo, then `bash ./install.sh`.
Requires Bash 4.4+ and GNU coreutils. Linux, WSL, and Git Bash.
Details in [Getting started](docs/getting-started.md).

## The tools

### pp — remembers

Bookmarks for files and folders, command snippets that can change
your shell (`pp run --source setp`), and verified project tasks.
File and folder bookmarks get their own colors. [Guide](docs/pp.md)

![pp ls — numbered bookmarks](assets/pp-ls.webp)

### asd — navigates

Numbered listings you act on by number. Full-name columns, type
isolation (`-is md,py`), exact-name search (`-mf README 30 2`).
[Guide](docs/asd.md)

![asd 2 — numbered directory listing](assets/asd.webp)

### dsa — shows the tree

From one level to a clean whole-repo compact tree, with line
counts, auto-filter, JSON, and a binary finder (`-is bin`).
[Guide](docs/dsa.md)

![dsa -c -is "*.rs" --lines -i — compact tree, numbered](assets/dsa-compact.webp)

All three share one numbering — and publish `$a1`, `$a2`, … so any
command can use an entry by number.
[How it works](docs/shared-listings.md).

That includes tools PowerPath knows nothing about. Here entry 23
from the tree above opens straight in
[gev](https://github.com/black-ether/gev)'s editor:

```bash
gev open $a23
```

![gev open $a23 — entry 23 in the gev editor](assets/gev-editor.webp)

Colors are yours: one small
[`colors.conf`](docs/getting-started.md#colors) for files, folders,
and bookmarks.

---

<p align="center">
  <code>asd --help</code> · <code>dsa --help</code> · <code>pp --help</code>
</p>
