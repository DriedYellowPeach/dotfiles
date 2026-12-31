#!/usr/bin/env bash
# Connect to a machine where Claude runs, and share this computer's
# terminal-browser with it. Run this on the computer with the screen, with the
# browser already open in another split:
#
#   browser-ssh.sh [ssh options] you@container [command]
#
# While connected, Claude there can control the browser, and new element
# screenshots and finished recordings are copied there, to the same path they
# have here, so the paths the browser gives you work on both sides.
# See docs/setup.html#remote. Works with the bash 3.2 that macOS ships.
set -u
control=${BROWSER_REMOTE_PORT:-9222}
files=${BROWSER_REMOTE_FILES:-8765}
captures=/tmp/terminal-browser-$(id -u)   # fixed by terminal-browser
export COPYFILE_DISABLE=1                 # no ._ files from macOS tar

if [[ $# -eq 0 ]]; then
  sed -n '2,/^set/s/^# \{0,1\}//p' "$0"
  exit 1
fi
browser=$HOME/.local/bin/terminal-browser
[[ -x $browser ]] || browser=$(command -v terminal-browser) || {
  echo "browser-ssh: terminal-browser is not installed here" >&2; exit 1; }

work=$(mktemp -d /tmp/browser-ssh.XXXXXX) || exit 1
port_job= copy_job=
cleanup() {
  [[ -n $copy_job ]] && kill "$copy_job" 2>/dev/null
  [[ -n $port_job ]] && kill "$port_job" 2>/dev/null
  wait 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 143' TERM

"$browser" cdp --port "$control" </dev/null >"$work/port.log" 2>&1 &
port_job=$!
for _ in $(seq 50); do
  grep -q '^http://' "$work/port.log" && break
  if ! kill -0 "$port_job" 2>/dev/null; then
    echo "browser-ssh: could not open the control port. Is the browser open?" >&2
    cat "$work/port.log" >&2
    exit 1
  fi
  sleep 0.1
done

# Runs a command over the connection below, never over a new one.
remote() { ssh -S "$work/ssh" -o ProxyCommand=false -o LogLevel=ERROR shared "$@"; }

# Unpack beside the target, then move files into place, recording.json last: when it
# says "ready", the files it lists must already be there.
receive="umask 077; d=$captures; mkdir -p \$d && [ -O \$d ] && t=\$(mktemp -d \$d/.new.XXXXXX) || exit 1
tar -xf - -C \$t && cd \$t && { find . -type f ! -name recording.json; find . -type f -name recording.json; } |
while IFS= read -r f; do mkdir -p \"\$d/\${f%/*}\"; mv -f \"\$f\" \"\$d/\$f\"; done; rm -rf \$t"

copy_new() {
  # recording.json is read first, so if it says "ready" the other files are complete.
  rm -rf "$work/out"; mkdir "$work/out"
  touch "$work/now"; sleep 0.05
  ( cd "$captures" 2>/dev/null || exit 0
    find recordings -type f -name recording.json -newer "$work/last" 2>/dev/null | while IFS= read -r f; do
      mkdir -p "$work/out/${f%/*}"; cp "$f" "$work/out/$f"
    done
    { find screenshots -type f -name '*.png' -newer "$work/last"
      # Only finished recordings have a recording.json. frames/ is raw working data.
      for m in recordings/*/recording.json; do
        [[ -f $m ]] && find "${m%/*}" -type f ! -path '*/frames/*' ! -name recording.json -newer "$work/last"
      done
    } 2>/dev/null | while IFS= read -r f; do
      mkdir -p "$work/out/${f%/*}"; cp "$f" "$work/out/$f" 2>/dev/null
    done )
  if [[ -n $(find "$work/out" -type f | head -1) ]]; then
    # On failure keep the old time stamp, so the files are tried again.
    (cd "$work/out" && tar -cf - *) | remote "sh -c '$receive'" || return
  fi
  mv -f "$work/now" "$work/last"
}

touch "$work/last"
( trap - EXIT
  until ssh -S "$work/ssh" -O check shared 2>/dev/null; do sleep 0.3; done
  while true; do copy_new; sleep 0.3; done
) </dev/null >/dev/null 2>&1 &
copy_job=$!

ssh -M -S "$work/ssh" -o ControlPersist=no -o ExitOnForwardFailure=yes \
  -R "$control:127.0.0.1:$control" -L "$files:127.0.0.1:$files" "$@"
