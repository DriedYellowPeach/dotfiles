#!/usr/bin/env bash
# Copy a picture of the screen. Esc cancels and leaves the clipboard alone.
#
#   screenshot.sh screen   click the screen you want
#   screenshot.sh area     drag a box
#
# Used instead of hyprshot, which clears the clipboard and says "copied" on Esc.
set -euo pipefail

case "${1:-}" in
  screen) select=(slurp -or) ;;
  area) select=(slurp -d) ;;
  *) sed -n '2,/^set/s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
! pgrep -x slurp >/dev/null || exit 0 # already selecting

place="$("${select[@]}" 2>/dev/null)" || exit 0
sleep 0.1 # the selection must be gone
picture="$(mktemp --suffix=.png)"
trap 'rm -f "$picture"' EXIT
if grim -g "$place" "$picture"; then
  wl-copy --type image/png <"$picture"
  notify-send -a Screenshot "Screenshot copied" || true
else
  notify-send -a Screenshot -u critical "Screenshot failed" || true
  exit 1
fi
