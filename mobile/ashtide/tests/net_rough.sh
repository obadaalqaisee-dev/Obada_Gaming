#!/bin/bash
# What real phones do to a room: the host leaves the game for a moment, a guest dies and comes back, nobody answers.
# usage: tests/net_rough.sh [godot]
cd "$(dirname "$0")/.." || exit 1
G=${1:-godot}; L=$(mktemp -d); T="$G --headless res://tests/net_peer.tscn --"; bad=0
ck() { if grep -q "$2" "$L/$1"; then echo "ok    $3"; else echo "FAIL  $3"; bad=1; tail -3 "$L/$1"; fi; }
# the host's phone freezes, as Android does when another app is opened, just when the friend knocks
timeout 90 $T host 1 duel quay7 2 >$L/h1 2>&1 & sleep 3; H=$(pgrep -f "net_peer.tscn -- host 1 duel quay7 2" | tail -1)
kill -STOP $H; timeout 80 $T guestcode 1 >$L/g1 2>&1 & sleep 12; kill -CONT $H
for i in $(seq 25); do grep -q ENTERED $L/g1 && break; sleep 1; done
ck g1 "ENTERED" "a friend gets in after the host was away for nine seconds"; ck h1 "SEATS.*Friend1/1\*" "and has his seat"
pkill -f "net_peer.tscn -- (host|guestcode)"; sleep 1
# a guest's phone dies in the lobby of a duel and knocks again
timeout 90 $T host 9 duel quay7 2 >$L/h2 2>&1 & sleep 2; timeout 60 $T guestcode 1 >$L/g2 2>&1 & sleep 6
pkill -9 -f "net_peer.tscn -- guestcode"; timeout 40 $T guestcode 1 >$L/g3 2>&1 & sleep 7
ck g2 "ENTERED" "first time in"; ck g3 "ENTERED" "the same phone is let back in at once, although its old link has not timed out"
pkill -f "net_peer.tscn -- (host|guestcode)"; sleep 1
# nobody there
timeout 40 $T guestcode 1 short >$L/g4 2>&1; ck g4 "CLOSED NET_SILENT" "no answer is told as no answer"
[ $bad = 0 ] && echo "ROUGH PASSED" || echo "logs in $L"; exit $bad
