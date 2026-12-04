# PowerPath Bash

Phase 1: `asd` lists a directory and lets you jump to a numbered folder.
It changes directories in the current shell, so **source** the function
rather than running the file with `bash asd.bash`.

From this checkout, run:

```bash
source ./asd.bash
asd
asd 1          # enter folder 1 from the latest listing
asd ..         # move to the parent directory and list it
asd -          # go back using asd's recent history
asd "$HOME"    # navigate directly to a directory
```

For regular use, add `source /absolute/path/to/powerpath-bash/asd.bash` to
your Bash startup file. Requires Bash 4.4 or later; Phase 1 was tested on
Linux with Bash 5.2.

The list is sorted by name in byte order, omits hidden entries, and is
replaced after each successful listing. Use `asd ./3` to visit a directory
literally named `3`. A failed selection doesn't change your working
directory. Files appear in the list but can't be opened by index yet.
Bookmark and tree integration, display options, and file opening are
outside Phase 1.

Run the checks from the checkout with `bash tests/asd.bash`.
