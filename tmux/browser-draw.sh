#!/usr/bin/env bash
# Draw on the page in the browser panel, or read what the user drew (they use Ctrl+D).
#
#   browser-draw.sh list                the marks on the page, and what is under them
#   browser-draw.sh add '[MARK, ...]'   draw; then take a screenshot to check the places
#   browser-draw.sh remove ID
#   browser-draw.sh clear
#
# MARK: {"type": "circle|box", "x": .1, "y": .2, "w": .3, "h": .1}
#       {"type": "arrow", "x": .1, "y": .1, "x2": .4, "y2": .5}   points at x2, y2
#       {"type": "text", "x": .1, "y": .1, "label": "hello"}
# Places are parts of the window, 0 to 1, as in a screenshot of it. With
# "on": "CSS selector" they are parts of that element, such as "img". Optional for
# all: "label", "color", and "id" for later. Needs the extension in browser-annotate/.
set -euo pipefail

case "${1:-}:$#" in
  list:1) request='{}' ;;
  add:2) request="{\"add\": $2}" ;;
  remove:2) request="$(python3 -c 'import json, sys; print(json.dumps({"remove": sys.argv[1]}))' "$2")" ;;
  clear:1) request='{"clear": true}' ;;
  *) sed -n '2,/^set/s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
code="$(python3 -c '
import json, sys
request = json.dumps(json.loads(sys.argv[1]))
print("""(() => { const page = document.documentElement; page.removeAttribute("data-annotate");
document.dispatchEvent(new CustomEvent("annotate", { detail: %s }));
return page.getAttribute("data-annotate") || "the annotate extension is not on this page; reload it" })()""" % json.dumps(request))
' "$request")"

if [[ ! -x "$HOME/.local/bin/terminal-browser" ]]; then
  answer="$(python3 "$(dirname "$(realpath "$0")")/browser-remote.py" eval "$code")"
else
  # As in browser-pane.sh: find our tmux pane by process id.
  panes="$(tmux list-panes -a -F '#{pane_pid} #{pane_id}')"
  pane="" pid=$$
  while [[ "$pid" -gt 1 && -z "$pane" ]]; do
    pane="$(awk -v p="$pid" '$1 == p { print $2; exit }' <<<"$panes")"
    pid="$(ps -o ppid= -p "$pid" | tr -d ' ')"
  done
  [[ -n "$pane" ]] || { echo "browser-draw: not inside tmux" >&2; exit 1; }
  answer="$(TMUX="$(tmux display -p -t "$pane" '#{socket_path},#{pid},0')" TMUX_PANE="$pane" \
    DO_NOT_TRACK=1 "$HOME/.local/bin/terminal-browser" action -- eval "$code" </dev/null | tail -1)"
fi
python3 -c 'import json, sys; print(json.loads(sys.argv[1]))' "$answer"
