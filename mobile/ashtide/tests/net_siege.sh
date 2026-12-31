#!/bin/bash
# Survival, defence and the mission between separate copies of the game on this machine, in real time (about 9 minutes).
# usage: tests/net_siege.sh [godot] [drill]     drill: only the short run through every action
# Each room gets its own network, so they run side by side; needs unshare. "bad" rooms have a late, lossy line.
cd "$(dirname "$0")/.." || exit 1
G=${1:-godot}; L=$(mktemp -d); export G L
room() { # tag guests mode skill god|drill|- [quit seconds of the last guest [back]]
  case $1 in *bad*) python3 tests/bad_line.py 47799 47717 60 15 3 & export WRATH_DIAL=47799;; esac
  T="$G --headless res://tests/net_siege.tscn --"; timeout 620 $T host $2 $3 $4 $5 >$L/$1.host 2>&1 & h=$!
  for i in $(seq $2); do timeout 620 $T guest $i $([ "$i" = "$2" ] && echo $6 $7) >$L/$1.guest$i 2>&1 & done
  wait $h; sleep 1; pkill -P $$ python3
}
export -f room
UP='import fcntl,socket,struct;s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);r=fcntl.ioctl(s,0x8913,struct.pack("16sh",b"lo",0)+bytes(22));f=struct.unpack("16sh",r[:18])[1];fcntl.ioctl(s,0x8914,struct.pack("16sh",b"lo",f|1)+bytes(22))'
own() { unshare -rn bash -c "python3 -c '$UP'; room $*"; }
own drill 1 mission easy drill
if [ "$2" != drill ]; then own def 2 defense easy god & own srvbad 1 survival easy god & wait; own misleave 1 mission normal god 55 & own misbad 1 mission easy god & wait; own cutback 1 mission normal god 50 back; fi
python3 tests/net_siege.py $L $(ls $L | sed -n 's/\.host$//p')
