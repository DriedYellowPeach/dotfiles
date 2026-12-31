#!/usr/bin/env bash
# Show a page in terminal-browser, in a kitty split on the right.
#
#   browser-split.sh [file|url]               from a shell, tmux, nvim or Claude
#   browser-split.sh --window ID [file|url]   from a kitty shortcut
#
# A browser already open in the same kitty tab gets a new tab instead of a new
# split. The browser must run outside tmux: through tmux it redraws the whole
# picture on every change, which flickers. See docs/terminal-browser.html.
set -euo pipefail

window=""
if [[ "${1:-}" == --window ]]; then
  window="$2"
  shift 2
fi
page="${1:-$HOME/.config/docs/index.html}"
[[ -e "$page" ]] && page="$(realpath "$page")"

listen="${KITTY_LISTEN_ON:-}"
refocus=""

if [[ -n "$window" ]]; then
  # kitty does not pass KITTY_LISTEN_ON to background launches, but the socket
  # (listen_on in kitty.conf) is named after the kitty process that started us.
  pid=$$
  while [[ "$pid" -gt 1 && -z "$listen" ]]; do
    [[ -S "$XDG_RUNTIME_DIR/kitty-$pid" ]] && listen="unix:$XDG_RUNTIME_DIR/kitty-$pid"
    pid="$(ps -o ppid= -p "$pid" | tr -d ' ')"
  done
else
  window="${KITTY_WINDOW_ID:-}"

  # Inside tmux, KITTY_* describe whichever kitty started the tmux server. Find
  # the pane we descend from, then ask the client attached to it. This walks
  # process ids since $TMUX is stripped from Claude (see nvim float_term.lua).
  panes="$(tmux list-panes -a -F '#{pane_pid} #{session_name}' 2>/dev/null || true)"
  pid=$$
  session=""
  while [[ "$pid" -gt 1 && -z "$session" ]]; do
    session="$(awk -v p="$pid" '$1 == p { sub(/^[0-9]+ /, ""); print; exit }' <<<"$panes")"
    pid="$(ps -o ppid= -p "$pid" | tr -d ' ')"
  done
  if [[ -n "$session" ]]; then
    client="$(tmux list-clients -t "=$session" -F '#{client_activity} #{client_pid}' | sort -rn | awk 'NR == 1 { print $2 }')"
    [[ -n "$client" ]] || { echo "browser-split: tmux session '$session' is not attached" >&2; exit 1; }
    client_env() { tr '\0' '\n' <"/proc/$client/environ" | sed -n "s/^$1=//p"; }
    listen="$(client_env KITTY_LISTEN_ON)"
    window="$(client_env KITTY_WINDOW_ID)"
  fi
  refocus="$window"
fi

if [[ -z "$listen" || -z "$window" ]]; then
  echo "browser-split: no kitty remote control here; fully quit and reopen kitty" >&2
  exit 1
fi

browser() {
  env -u TMUX -u TMUX_PANE -u NVIM TERM=xterm-kitty DO_NOT_TRACK=1 \
    KITTY_LISTEN_ON="$listen" KITTY_WINDOW_ID="$window" \
    "$HOME/.local/bin/terminal-browser" "$@" </dev/null
}

# Reload a local page that is already showing. Otherwise add a tab; with no tty
# on stdin, new-tab opens a split on the right if there is no browser yet.
if [[ -e "$page" ]] && browser ls 2>/dev/null | grep -A1 '^  \* ' | grep -qxF "      file://$page"; then
  browser action -- reload >/dev/null
  browser action done >/dev/null
else
  browser new-tab "$page" >/dev/null
fi

# Go back to the caller, so an element picked in the page lands in its prompt.
if [[ -n "$refocus" ]]; then
  kitten @ --to "$listen" focus-window --match "id:$refocus"
fi
echo "opened $page"
