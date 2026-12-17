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

| | |
| --- | --- |
| [**asd**](docs/asd.md) | Numbered navigation. Full-name columns, type isolation (`-is md,py`), exact-name search (`-mf README 30 2`). |
| [**dsa**](docs/dsa.md) | Directory tree. Compact repo view (`-c`), line counts, auto-filter, JSON, binary finder (`-is bin`). |
| [**pp**](docs/pp.md) | Bookmarks, command snippets (`pp run --source setp`), and verified project tasks. |

All three share one numbering — and publish `$a1`, `$a2`, … so any
command can use an entry by number.
[How it works](docs/shared-listings.md).

Colors are yours: one small
[`colors.conf`](docs/getting-started.md#colors) for files, folders,
and bookmarks.

---

<p align="center">
  <code>asd --help</code> · <code>dsa --help</code> · <code>pp --help</code>
</p>
