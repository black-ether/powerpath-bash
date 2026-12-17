# Shared numbered listings

One numbering across `asd`, `dsa -i`, and `pp ls` — plus `$a1`, `$a2`, … variables.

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

