#!/bin/bash
# The one lock for full Mac test runs, shared by CI and the agents: mac-build-lock.sh <command> [args...]
# The lock is a directory made with mkdir, its file `pid` naming the holder. A live holder is waited for, a dead one
# (or a lock without a valid PID over 60 s old) is taken over, and a holder's descendant runs without taking it.
# The file `boot` names the start of the computer the lock was made in: after a restart another process can have the
# holder's PID, so a lock from an earlier start is taken over whatever its PID.
# In GitHub Actions the wait ends when the step that started this script is gone (a cancelled job).
#   MAC_BUILD_LOCK_DIR   default ~/agent-work/.mac-build.lock, or ~/.mac-build.lock without ~/agent-work
#   MAC_BUILD_LOCK_WAIT  whole seconds to wait at most (1800)
#   MAC_BUILD_LOCK_POLL  seconds between tries, decimals allowed (5)
# Exits with the command's code; 2 usage or a bad value; 73 the lock can't be made; 75 the wait ran out or ended;
# 129, 130, 143 after HUP, INT, TERM, with the command's process group stopped first.

[ $# -gt 0 ] || { echo "usage: mac-build-lock.sh <command> [args...]" >&2; exit 2; }

fail() {  # CODE MESSAGE
  local prefix=
  [ "${GITHUB_ACTIONS:-}" != true ] || prefix=::error::
  echo "${prefix}mac-build-lock: $2" >&2
  exit "$1"
}

wait_limit=${MAC_BUILD_LOCK_WAIT:-1800}
poll=${MAC_BUILD_LOCK_POLL:-5}
whole='^[0-9]+$'
decimal='^[0-9]+(\.[0-9]+)?$'
[[ $wait_limit =~ $whole ]] || fail 2 "MAC_BUILD_LOCK_WAIT must be whole seconds, not '$wait_limit'"
[[ $poll =~ $decimal && $poll =~ [1-9] ]] || fail 2 "MAC_BUILD_LOCK_POLL must be seconds above 0, not '$poll'"
wait_limit=$((10#$wait_limit))

lock=${MAC_BUILD_LOCK_DIR:-}
if [ -z "$lock" ]; then
  if [ -d "$HOME/agent-work" ]; then lock=$HOME/agent-work/.mac-build.lock; else lock=$HOME/.mac-build.lock; fi
fi
while [ "$lock" != / ] && [ "${lock%/}" != "$lock" ]; do lock=${lock%/}; done

# Every change of the lock directory happens here, under an flock the kernel frees if the process dies. The guard file
# is never deleted: a new file of the same name would be a second, independent lock.
guard_program='
import fcntl, os, re, shutil, signal, stat, subprocess, sys, time

action, lock, me = sys.argv[1:]
HELD = 10


def read_pid():
    try:
        with open(os.path.join(lock, "pid"), "rb") as file:
            found = re.fullmatch(rb"\s*([0-9]{1,18})\s*", file.read(64))
    except FileNotFoundError:
        return None
    return int(found.group(1)) or None if found else None


def this_boot():
    try:
        with open("/proc/sys/kernel/random/boot_id") as file:
            return file.read().strip()
    except OSError:
        pass
    try:
        return subprocess.run(["/usr/sbin/sysctl", "-n", "kern.bootsessionuuid"], stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=10).stdout.decode().strip()
    except (OSError, ValueError, subprocess.SubprocessError):
        return ""


def from_an_earlier_boot():
    try:
        with open(os.path.join(lock, "boot")) as file:
            made_in = file.read(200).strip()
    except (OSError, ValueError):
        return False
    now = this_boot() if made_in else ""
    return bool(now) and made_in != now


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def remove():
    aside = "%s.old.%d.%d" % (lock, os.getpid(), time.time_ns())
    try:
        os.rename(lock, aside)
    except FileNotFoundError:
        return
    shutil.rmtree(aside, ignore_errors=True)


def make():
    os.mkdir(lock)
    try:
        with open(os.path.join(lock, "pid"), "w") as file:
            file.write(me + "\n")
        with open(os.path.join(lock, "boot"), "w") as file:
            file.write(this_boot() + "\n")
    except BaseException:
        remove()
        raise


def take():
    for _ in range(3):
        try:
            return make()
        except FileExistsError:
            pass
        try:
            holder = read_pid()
            found = os.lstat(lock)
            break
        except FileNotFoundError:
            pass
    else:
        print("")
        sys.exit(HELD)
    if not stat.S_ISDIR(found.st_mode):
        sys.exit("mac-build-lock: %s is not a directory" % lock)
    try:
        running = None if holder is None else alive(holder)
    except OverflowError:
        holder, running = None, None
    if from_an_earlier_boot():
        running = False
    if running or (running is None and time.time() - found.st_mtime <= 60):
        print(holder or "")
        sys.exit(HELD)
    remove()
    try:
        make()
    except FileExistsError:
        print("")
        sys.exit(HELD)


signal.signal(signal.SIGINT, signal.SIG_DFL)
try:
    guard = os.open(lock + ".guard", os.O_RDWR | os.O_CREAT, 0o666)
    fcntl.flock(guard, fcntl.LOCK_EX)
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, signal.SIG_IGN)
    if action == "take":
        take()
    elif read_pid() == int(me):
        remove()
except OSError as error:
    sys.exit("mac-build-lock: %s: %s" % (lock, error))
'

guarded() {  # take|release
  /usr/bin/env python3 -I -B -c "$guard_program" "$1" "$lock" $$ </dev/null
}

release() {
  trap '' INT TERM HUP
  [ ! -d "$lock" ] || guarded release
}

child=

group_gone() {  # PGID
  local tries=0
  while kill -0 -- "-$1" 2>/dev/null; do
    [ $tries -lt 50 ] || return 1
    tries=$((tries + 1))
    sleep 0.1
  done
}

stop() {  # CODE
  trap '' INT TERM HUP
  local group=${child:-$!}
  if [ -n "$group" ]; then
    {
      kill -TERM -- "-$group"
      kill -CONT -- "-$group"
      group_gone "$group" || { kill -KILL -- "-$group"; group_gone "$group"; }
      wait "$group"
    } 2>/dev/null
  fi
  exit "$1"
}

trap release EXIT
trap 'stop 130' INT
trap 'stop 143' TERM
trap 'stop 129' HUP

ancestor() {  # PID
  local pid=$$
  while [[ $pid =~ $whole ]] && [ "$pid" -gt 1 ]; do
    [ "$pid" != "$1" ] || return 0
    pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
  done
  return 1
}

orphaned() {
  local parent
  [ "${GITHUB_ACTIONS:-}" = true ] || return 1
  parent=$(ps -o ppid= -p $$ | tr -d ' ')
  [ -n "$parent" ] && [ "$parent" != "$PPID" ]
}

started=$SECONDS
last=none
said=0
while :; do
  ! orphaned || fail 75 "stopped waiting for $lock: its CI step is gone"
  holder=$(guarded take)
  status=$?
  [ $status -ne 0 ] || break
  [ $status -eq 10 ] || fail 73 "the lock $lock can't be taken"
  if [ -n "$holder" ] && ancestor "$holder"; then
    trap - EXIT INT TERM HUP
    exec "$@"
  fi
  who=${holder:+PID $holder}
  who=${who:-a holder that has written no PID yet}
  left=$((wait_limit - (SECONDS - started)))
  [ $left -gt 0 ] || fail 75 "gave up after $wait_limit s: $lock is held by $who"
  if [ "$who" != "$last" ] || [ $((SECONDS - said)) -ge 60 ]; then
    echo "mac-build-lock: waiting for $lock, held by $who" >&2
    last=$who
    said=$SECONDS
  fi
  nap=$poll
  [ $((10#${poll%%.*})) -lt $left ] || nap=$left
  sleep "$nap"
done

set -m
exec "$@" <&0 &
child=$!
set +m
wait "$child" 2>/dev/null
exit $?
