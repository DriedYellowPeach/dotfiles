#!/usr/bin/env bash
# Send files or the clipboard to a phone with LocalSend (package localsend-cli-bin).
#
#   send                     what was copied last: text, a picture or files
#   send FILE...             files or folders
#   send --to NAME [FILE...] to another device
#
# NAME is a nickname from ~/.config/send-devices, one "nickname = LocalSend name" per
# line; the first line is used without --to. Any other NAME is used as it is.
# LocalSend must be open on the other device.
set -euo pipefail

names="${XDG_CONFIG_HOME:-$HOME/.config}/send-devices"
say() {
  echo "$1"
  [[ ! -t 1 ]] || return 0
  # Started with a key: show it on the screen. Hyprland's own message needs no notification program.
  notify-send -a LocalSend "$1" "${2:-}" 2>/dev/null ||
    hyprctl notify -1 5000 0 "$1${2:+: $2}" >/dev/null 2>&1 || true
}

nick=""
case "${1:-}" in
  -h | --help) sed -n '2,/^set/s/^# \{0,1\}//p' "$0"; exit ;;
  --to) nick="${2:?send: --to needs a name}"; shift 2 ;;
esac
[[ -n "$nick" ]] || nick="$(awk -F ' *= *' '!/^ *(#|$)/ { print $1; exit }' "$names" 2>/dev/null || true)"
device="$(awk -F ' *= *' -v nick="$nick" '!/^ *#/ && $1 == nick { print $2; exit }' "$names" 2>/dev/null || true)"
device="${device:-$nick}"
[[ -n "$device" ]] || { say "No device to send to" "Add a line like: phone = Nice Orange to $names"; exit 1; }
command -v localsend-cli >/dev/null || { say "localsend-cli is not installed" "paru -S localsend-cli-bin"; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
what="$(basename -- "${1:-}")"
[[ $# -lt 2 ]] || what="$# files"

if [[ $# -eq 0 ]]; then
  types="$(wl-paste --list-types 2>/dev/null || true)"
  if grep -qx 'text/uri-list' <<<"$types"; then
    while IFS= read -r file; do
      [[ "$file" != file://* ]] || set -- "$@" "$(python3 -c 'import sys, urllib.parse; print(urllib.parse.unquote(sys.argv[1][7:]))' "$file")"
    done < <(wl-paste --type text/uri-list | tr -d '\r'; echo)
    what="$# copied files"
  fi
  if [[ $# -eq 0 ]] && image="$(grep -m1 -xE 'image/(png|jpeg|webp|gif)' <<<"$types")"; then
    set -- "$work/clipboard-$(date +%Y%m%d-%H%M%S).${image#image/}"
    wl-paste --type "$image" >"$1"
    what="copied picture"
  fi
  if [[ $# -eq 0 ]]; then
    wl-paste --no-newline >"$work/text" 2>/dev/null || true
    [[ -s "$work/text" ]] || { say "Nothing is copied"; exit 1; }
    what="copied text"
  fi
fi

# Paths may start with "-"; the tool gets full paths.
if [[ $# -gt 0 ]]; then
  files=()
  for file in "$@"; do
    [[ -e "$file" ]] || { say "There is no file $file"; exit 1; }
    files+=("$(realpath -- "$file")")
  done
  command=(localsend-cli send --to "$device" "${files[@]}")
  input=/dev/null
else
  command=(localsend-cli send --to "$device" --text -)
  input="$work/text"
fi
if "${command[@]}" <"$input" >"$work/log" 2>&1; then
  say "Sent to $nick" "$what"
else
  [[ ! -t 1 ]] || cat "$work/log" >&2
  say "Not sent to $nick" "$(tail -1 "$work/log"). Is LocalSend open there?"
  exit 1
fi
