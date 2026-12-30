#!/usr/bin/env bash
# Set the Asus PG32UCDM brightness, but only while it is showing this PC.
# Brightness is a monitor setting, so changing it while the Asus is switched
# to the Mac (DisplayPort-1, 0x0f) would dim the Mac's picture too.
# This PC is on HDMI-1: VCP 0x60 (input source) = 0x11. If the monitor does
# not answer, leave it alone.
#
# Usage: asus-brightness.sh <0-100>

src=$(ddcutil --model PG32UCDM getvcp 60 --brief 2>/dev/null | awk '{print $4}')
[[ "$src" == "x11" ]] || exit 0
exec ddcutil --model PG32UCDM setvcp 10 "$1"
