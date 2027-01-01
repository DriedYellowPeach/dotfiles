#!/usr/bin/env bash
# Show a page in terminal-browser, in a tmux pane on the right.
#
#   browser-pane.sh [file|url]      from a shell, nvim or Claude; the start page if empty
#   browser-pane.sh --toggle PANE   tmux binding: open, hide or show the panel
#
# Hiding zooms the pane beside it, so the browser keeps running.
# See docs/terminal-browser.html.
set -euo pipefail

# 3D scenes and a search box. Made by build-web.sh in the same project.
start="$HOME/source/ascii-dashboard/web/index.html"
toggle=""
pane=""
if [[ "${1:-}" == --toggle ]]; then
  toggle=1
  pane="$2"
  page="$start"
else
  page="${1:-$start}"
fi
[[ -e "$page" ]] && page="$(realpath "$page")"

need_start_page() {
  [[ "$page" == "$start" && ! -e "${start%/*}/dist/bevy-wasm.js" ]] || return 0
  message="No start page yet: run ~/source/ascii-dashboard/build-web.sh"
  [[ -z "$toggle" ]] || { tmux display-message -t "$pane" "$message"; exit 0; }
  echo "browser-pane: $message" >&2
  exit 1
}

# No browser on this machine, as in a container reached over SSH: use the one at
# the other end of the tunnel. See browser-remote.py.
if [[ ! -x "$HOME/.local/bin/terminal-browser" ]]; then
  need_start_page
  [[ -z "$toggle" ]] || exec >/dev/null
  exec python3 "$(dirname "$(realpath "$0")")/browser-remote.py" open "$page"
fi

# $TMUX is stripped from Claude (see nvim float_term.lua), so find the pane we
# descend from by process id.
panes="$(tmux list-panes -a -F '#{pane_pid} #{pane_id}' 2>/dev/null || true)"
pid=$$
while [[ "$pid" -gt 1 && -z "$pane" ]]; do
  pane="$(awk -v p="$pid" '$1 == p { print $2; exit }' <<<"$panes")"
  pid="$(ps -o ppid= -p "$pid" | tr -d ' ')"
done
[[ -n "$pane" ]] || { echo "browser-pane: not inside tmux" >&2; exit 1; }

panel="$(tmux list-panes -t "$pane" -F '#{@browser_panel} #{pane_id}' | awk '$1 == 1 { print $2; exit }')"
zoomed="$(tmux display -p -t "$pane" '#{window_zoomed_flag}')"

if [[ -n "$panel" && -n "$toggle" ]]; then
  if [[ "$zoomed" == 1 ]]; then
    tmux resize-pane -Z -t "$pane"
  else
    [[ "$pane" != "$panel" ]] || pane="$(tmux list-panes -t "$pane" -F '#{pane_id}' | grep -vxF "$panel" | head -1)"
    [[ -z "$pane" ]] || tmux resize-pane -Z -t "$pane"
  fi
  exit 0
fi

need_start_page
if [[ -z "$panel" ]]; then
  # The graphics check fails inside tmux although graphics work (terminal-browser #490).
  # FRAMES=shared: the browser asks kitty whether it takes frames through shared
  # memory, but tmux sends the answer to the focused pane, which is not this one.
  # Unanswered, it pushes raw pixels through tmux (MB/s), which flickers.
  panel="$(tmux split-window -h -d -P -F '#{pane_id}' -t "$pane" \
    -e PIXEL_SKIP_GRAPHICS_CHECK=1 -e TERMINAL_BROWSER_FRAMES=shared -e DO_NOT_TRACK=1 \
    "$HOME/.local/bin/terminal-browser" open "$page")"
  tmux set-option -p -t "$panel" @browser_panel 1
else
  [[ "$zoomed" == 0 ]] || tmux resize-pane -Z -t "$pane"
  browser() {
    TMUX="$(tmux display -p -t "$pane" '#{socket_path},#{pid},0')" TMUX_PANE="$pane" \
      DO_NOT_TRACK=1 "$HOME/.local/bin/terminal-browser" "$@" </dev/null
  }
  # Reload a local page that is already showing; otherwise add a tab.
  if [[ -e "$page" ]] && browser ls 2>/dev/null | grep -A1 '^  \* ' | grep -qxF "      file://$page"; then
    browser action -- reload >/dev/null
    browser action done >/dev/null
  else
    browser new-tab "$page" >/dev/null
  fi
fi
# tmux shows what a key binding prints as a full page over the current pane.
[[ -n "$toggle" ]] || echo "opened $page"
