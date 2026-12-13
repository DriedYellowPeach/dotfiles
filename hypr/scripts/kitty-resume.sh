#!/bin/sh

# Repair kitty's colours after resume.
# kitty's 256-colour palette lives in a GPU buffer that is corrupted on resume
# (indexed colours turn black/blue, truecolour is fine). SIGUSR1 reloads kitty's
# config, which re-uploads the palette.
#
# Sent straight at wake-up it has no lasting effect: the GPU is still bringing
# the outputs back. So wait until the session is unlocked, then reload, and
# once more in case the first one was still too early.

while pidof hyprlock >/dev/null; do
    sleep 0.5
done

sleep 0.5
pkill -USR1 -x kitty
sleep 3
pkill -USR1 -x kitty
