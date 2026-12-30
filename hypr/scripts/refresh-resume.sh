#!/usr/bin/env bash
# After resume, the ASUS on HDMI can come back at 60 Hz instead of the 240 Hz
# in conf/monitors.lua, and `hyprctl reload` alone does not re-apply an
# unchanged monitor rule. Step it to a different mode first, then reload so
# the full rule from monitors.lua (mode, scale, HDR keys) is applied again.

DESC="ASUSTek COMPUTER INC PG32UCDM T6LMQV013076"

rate() {
	hyprctl monitors -j | jq -r --arg d "$DESC" \
		'.[] | select(.description == $d) | .refreshRate | floor'
}

sleep 2
r=$(rate)
[[ -z "$r" || "$r" -ge 200 ]] && exit 0

hyprctl dispatch "function() hl.monitor({ output = \"desc:$DESC\", mode = \"3840x2160@120\", position = \"0x0\", scale = 1.33 }) end" >/dev/null
sleep 2
hyprctl reload >/dev/null
