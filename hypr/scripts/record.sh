#!/usr/bin/env bash
# Record the screen with gpu-screen-recorder.
#
#   record.sh screen   the screen in use
#   record.sh area     an area: drag a box, or click a window (Esc cancels)
#   record.sh stop     stop and copy the video
#   record.sh discard  stop and throw it away; the clipboard stays as it is
#   record.sh status   the red dot for waybar, which is told to ask again every second
#
# The finished video is copied as a file: paste it where you want to keep it.
# The original waits in /tmp/recordings, which is in memory: it is gone after a restart,
# and recordings older than a day are removed when a new one starts.
set -euo pipefail

run="${XDG_RUNTIME_DIR:-/tmp}/screen-record"
mkdir -p "$run"
pid="$(\cat "$run/pid" 2>/dev/null || true)"
recording() { [[ -n "$pid" && "$(\cat "/proc/$pid/comm" 2>/dev/null)" == gpu-screen-reco* ]]; }
bar() { pkill -RTMIN+8 -x waybar || true; }
say() { notify-send -a "Screen recorder" "$@" || true; }

case "${1:-}" in
  status)
    recording || { echo; exit; }
    printf '{"text": "● %(%M:%S)T", "tooltip": "Recording. Click to stop."}\n' \
      "$(($(date +%s) - $(stat -c %Y "$run/pid")))"
    exit ;;
  stop | discard | screen | area) ;;
  *) sed -n '2,/^set/s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac

if recording; then
  [[ "$1" != discard ]] || touch "$run/discard"
  kill -INT "$pid" # finishes the file
  exit
fi
if [[ "$1" == stop || "$1" == discard ]]; then
  rm -f "$run/pid" # left by a crash; the Print key looks at it
  exit
fi

exec 9>"$run/lock"
flock -n 9 || exit 0 # an area is being selected

if [[ "$1" == area ]]; then
  # Visible windows, for a single click.
  shown="$(hyprctl monitors -j | jq -c '[.[] | .activeWorkspace.id, .specialWorkspace.id]')"
  area="$(hyprctl clients -j | jq -r --argjson shown "$shown" \
    '.[] | select(.mapped and (.hidden | not) and (.workspace.id | IN($shown[])))
      | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' |
    slurp -f '%wx%h+%x+%y' 9>&-)" || exit 0
  source=(-w region -region "$area")
  sleep 0.2 # the selection box must be gone
else
  source=(-w "$(hyprctl monitors -j | jq -r '.[] | select(.focused).name')")
fi

folder=/tmp/recordings
mkdir -p -m 700 "$folder"
find "$folder" -maxdepth 1 -name '*.mp4' -mmin +1440 -delete
file="$folder/$(date +%Y-%m-%d_%H-%M-%S).mp4"

# H.264 and AAC play on phones and Macs too. The sound is what the computer plays, not the microphone.
gpu-screen-recorder "${source[@]}" -f 60 -k h264 -ac aac -a default_output -o "$file" >"$run/log" 2>&1 9>&- &
pid=$!
rm -f "$run/discard"
echo "$pid" >"$run/pid"
(while kill -0 "$pid" 2>/dev/null; do bar; sleep 1; done) 9>&- &
result=0
wait "$pid" || result=$?
rm -f "$run/pid"
bar

if [[ -e "$run/discard" ]]; then
  rm -f "$run/discard" "$file"
  say "Recording thrown away"
elif [[ -s "$file" ]]; then
  printf 'file://%s\r\n' "$file" | wl-copy --type text/uri-list 9>&-
  say "Recording copied" "Paste it where you want to keep it."
else
  say -u critical "Recording failed" "$(tail -2 "$run/log") (code $result)"
  exit 1
fi
