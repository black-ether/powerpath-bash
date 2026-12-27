#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
sandbox=$(mktemp -d)
# Canonicalise: on Git Bash mktemp gives /tmp/... while stored bookmark
# paths use the /c/Users/.../Temp/... form of the same directory.
sandbox=$(cd "$sandbox" && pwd -P)
trap 'rm -rf -- "$sandbox"' EXIT
export XDG_DATA_HOME=$sandbox/data XDG_CONFIG_HOME=$sandbox/config
source "$repo/asd.bash"
source "$repo/pp.bash"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
view=$sandbox/view
mkdir -p "$sandbox/current" "$sandbox/work space/child"
cd "$sandbox/current"
printf 'test' > notes.txt
pp add
pp add project
pp add notes.txt
pp add -g work "$sandbox/work space" 'work area'
pp add -g work -p "$sandbox/work space/child"
if pp add -p missing 2>/dev/null; then fail 'accepted a nonexistent explicit path'; fi
[[ $(pp ls -a) == $'default\nwork' ]] || fail 'group catalog'
[[ $(pp ls -g empty) == $'Bookmarks · empty\n\n  (empty)' ]] || fail 'empty group display'
pp ls -s > "$view"
grep -Fq '1  project' "$view" || fail 'current directory label'
grep -Fq '4 bytes' "$view" || fail 'file size'
grep -Eq '^  #  Name +Path +Size$' "$view" || fail 'missing aligned size header'
HOME=$sandbox pp ls -g work > "$view"
grep -Fq '~/work space/' "$view" || fail 'home path or directory suffix'
[[ ${_asd_paths[1]} == "$sandbox/work space" ]] || fail 'display path leaked into the shared index'
_pp_shorten '/some/long/folder/notes.md' 16 rendered
[[ $rendered == *'…'*notes.md ]] || fail 'shortened path lost the filename'

pp ls -g work > "$view"
asd 1 > /dev/null
[[ $PWD == "$sandbox/work space" ]] || fail 'bookmark did not change the caller directory'
asd 1 > /dev/null
[[ $PWD == "$sandbox/work space/child" ]] || fail 'asd directory listing did not replace navigation indices'
pp rename 1 workspace
pp remove 2
pp ls -g work > "$view"
grep -Fq '1  workspace' "$view" || fail 'rename did not use the last bookmark listing'
if grep -Fq '2  child' "$view"; then fail 'removed bookmark still listed'; fi

bash -c 'source "$1"; pp ls > /dev/null; pp rename 1 updated' bash "$repo/pp.bash"
pp ls > "$view"
grep -Fq '1  updated' "$view" || fail 'bookmarks did not persist across shells'
bash -c 'source "$1"; pp ls > /dev/null; pp rename 1 changed' bash "$repo/pp.bash"
if pp remove 1 2>/dev/null; then fail 'removed a bookmark changed in another shell'; fi

pp ls > "$view"
_asd_open_file() { opened=$1; }
asd 2
[[ $opened == "$sandbox/current/notes.txt" ]] ||
    fail "did not open the bookmarked file: opened=[$opened] index2=[${_asd_paths[2]-}] sandbox=[$sandbox]"
pp remove 2
if asd 2 > /dev/null 2>&1; then fail 'asd accepted a removed bookmark'; fi

label=$'a tab\tand a newline\n'
pp add -g unusual -N "$label"
pp ls -g unusual > "$view"
printf -v quoted '%q' "$label"
grep -Fq -- "$quoted" "$view" || fail 'label did not round-trip'

pp add -N hello -c 'printf "%s\n" "$1" | tr "[:lower:]" "[:upper:]"'
[[ $(pp commands) == hello ]] || fail 'command bookmark listing'
[[ $(pp show hello) == *'printf'* ]] || fail 'pp show did not print saved code'
if pp show missing 2>/dev/null; then fail 'pp show accepted unknown command'; fi
[[ $(pp run hello 'two words') == 'TWO WORDS' ]] || fail 'bookmarked command lost its arguments'
pp add -N setproxy -c 'export PP_TEST_PROXY=http://127.0.0.1:17890'
[[ $(pp run setproxy 2>&1) == *'child shell'*'--source setproxy'* ]] ||
    fail 'pp run did not warn about child-shell exports'
[[ -z ${PP_TEST_PROXY-} ]] || fail 'child-shell export leaked into session'
pp run --source setproxy 2>/dev/null
[[ $PP_TEST_PROXY == http://127.0.0.1:17890 ]] || fail 'pp run --source did not export'
unset PP_TEST_PROXY
[[ $(bash -c 'source "$1"; pp run hello persisted' bash "$repo/pp.bash") == PERSISTED ]] ||
    fail 'command bookmark did not persist across shells'
pp add -N delayed -c 'touch "$1"; exit 17'
[[ ! -e $sandbox/ran ]] || fail 'saving a command executed it'
status=0
pp run delayed "$sandbox/ran" || status=$?
[[ $status == 17 && -f $sandbox/ran ]] || fail 'running a command lost its side effect or exit status'
if pp add -N ../escape -c 'true' 2>/dev/null || pp run unknown 2>/dev/null ||
    pp add -N hello -c 'if' 2>/dev/null; then fail 'accepted an invalid command bookmark'; fi
[[ $(pp run hello still) == STILL ]] || fail 'invalid replacement overwrote a command'
pp add -N hello -c 'printf "%s\n" replaced'
[[ $(pp run hello) == replaced ]] || fail 'saving an existing name did not replace the command'
pp add -g work -N hello -c 'printf "work %s\n" "$1"'
pp add -g personal -N hello -c 'printf "%s\n" personal'
pp add -N setproxy -c 'export PP_TEST_PROXY=http://127.0.0.1:9910'
pp run setproxy
[[ -z ${PP_TEST_PROXY-} ]] || fail 'pp run leaked exports into the current shell'
pp run --source setproxy
[[ $PP_TEST_PROXY == http://127.0.0.1:9910 ]] || fail 'pp run --source did not export into the current shell'
unset PP_TEST_PROXY
# On a terminal, pp run reports completion like the PowerShell
# version; piped runs stay silent (asserted by the captures above).
if command -v script >/dev/null; then
    feedback=$(script -qec "bash -c 'source \"$repo/pp.bash\"; pp run setproxy'" /dev/null)
    [[ $feedback == *'Processing complete for command list [setproxy]'* &&
       $feedback == *'(1 Succeeded, 0 Failed / 1 processed)'* &&
       $feedback == *'export PP_TEST_PROXY=http://127.0.0.1:9910'* ]] ||
        fail 'pp run terminal feedback missing'
fi
[[ $(pp commands -g work) == hello ]] || fail 'could not list a command group'
[[ $(pp run -g work hello 'two words') == 'work two words' ]] || fail 'could not run a grouped command'
[[ $(pp run -g personal hello) == personal ]] || fail 'same name collided across groups'
[[ $(pp run -g default hello) == replaced ]] || fail 'default group lost an existing command'
[[ -z $(pp commands -g missing) ]] || fail 'missing group listed commands'
if pp run -g missing hello 2>/dev/null || pp commands -g ../work 2>/dev/null ||
    pp add -g ../work -N hello -c 'true' 2>/dev/null; then fail 'accepted an invalid group lookup or name'; fi

mkdir "$sandbox/test checkout"
cp "$repo/pp.bash" "$sandbox/test checkout/pp.bash"
(
    unset XDG_DATA_HOME
    cd "$sandbox/test checkout"
    source pp.bash
    cd "$sandbox/current"
    pp add -N local
    [[ -f "$sandbox/test checkout/bookmarks" ]] || fail 'default store is not beside pp.bash'
    pp ls > "$view"
    grep -Fq '1  local' "$view" || fail 'could not read the checkout store'
)
printf 'ok - path bookmarks and shared asd indices\n'

mkdir -p "$sandbox/project/.pp/tasks" "$sandbox/project/subdir"
(
    cd "$sandbox/project/subdir"
    tasks=../.pp/tasks
    printf '%s\n' 'printf "%s\n" "$1" > "build result"; printf "built\n"' > "$tasks/build.bash"
    printf '%s\n' 'build result' > "$tasks/build.outputs"
    printf '%s\n' 'grep -Fx -- "$1" "build result"' > "$tasks/build.check.bash"
    report=$(pp task --json build 'two words')
    [[ $report == *'"exit_code":0,"task_exit_code":0,"check_exit_code":0'* &&
       $report == *'{"path":"build result","status":"passed","symlink":false,'* ]] || fail 'successful task report'
    [[ $(cat '../build result') == 'two words' ]] || fail 'task ignored its argument or project root'
    grep -Fq 'built' ../.pp/runs/build.* || fail 'missing task log'
    [[ $PWD == "$sandbox/project/subdir" ]] || fail 'task moved caller directory'

    printf '%s\n' 'true' > "$tasks/missing.bash"
    printf '%s\n' 'absent' > "$tasks/missing.outputs"
    status=0
    report=$(pp task --json missing) || status=$?
    [[ $status == 1 && $report == *'"exit_code":1,"task_exit_code":0'* &&
       $report == *'{"path":"absent","status":"missing","symlink":false,'* ]] || fail 'missing output passed'

    printf '%s\n' 'true' > "$tasks/invalid.bash"
    printf '%s\n' 'exit 9' > "$tasks/invalid.check.bash"
    printf '%s\n' 'build result' > "$tasks/invalid.outputs"
    status=0
    report=$(pp task --json invalid) || status=$?
    [[ $status == 9 && $report == *'"check_exit_code":9'* ]] || fail 'verification failure was ignored'

    printf '%s\n' 'exit 7' > "$tasks/failed.bash"
    printf '%s\n' 'touch checker-ran' > "$tasks/failed.check.bash"
    status=0
    report=$(pp task --json failed) || status=$?
    [[ $status == 7 && $report == *'"task_exit_code":7,"check_exit_code":null'* &&
       ! -e ../checker-ran ]] || fail 'task failure was ignored or verification ran'
)
printf 'ok - project task results, logs, and verification\n'

# Baseline task behaviour pinned before the verified-actions milestones:
# error exits, argument pass-through, and the human summary shape.
mkdir -p "$sandbox/baseline/.pp/tasks" "$sandbox/baseline/sub" "$sandbox/elsewhere"
(
    cd "$sandbox/elsewhere"
    status=0; pp task build 2>/dev/null || status=$?
    [[ $status == 1 ]] || fail 'task outside a project did not exit 1'
)
(
    cd "$sandbox/baseline/sub"
    tasks=../.pp/tasks
    printf '%s\n' 'printf "args:%s:%s\n" "$1" "$2"' > "$tasks/echo.bash"
    status=0; pp task nosuchtask 2>/dev/null || status=$?
    [[ $status == 1 ]] || fail 'unknown task did not exit 1'
    status=0; pp task ../echo 2>/dev/null || status=$?
    [[ $status == 2 ]] || fail 'invalid task name did not exit 2'
    summary=$(pp task echo --help --json)
    [[ $summary == *'echo exited 0'* && $summary == *'Log  '* ]] ||
        fail 'human task summary changed shape'
    grep -Fq 'args:--help:--json' ../.pp/runs/echo.* ||
        fail 'arguments after the task name were not passed through untouched'

    printf '%s\n' 'touch ran-anyway' > "$tasks/escape.bash"
    printf '%s\n' '../outside' > "$tasks/escape.outputs"
    status=0; pp task escape 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ../ran-anyway ]] ||
        fail 'invalid output path did not stop the task before running'

    printf '%s\n' 'printf "ok\n" > made.txt' > "$tasks/make.bash"
    printf '# comment\r\n\r\nmade.txt\r\n' > "$tasks/make.outputs"
    report=$(pp task --json make)
    [[ $report == *'{"path":"made.txt","status":"passed","symlink":false,'* ]] ||
        fail 'outputs comments, blanks, or CRLF were not tolerated'
    [[ $PWD == "$sandbox/baseline/sub" ]] || fail 'task moved caller directory'
)
printf 'ok - project task baseline errors and pass-through\n'

# Foundation hardening: symlinked task/log directories and malformed
# verification configuration stop the task before it runs.
mkdir -p "$sandbox/hardened/.pp/tasks" "$sandbox/outside-tasks" "$sandbox/outside-runs"
printf '%s\n' 'touch ran' > "$sandbox/outside-tasks/evil.bash"
ln -s "$sandbox/outside-tasks" "$sandbox/hardened/.pp/linked-tasks"
mkdir -p "$sandbox/linked/.pp"
ln -s "$sandbox/outside-tasks" "$sandbox/linked/.pp/tasks"
(
    cd "$sandbox/linked"
    status=0; pp task evil 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ran ]] || fail 'symlinked .pp/tasks was not refused'
)
(
    cd "$sandbox/hardened"
    printf '%s\n' 'touch ran' > .pp/tasks/work.bash
    ln -s "$sandbox/outside-runs" .pp/runs
    status=0; pp task work 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ran && -z $(ls -A "$sandbox/outside-runs") ]] ||
        fail 'symlinked .pp/runs was not refused'
    rm .pp/runs
    printf 'not a directory\n' > .pp/runs
    status=0; pp task work 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ran ]] || fail 'non-directory .pp/runs was not refused'
    rm .pp/runs

    mkdir .pp/tasks/work.check.bash
    status=0; pp task work 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ran ]] || fail 'malformed check script was silently ignored'
    rmdir .pp/tasks/work.check.bash
    mkdir .pp/tasks/work.outputs
    status=0; pp task work 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ran ]] || fail 'malformed outputs file was silently ignored'
    rmdir .pp/tasks/work.outputs
    printf '%s\n' '.' > .pp/tasks/work.outputs
    status=0; pp task work 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ran ]] || fail 'dot output path was accepted'
    rm .pp/tasks/work.outputs

    pp task work > /dev/null
    [[ -f ran && $(cat .pp/runs/.gitignore) == '*' ]] ||
        fail 'runs .gitignore was not created with the log directory'
    printf 'custom\n' > .pp/runs/.gitignore
    rm ran
    pp task work > /dev/null
    [[ $(cat .pp/runs/.gitignore) == custom ]] ||
        fail 'existing runs .gitignore was overwritten'

    # Failure injection: a PATH stub makes log creation fail even as root.
    mkdir -p "$sandbox/stub-bin"
    printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$sandbox/stub-bin/mktemp"
    chmod +x "$sandbox/stub-bin/mktemp"
    rm -f ran
    status=0
    message=$(PATH="$sandbox/stub-bin:$PATH" pp task work 2>&1) || status=$?
    [[ $status == 1 && ! -e ran &&
       $message == *'could not create task log'*'task not run'* ]] ||
        fail "log creation failure was not captured independently: $status $message"
    rm "$sandbox/stub-bin/mktemp"
)
printf 'ok - project task filesystem hardening\n'

# Discovery: listing, JSON, and help never execute task code.
mkdir -p "$sandbox/discover/.pp/tasks" "$sandbox/discover/sub" "$sandbox/empty/.pp/tasks"
(
    cd "$sandbox/discover/sub"
    tasks=../.pp/tasks
    printf '%s\n' '#!/usr/bin/env bash' '# desc: Build the thing' \
        'touch discovered-ran' > "$tasks/build.bash"
    printf '%s\n' 'dist/thing' > "$tasks/build.outputs"
    printf '%s\n' 'true' > "$tasks/build.check.bash"
    printf '%s\n' 'true' > "$tasks/test.bash"
    printf '%s\n' 'true' > "$tasks/broken.bash"
    printf '%s\n' '../escape' > "$tasks/broken.outputs"
    printf '%s\n' 'true' > "$tasks/orphan.check.bash"
    printf '%s\n' 'true' > "$tasks/not a task.bash"
    {
        printf '#!/usr/bin/env bash\n'
        for i in $(seq 1 25); do printf '# filler %s\n' "$i"; done
        printf '# desc: Too late\ntrue\n'
    } > "$tasks/late.bash"

    listing=$(pp task)
    [[ $listing == *'build'*'Build the thing'*'[check]'*'[outputs: 1]'* ]] ||
        fail 'human listing missed description or markers'
    [[ $listing == *'broken'*'[outputs: invalid]'* ]] ||
        fail 'human listing hid a malformed task'
    [[ $listing != *orphan* && $listing != *'not a task'* ]] ||
        fail 'listing included a check script or invalid name'
    [[ $listing != *'Too late'* ]] || fail 'description read past 20 lines'
    [[ $(pp task --list) == "$listing" ]] || fail '--list differs from bare pp task'
    [[ ! -e ../discovered-ran ]] || fail 'discovery executed task code'

    report=$(pp task --json)
    [[ $report == *'"schema":1'* &&
       $report == *'"name":"build","description":"Build the thing","has_check":true,"outputs":["dist/thing"],"error":null'* &&
       $report == *'"name":"test","description":null,"has_check":false,"outputs":[],"error":null'* &&
       $report == *'"name":"broken","description":null,"has_check":false,"outputs":null,"error":"output must be a project-relative path: ../escape"'* ]] ||
        fail "JSON discovery shape: $report"
    [[ ! -e ../discovered-ran ]] || fail 'JSON discovery executed task code'

    help=$(pp task --help)
    [[ $help == *'Usage: pp task'* && $help == *'# desc:'* ]] || fail 'task help'
    [[ $(pp task --json --help) == "$help" ]] || fail '--help did not win over --json'
    status=0; pp task --bogus 2>/dev/null || status=$?
    [[ $status == 2 ]] || fail 'unknown task option did not exit 2'
    [[ $(pp task -- test > /dev/null; echo $?) == 0 ]] || fail '-- terminator broke running'
    status=0; pp task build.check 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ../discovered-ran ]] ||
        fail 'reserved .check suffix was executed as a task'
    status=0; pp task build.CHECK 2>/dev/null || status=$?
    [[ $status == 2 ]] || fail 'reserved .check suffix was not case-insensitive'
    message=$(pp task biuld 2>&1) && fail 'unknown task succeeded'
    [[ $message == *'unknown project task: biuld (available: '*build*test*')'* ]] ||
        fail "unknown task did not list available tasks: $message"
)
(
    cd "$sandbox/empty"
    [[ $(pp task) == 'No tasks in '*'/empty/.pp/tasks' ]] || fail 'empty listing'
    [[ $(pp task --json) == *'"tasks":[]}' ]] || fail 'empty JSON discovery'
)
(
    cd "$sandbox/elsewhere"
    status=0; pp task 2>/dev/null || status=$?
    [[ $status == 1 ]] || fail 'listing outside a project did not exit 1'
)
printf 'ok - project task discovery, listing, and help\n'

# Streaming, presentation-flag conflicts, tee failure, and stdin policy.
mkdir -p "$sandbox/stream/.pp/tasks"
(
    cd "$sandbox/stream"
    printf '%s\n' 'printf "live:%s\n" "$1"; printf "err-line\n" >&2' \
        > .pp/tasks/talk.bash
    captured=$(pp task talk hello)
    [[ $captured != *'live:hello'* && $captured == *'talk exited 0'* ]] ||
        fail 'piped output was not captured-only by default'
    streamed=$(pp task --stream talk hello)
    [[ $streamed == *'live:hello'* && $streamed == *'err-line'* &&
       $streamed == *'talk exited 0'* ]] || fail '--stream did not stream live output'
    grep -Fq 'live:hello' .pp/runs/talk.* || fail 'streamed output missing from log'
    quiet=$(pp task --quiet --quiet talk hello)
    [[ $quiet != *'live:hello'* ]] || fail '--quiet streamed output'
    status=0; pp task --stream --quiet talk hello 2>/dev/null || status=$?
    [[ $status == 2 ]] || fail '--stream --quiet conflict not rejected'
    status=0; pp task --json --stream talk hello 2>/dev/null || status=$?
    [[ $status == 2 ]] || fail '--json --stream conflict not rejected'
    streamed=$(pp task --stream talk --quiet)
    [[ $streamed == *'live:--quiet'* ]] ||
        fail 'presentation flag after the name was not passed through'

    # tee failure is captured independently of the task status.
    printf '%s\n' '#!/usr/bin/env bash' 'cat > /dev/null' 'exit 9' \
        > "$sandbox/stub-bin/tee"
    chmod +x "$sandbox/stub-bin/tee"
    status=0
    message=$(PATH="$sandbox/stub-bin:$PATH" pp task --stream talk hello 2>&1) ||
        status=$?
    [[ $status == 1 && $message == *'talk exited 0'* &&
       $message == *'tee exited 9'* ]] ||
        fail "tee failure not captured independently: $status $message"
    rm "$sandbox/stub-bin/tee"

    printf '%s\n' 'if IFS= read -r line; then printf "%s\n" "$line" > read.txt; else printf "eof\n" > read.txt; fi' \
        > .pp/tasks/reader.bash
    printf 'secret\n' | pp task --json reader > /dev/null
    [[ $(cat read.txt) == eof ]] || fail 'JSON mode did not use /dev/null stdin'
    printf 'secret\n' | pp task --quiet reader > /dev/null
    [[ $(cat read.txt) == secret ]] || fail 'non-JSON mode did not inherit stdin'
)
printf 'ok - project task streaming and stdin policy\n'

# Bounded failure diagnostics in the summary and the JSON receipt.
mkdir -p "$sandbox/diag/.pp/tasks"
(
    cd "$sandbox/diag"
    printf '%s\n' 'for i in $(seq 1 30); do printf "line-%s\n" "$i"; done; exit 4' \
        > .pp/tasks/noisy.bash
    status=0; summary=$(pp task noisy) || status=$?
    [[ $status == 4 && $summary == *'Last log lines:'* &&
       $summary == *'line-30'* && $summary == *'line-11'* &&
       $summary != *'line-10'* && $summary != *'line-1'$'\n'* ]] ||
        fail "failure tail not bounded to 20 lines: $summary"
    status=0; report=$(pp task --json noisy) || status=$?
    [[ $status == 4 && $report == *'"log_error":null,"log_tail":"line-11'* &&
       $report == *'line-30"'* ]] || fail "JSON log_tail missing or unbounded: $report"
    printf '%s\n' 'printf "fine\n"' > .pp/tasks/fine.bash
    report=$(pp task --json fine)
    [[ $report == *'"log_tail":null'* ]] || fail 'success receipt log_tail not null'

    printf '%s\n' 'printf "x%.0s" $(seq 1 9000); printf "\nENDMARK\n"; exit 1' \
        > .pp/tasks/huge.bash
    status=0; report=$(pp task --json huge) || status=$?
    [[ $status == 1 && $report == *'[truncated]'* && $report == *'ENDMARK'* &&
       ${#report} -lt 5000 ]] || fail "byte bound not applied: ${#report} bytes"

    printf '%s\n' 'printf "bad\001\002bytes\n"; exit 1' > .pp/tasks/ctrl.bash
    status=0; report=$(pp task --json ctrl) || status=$?
    [[ $status == 1 && $report == *'"log_tail":"badbytes"'* ]] ||
        fail "control characters not stripped from log_tail: $report"
)
printf 'ok - project task bounded failure diagnostics\n'

# JSON validity, terminal-default streaming, and interrupted execution.
# These need python3 for a pty and a JSON parser; skip where unavailable.
if command -v python3 >/dev/null 2>&1 && python3 -c 'import pty' 2>/dev/null; then
    mkdir -p "$sandbox/pty/.pp/tasks"
    printf '%s\n' '# desc: Talk' 'printf "live-line\n"; sleep 2; printf "done-line\n"' \
        > "$sandbox/pty/.pp/tasks/talk.bash"
    printf '%s\n' 'printf "ready\n"; sleep 30; printf "after\n"' \
        > "$sandbox/pty/.pp/tasks/slow.bash"
    printf '%s\n' 'touch checker-ran' > "$sandbox/pty/.pp/tasks/slow.check.bash"
    printf '%s\n' 'printf "boom\n"; exit 3' > "$sandbox/pty/.pp/tasks/boom.bash"
    REPO=$repo SANDBOX=$sandbox python3 - <<'PYEOF' || fail 'pty/interrupt/json checks'
import json, os, pty, select, signal, subprocess, sys, time

repo, sandbox = os.environ["REPO"], os.environ["SANDBOX"]
proj = os.path.join(sandbox, "pty")

def run(args, **kw):
    cmd = f'source "{repo}/pp.bash"; cd "{proj}"; pp task {args}'
    return subprocess.run(["bash", "-c", cmd], capture_output=True,
                          text=True, timeout=20, **kw)

discovery = json.loads(run("--json").stdout)
assert discovery["schema"] == 1
assert {t["name"] for t in discovery["tasks"]} == {"talk", "slow", "boom"}
receipt = json.loads(run("--json boom").stdout)
assert receipt["exit_code"] == 3 and receipt["log_tail"] == "boom"
assert receipt["log_error"] is None

# Default presentation on a terminal streams live, before the task ends.
master, slave = pty.openpty()
cmd = f'source "{repo}/pp.bash"; cd "{proj}"; pp task talk'
proc = subprocess.Popen(["bash", "-c", cmd], stdout=slave, stderr=slave,
                        stdin=subprocess.DEVNULL, close_fds=True)
os.close(slave)
seen, deadline = b"", time.time() + 1.5
while time.time() < deadline and b"live-line" not in seen:
    ready, _, _ = select.select([master], [], [], 0.1)
    if ready:
        seen += os.read(master, 4096)
assert b"live-line" in seen and proc.poll() is None, "output not live on a tty"
proc.wait(timeout=10)
os.close(master)

# SIGINT to the process group: summary survives, check does not run, 130.
cmd = f'source "{repo}/pp.bash"; cd "{proj}"; pp task --stream slow; echo PP_EXIT=$?'
proc = subprocess.Popen(["bash", "-c", cmd], stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT, text=True,
                        start_new_session=True)
time.sleep(1.0)
os.killpg(proc.pid, signal.SIGINT)
out, _ = proc.communicate(timeout=10)
assert "ready" in out and "slow exited 130" in out, out
assert "PP_EXIT=130" in out and "after" not in out, out
assert "Log error" not in out, out
assert not os.path.exists(os.path.join(proj, "checker-ran"))
logs = [f for f in os.listdir(os.path.join(proj, ".pp/runs"))
        if f.startswith("slow.")]
assert logs, "interrupted run left no log"
PYEOF
    printf 'ok - project task json validity, tty streaming, interruption\n'
else
    printf 'ok - project task json/pty checks skipped (no python3/pty)\n'
fi

# Output containment: symlink escape rejected, inside symlink disclosed,
# broken symlink missing, escape created during the run fails verification.
mkdir -p "$sandbox/contain/proj/.pp/tasks" "$sandbox/contain/proj/real" \
    "$sandbox/contain/outside"
printf 'secret\n' > "$sandbox/contain/outside/thing"
printf 'inside\n' > "$sandbox/contain/proj/real/thing"
(
    cd "$sandbox/contain/proj"
    printf '%s\n' 'touch ran' > .pp/tasks/make.bash

    ln -s "$sandbox/contain/outside" dist
    printf '%s\n' 'dist/thing' > .pp/tasks/make.outputs
    status=0; message=$(pp task make 2>&1) || status=$?
    [[ $status == 2 && ! -e ran &&
       $message == *'resolves outside the project'* ]] ||
        fail "intermediate symlink escape not rejected: $status $message"
    rm dist

    ln -s "$sandbox/contain/outside/thing" linked
    printf '%s\n' 'linked' > .pp/tasks/make.outputs
    status=0; pp task make 2>/dev/null || status=$?
    [[ $status == 2 && ! -e ran ]] || fail 'final symlink escape not rejected'
    rm linked

    ln -s real alias
    printf '%s\n' 'alias/thing' > .pp/tasks/make.outputs
    report=$(pp task --json make)
    [[ -e ran && $report == *'"status":"passed","symlink":true'* &&
       $report == *'"containment":"passed"'* &&
       $report == *"$sandbox/contain/proj/real/thing"* ]] ||
        fail "inside symlink not allowed/disclosed: $report"

    ln -s real/gone broken
    printf '%s\n' 'broken' > .pp/tasks/make.outputs
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 1 && $report == *'"status":"missing","symlink":true'* ]] ||
        fail "broken symlink not treated as missing: $status $report"

    printf '%s\n' "ln -sfn $sandbox/contain/outside/thing sneaky" > .pp/tasks/make.bash
    printf '%s\n' 'sneaky' > .pp/tasks/make.outputs
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 1 && $report == *'"containment":"failed"'* ]] ||
        fail "escape created during run not caught: $status $report"
    rm sneaky
    status=0; summary=$(pp task make) || status=$?
    [[ $status == 1 && $summary == *'[containment failed]'* ]] ||
        fail "containment failure not in summary: $summary"
)
printf 'ok - project task output containment\n'

# Execution metadata: schema/project/dirty/started_at/duration, with Git
# state captured before run artifacts are created.
mkdir -p "$sandbox/meta/.pp/tasks"
(
    cd "$sandbox/meta"
    printf '%s\n' 'true' > .pp/tasks/noop.bash
    report=$(pp task --json noop)
    [[ $report == *'"schema":1'* && $report == *'"project":"'* &&
       $report == *'"revision":null,"dirty":null'* &&
       $report == *'"started_at":"'*'Z","duration_ms":'[0-9]* ]] ||
        fail "non-git execution metadata wrong: $report"
    git init -q
    git config user.email test@example.invalid
    git config user.name Test
    git add .pp
    git commit -qm init
    report=$(pp task --json noop)
    [[ $report == *'"dirty":false'* ]] ||
        fail "clean repo reported dirty (artifacts captured?): $report"
    printf 'change\n' > dirty.txt
    report=$(pp task --json noop)
    [[ $report == *'"dirty":true'* ]] || fail "dirty repo not reported: $report"
)
printf 'ok - project task execution metadata\n'

# Output snapshots: change states, hash cap, type omission, unavailable hash.
mkdir -p "$sandbox/snap/.pp/tasks"
(
    cd "$sandbox/snap"
    printf '%s\n' 'printf "new\n" > created.txt' > .pp/tasks/make.bash
    printf '%s\n' 'created.txt' 'absent.txt' > .pp/tasks/make.outputs
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 1 && $report == *'"change":"created","basis":"sha256"'* &&
       $report == *'"change":"missing","basis":"none"'* &&
       $report == *'"hash_status_before":"missing","hash_status_after":"hashed"'* ]] ||
        fail "created/missing snapshot wrong: $report"

    printf '%s\n' 'true' > .pp/tasks/make.bash
    printf '%s\n' 'created.txt' > .pp/tasks/make.outputs
    report=$(pp task --json make)
    [[ $report == *'"change":"unchanged","basis":"sha256"'* ]] ||
        fail "unchanged snapshot wrong: $report"
    printf '%s\n' 'printf "changed\n" > created.txt' > .pp/tasks/make.bash
    report=$(pp task --json make)
    [[ $report == *'"change":"modified","basis":"sha256"'* ]] ||
        fail "modified snapshot wrong: $report"
    printf '%s\n' 'rm created.txt' > .pp/tasks/make.bash
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 1 && $report == *'"change":"removed"'* ]] ||
        fail "removed snapshot wrong: $report"

    mkdir outdir
    printf '%s\n' 'true' > .pp/tasks/make.bash
    printf '%s\n' 'outdir' > .pp/tasks/make.outputs
    report=$(pp task --json make)
    [[ $report == *'"type_after":"directory","size_before":null,"size_after":null'* &&
       $report == *'"hash_status_after":"omitted_type"'* &&
       $report == *'"basis":"metadata"'* ]] ||
        fail "directory snapshot wrong: $report"

    truncate -s 17M big.bin
    printf '%s\n' 'big.bin' > .pp/tasks/make.outputs
    report=$(pp task --json make)
    [[ $report == *'"hash_status_after":"omitted_size"'* &&
       $report == *'"sha256_after":null'* && $report == *'"basis":"metadata"'* ]] ||
        fail "oversized snapshot wrong: $report"

    mkfifo pipe
    printf '%s\n' 'pipe' > .pp/tasks/make.outputs
    report=$(pp task --json make)
    [[ $report == *'"type_after":"other"'* &&
       $report == *'"hash_status_after":"omitted_type"'* ]] ||
        fail "fifo snapshot wrong: $report"

    printf 'same\n' > kept.txt
    printf '%s\n' 'kept.txt' > .pp/tasks/make.outputs
    printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$sandbox/stub-bin/sha256sum"
    chmod +x "$sandbox/stub-bin/sha256sum"
    report=$(PATH="$sandbox/stub-bin:$PATH" pp task --json make)
    rm "$sandbox/stub-bin/sha256sum"
    [[ $report == *'"change":"indeterminate"'* &&
       $report == *'"hash_status_before":"unavailable","hash_status_after":"unavailable"'* ]] ||
        fail "unavailable-hash snapshot wrong: $report"
)
printf 'ok - project task output snapshots\n'

# Three-axis receipt: execution / verification / observation, with check
# absent vs skipped distinguished.
mkdir -p "$sandbox/axes/.pp/tasks"
(
    cd "$sandbox/axes"
    printf '%s\n' 'printf "x\n" > out.txt' > .pp/tasks/make.bash
    printf '%s\n' 'out.txt' > .pp/tasks/make.outputs
    report=$(pp task --json make)
    [[ $report == *'"execution":{"task_exit_code":0,"duration_ms":'* &&
       $report == *'"verification":{"check_status":"absent","check_exit_code":null,"outputs_status":"passed","containment_status":"passed"}'* &&
       $report == *'"observation":{"outputs":[{"path":"out.txt"'* ]] ||
        fail "absent-check axes wrong: $report"

    printf '%s\n' 'true' > .pp/tasks/make.check.bash
    report=$(pp task --json make)
    [[ $report == *'"check_status":"passed","check_exit_code":0'* ]] ||
        fail "passed-check axis wrong: $report"

    printf '%s\n' 'exit 5' > .pp/tasks/make.bash
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 5 && $report == *'"check_status":"skipped","check_exit_code":null'* ]] ||
        fail "skipped-check axis wrong: $status $report"

    printf '%s\n' 'true' > .pp/tasks/make.bash
    printf '%s\n' 'exit 7' > .pp/tasks/make.check.bash
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 7 && $report == *'"check_status":"failed","check_exit_code":7'* ]] ||
        fail "failed-check axis wrong: $status $report"

    rm .pp/tasks/make.outputs .pp/tasks/make.check.bash
    report=$(pp task --json make)
    [[ $report == *'"outputs_status":"none","containment_status":"none"'* &&
       $report == *'"observation":{"outputs":[]}'* ]] ||
        fail "no-output axes wrong: $report"
)
printf 'ok - project task three-axis receipt\n'

# Human presentation: duration, change markers, skipped verification.
mkdir -p "$sandbox/present/.pp/tasks"
(
    cd "$sandbox/present"
    printf '%s\n' 'printf "x\n" > out.txt' > .pp/tasks/make.bash
    printf '%s\n' 'out.txt' > .pp/tasks/make.outputs
    summary=$(pp task make)
    [[ $summary == *'make exited 0 in '* &&
       $summary == *'passed  out.txt  [created]'* ]] ||
        fail "presentation summary wrong: $summary"
    printf '%s\n' 'true' > .pp/tasks/make.check.bash
    printf '%s\n' 'exit 2' > .pp/tasks/make.bash
    status=0; summary=$(pp task make) || status=$?
    [[ $status == 2 && $summary == *'Verification script skipped'* ]] ||
        fail "skipped verification not presented: $summary"
    help=$(pp task --help)
    [[ $help == *'not sandboxing'* ]] || fail 'help omits containment limits'
)
printf 'ok - project task receipt presentation\n'

# C.1 regressions: symlinked output snapshot measures the resolved target.
mkdir -p "$sandbox/c1/.pp/tasks"
(
    cd "$sandbox/c1"
    truncate -s 17M big.bin
    ln -s big.bin link.bin
    printf '%s\n' 'true' > .pp/tasks/noop.bash
    printf '%s\n' 'link.bin' > .pp/tasks/noop.outputs
    report=$(pp task --json noop)
    [[ $report == *'"size_after":17825792'* &&
       $report == *'"hash_status_after":"omitted_size"'* &&
       $report == *'"sha256_after":null'* ]] ||
        fail "symlinked oversized output bypassed hashing cap: $report"
)
printf 'ok - C.1 symlinked output snapshot\n'

# C.1: unknown size (stat failure) must prevent hashing.
(
    cd "$sandbox/c1"
    printf 'data\n' > small.txt
    printf '%s\n' 'small.txt' > .pp/tasks/noop.outputs
    printf '%s\n' '#!/usr/bin/env bash' 'exit 1' > "$sandbox/stub-bin/stat"
    chmod +x "$sandbox/stub-bin/stat"
    report=$(PATH="$sandbox/stub-bin:$PATH" pp task --json noop)
    rm "$sandbox/stub-bin/stat"
    [[ $report == *'"size_after":null'* &&
       $report == *'"hash_status_after":"unavailable"'* &&
       $report == *'"sha256_after":null'* ]] ||
        fail "stat failure still hashed without known size: $report"
)
printf 'ok - C.1 unknown size prevents hashing\n'

# C.1: backslash in a filename must not break hashing.
# (Backslash is a path separator on Windows; such a filename cannot exist.)
if [[ $OSTYPE == msys* || $OSTYPE == cygwin* ]]; then
    printf 'ok - C.1 backslash filename hashing skipped (Windows path separator)\n'
else
(
    cd "$sandbox/c1"
    printf 'data\n' > 'back\slash.txt'
    printf '%s\n' 'back\slash.txt' > .pp/tasks/noop.outputs
    report=$(pp task --json noop)
    [[ $report == *'"hash_status_after":"hashed"'* &&
       $report == *'"change":"unchanged","basis":"sha256"'* ]] ||
        fail "backslash filename not hashed: $report"
)
printf 'ok - C.1 backslash filename hashing\n'
fi

# C.1: declared verification must not silently disappear during the run.
mkdir -p "$sandbox/c1check/.pp/tasks"
(
    cd "$sandbox/c1check"
    printf '%s\n' 'rm .pp/tasks/make.check.bash' > .pp/tasks/make.bash
    printf '%s\n' 'true' > .pp/tasks/make.check.bash
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 1 && $report == *'"check_status":"unavailable"'* &&
       $report == *'"check_exit_code":null'* ]] ||
        fail "deleted check script silently passed: $status $report"

    printf '%s\n' 'rm .pp/tasks/make.check.bash; ln -s no-such-file .pp/tasks/make.check.bash' \
        > .pp/tasks/make.bash
    printf '%s\n' 'true' > .pp/tasks/make.check.bash
    status=0; summary=$(pp task make 2>&1) || status=$?
    [[ $status == 1 && $summary == *'Verification script unavailable'* ]] ||
        fail "invalidated check script silently passed: $status $summary"
)
printf 'ok - C.1 check script disappearance\n'

# C.1 audit: a task rewriting its own check script must not pass either.
(
    cd "$sandbox/c1check"
    printf '%s\n' 'printf "true\n" > .pp/tasks/make.check.bash' > .pp/tasks/make.bash
    printf '%s\n' 'false' > .pp/tasks/make.check.bash
    status=0; report=$(pp task --json make) || status=$?
    [[ $status == 1 && $report == *'"check_status":"unavailable"'* ]] ||
        fail "rewritten check script silently passed: $status $report"
)
printf 'ok - C.1 check script rewrite\n'

# Explicit list/run grammar and list/run task-name conflicts.
mkdir -p "$sandbox/grammar/.pp/tasks"
(
    cd "$sandbox/grammar"
    printf '%s\n' '# desc: Build it' 'printf "built:%s\n" "$1"' > .pp/tasks/build.bash
    printf '%s\n' 'printf "task-list:%s\n" "$1"' > .pp/tasks/list.bash
    printf '%s\n' 'printf "task-run:%s\n" "$1"' > .pp/tasks/run.bash
    listing=$(pp task list)
    [[ $listing == *'build'*'Build it'* ]] || fail "pp task list failed: $listing"
    report=$(pp task list --json)
    [[ $report == *'"name":"build"'* ]] || fail "pp task list --json failed: $report"
    out=$(pp task run --json --oneshot bash -c 'echo oneshot-ok')
    [[ $out == *'"task":"oneshot"'* && $out == *'"exit_code":0'* && $out != *oneshot-ok* ]] ||
        fail "pp task --oneshot failed: $out"
    out=$(pp task run --stream build hello)
    [[ $out == *'built:hello'* ]] || fail "pp task run failed: $out"
    report=$(pp task run --json build hello)
    [[ $report == *'"task":"build"'*'"exit_code":0'* ]] ||
        fail "pp task run --json failed: $report"
    out=$(pp task run --stream list x)
    [[ $out == *'task-list:x'* ]] || fail "task named list not runnable: $out"
    out=$(pp task run --stream run y)
    [[ $out == *'task-run:y'* ]] || fail "task named run not runnable: $out"
    out=$(pp task --stream -- list z)
    [[ $out == *'task-list:z'* ]] || fail "pp task -- list failed: $out"
    out=$(pp task --stream build concise)
    [[ $out == *'built:concise'* ]] || fail 'concise form broke'
    status=0; message=$(pp task run 2>&1) || status=$?
    [[ $status == 2 && $message == *'pp task run build'* ]] ||
        fail "bare pp task run not a usage error: $status $message"
    status=0; message=$(pp task list build 2>&1) || status=$?
    [[ $status == 2 && $message == *'pp task run build'* ]] ||
        fail "pp task list NAME not a usage error: $status $message"
)
printf 'ok - explicit pp task list/run grammar\n'

# Help and errors carry exact executable examples.
(
    cd "$sandbox/grammar"
    help=$(pp task --help)
    [[ $help == *'pp task list --json'* && $help == *'pp task run --json build'* &&
       $help == *'pp task run list'* ]] || fail "help lacks exact examples: $help"
    status=0; message=$(pp task run nope 2>&1) || status=$?
    [[ $status == 1 && $message == *'available:'*'build'* &&
       $message == *'pp task run NAME'* ]] ||
        fail "unknown-task error lacks guidance: $message"
)
printf 'ok - pp task help and error examples\n'

# pp add INDEX NAME is shorthand for pp add -i INDEX -N NAME.
(
    cd "$sandbox/current"
    asd > /dev/null
    notes_index=
    for i in "${!_asd_paths[@]}"; do
        if [[ ${_asd_paths[i]} == "$sandbox/current/notes.txt" ]]; then notes_index=$i; fi
    done
    [[ -n $notes_index ]] || fail 'notes.txt not in asd listing'
    pp add "$notes_index" shorthand-doc
    pp ls > "$view"
    grep -Fq 'shorthand-doc' "$view" || fail 'pp add INDEX NAME did not bookmark'
    grep -Fq 'notes.txt' "$view" ||
        fail 'pp add INDEX NAME bookmarked the wrong path'
    pp add "$notes_index" -N shorthand-named
    pp ls > "$view"
    grep -Fq 'shorthand-named' "$view" ||
        fail 'pp add INDEX -N NAME did not bookmark'
    status=0; message=$(pp add 99 nope 2>&1) || status=$?
    [[ $status == 1 && $message == *'index is unavailable'* ]] ||
        fail "pp add with unavailable index not an error: $message"
    mkdir -p 2
    pp add 2 literal-two
    pp ls > "$view"
    grep -Fq 'literal-two' "$view" && grep -Fq 'current/2' "$view" ||
        fail 'literal numeric path lost to index shorthand'
)
printf 'ok - pp add INDEX NAME shorthand\n'
