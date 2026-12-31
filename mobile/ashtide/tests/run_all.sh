#!/bin/sh
# Runs every test group in its own process, a few at a time. usage: tests/run_all.sh [godot binary] [jobs]
cd "$(dirname "$0")/.." || exit 1
G=${1:-godot}; J=${2:-4}; L=$(mktemp -d)
printf '%s\n' units pc rules session combat aim senses tdm duel map domination souk tunnels guns opening story rooms coop finale scenes campaign win lose ui money terminal wounded siege siege_ui generator defense mission extraction roam sea |
	xargs -P "$J" -I{} sh -c "$G --headless --fixed-fps 60 res://tests/run_tests.tscn -- {} >$L/{}.log 2>&1 || echo {} >>$L/bad"
grep -hE '^RESULT|FAIL|SCRIPT ERROR|Parse Error' "$L"/*.log | sort | uniq -c
[ ! -f "$L/bad" ] && ! grep -qhE 'SCRIPT ERROR|Parse Error' "$L"/*.log && echo "ALL GROUPS PASSED" && exit 0
echo "FAILED: $(tr '\n' ' ' <"$L/bad" 2>/dev/null) logs in $L"; exit 1
