#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
sandbox=$(mktemp -d)
sandbox=$(cd "$sandbox" && pwd -P)
trap 'rm -rf -- "$sandbox"' EXIT
export XDG_DATA_HOME=$sandbox/data XDG_CONFIG_HOME=$sandbox/config
config=$XDG_CONFIG_HOME/powerpath-bash/colors.conf
mkdir -p "${config%/*}" "$sandbox/tree/folder"
touch "$sandbox/tree/file.txt"
source "$repo/asd.bash"
source "$repo/dsa.bash"
source "$repo/pp.bash"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
equal() { [[ $1 == "$2" ]] || fail "expected $(printf '%q' "$2"), got $(printf '%q' "$1")"; }

# Loaders assign the caller's color variables; presets are the defaults.
check_loaders() {
    local file_color=$'\e[32m' folder_color=$'\e[1;32m' name_color=$'\e[1;32m'
    _asd_load_colors
    equal "$file_color" "$1"
    equal "$folder_color" "$2"
    file_color=$'\e[32m' folder_color=$'\e[1;32m'
    _dsa_load_colors
    equal "$file_color" "$1"
    equal "$folder_color" "$2"
    _pp_load_colors
    equal "$name_color" "$3"
}

# No config file: defaults stay.
check_loaders $'\e[32m' $'\e[1;32m' $'\e[1;32m'
printf 'ok - missing colors.conf keeps defaults\n'

# BOM, CRLF, comments, spacing, case and commas are tolerated; an invalid
# line keeps the earlier value instead of resetting it.
printf '\xef\xbb\xbf# comment\r\nfile = bright-cyan # files\r\nFOLDER=bold, blue\r\nbookmark=none\r\nbogus=red\r\nfile=notacolor\r\n' \
    > "$config"
check_loaders $'\e[96m' $'\e[1;34m' ''
printf 'ok - colors.conf parsing and invalid lines\n'

# Raw ANSI codes work, and an empty value means no color.
printf 'file=38;5;196\nfolder=\nbookmark=bold underline magenta\n' > "$config"
check_loaders $'\e[38;5;196m' '' $'\e[1;4;35m'
printf 'ok - raw ANSI codes and empty values\n'

# Without an absolute XDG config path, ~/.config is used.
mkdir -p "$sandbox/home/.config/powerpath-bash"
printf 'file=red\nfolder=bold yellow\nbookmark=cyan\n' \
    > "$sandbox/home/.config/powerpath-bash/colors.conf"
(
    unset XDG_CONFIG_HOME
    HOME=$sandbox/home
    check_loaders $'\e[31m' $'\e[1;33m' $'\e[36m'
)
printf 'ok - HOME fallback config path\n'

# Terminal listings actually use the configured colors, and NO_COLOR wins.
if command -v python3 >/dev/null 2>&1 && python3 -c 'import pty' 2>/dev/null; then
    printf 'file=red\nfolder=bold blue\nbookmark=magenta\nbookmark-file=cyan\n' > "$config"
    REPO=$repo SANDBOX=$sandbox python3 - <<'PYEOF' || fail 'pty color checks'
import fcntl, os, pty, select, struct, subprocess, termios, time

repo, sandbox = os.environ["REPO"], os.environ["SANDBOX"]

def run(command, env_extra=None):
    env = dict(os.environ, TERM="xterm", COLUMNS="80")
    env.update(env_extra or {})
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
    proc = subprocess.Popen(["bash", "-c", command], stdout=slave,
                            stderr=slave, stdin=subprocess.DEVNULL, env=env)
    os.close(slave)
    out = b""
    deadline = time.time() + 10
    while time.time() < deadline:
        ready, _, _ = select.select([master], [], [], 0.1)
        if ready:
            try:
                chunk = os.read(master, 4096)
            except OSError:
                break
            if not chunk:
                break
            out += chunk
        if proc.poll() is not None and not ready:
            break
    proc.wait(timeout=10)
    os.close(master)
    assert proc.returncode == 0, (command, out)
    return out

base = f'source "{repo}/asd.bash"; source "{repo}/dsa.bash"; ' \
       f'source "{repo}/pp.bash"; cd "{sandbox}/tree"; '
out = run(base + "asd")
assert b"\x1b[31mfile.txt" in out, out
assert b"\x1b[1;34mfolder" in out, out
out = run(base + "dsa -l 1")
assert b"\x1b[31mfile.txt" in out, out
assert b"\x1b[1;34mfolder" in out, out
out = run(base + "pp add -p . -N treemark >/dev/null; pp add -p file.txt -N filemark >/dev/null; pp ls")
# Folder bookmark keeps bookmark= (magenta); file bookmark uses
# bookmark-file= (cyan).
assert b"\x1b[35mtreemark" in out, out
assert b"\x1b[36mfilemark" in out, out
out = run(base + "asd", {"NO_COLOR": "1"})
assert b"\x1b[31m" not in out and b"\x1b[1;34m" not in out, out
PYEOF
    printf 'ok - terminal listings use configured colors\n'
else
    printf 'ok - terminal color checks skipped (no python3/pty)\n'
fi
