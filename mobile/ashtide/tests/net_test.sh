#!/bin/bash
# Plays shared rooms with separate copies of the game talking over this machine's network, in real time.
# usage: tests/net_test.sh [godot]      BAD=1 tests/net_test.sh puts a late, lossy line in between
cd "$(dirname "$0")/.." || exit 1
G=${1:-godot}; L=$(mktemp -d); T="$G --headless res://tests/net_peer.tscn --"
if [ -n "$BAD" ]; then python3 tests/bad_line.py 47799 47717 60 15 3 & P=$!; trap 'kill $P' EXIT; export WRATH_DIAL=47799; fi
T2="$G --headless res://tests/net_ui.tscn --"
round() { # name, guests, mode, map, limit, quit seconds of the last guest
  if [ "$1" = ui ]; then timeout 100 $T2 host >$L/ui.host 2>&1 & local h=$!; timeout 100 $T2 guest >$L/ui.guest 2>&1; wait $h; return; fi
  timeout 170 $T host $2 $3 $4 $5 >$L/$1.host 2>&1 & local h=$!
  for i in $(seq $2); do timeout 170 $T guest $i $([ "$i" = "$2" ] && echo $6) >$L/$1.guest$i 2>&1 & done
  wait $h; sleep 1
}
round ui 1;
round pair 1 tdm quay7 12; round trio 2 domination souk 40; round leaver 1 tdm tunnels 10 24; round duel 1 duel souk 5; round quitter 1 duel quay7 15 20
python3 - "$L" <<'P'
import json,re,sys,glob
L=sys.argv[1]; bad=0
def ck(ok,what):
    global bad; print(('ok    ' if ok else 'FAIL  ')+what); bad+=not ok
def get(f,k):
    m=re.findall(r'\] '+k+r' (.*)',open(f,errors='replace').read()); return m[-1] if m else None
u=open(f'{L}/ui.host',errors='replace').read()+open(f'{L}/ui.guest',errors='replace').read()
for l in re.findall(r'^(?:ok|FAIL) .*',u,re.M): print(l); bad+=l.startswith('FAIL')
ck(u.count('UI DONE')==2 and 'SCRIPT ERROR' not in u,'ui: both phones walk through every screen')
for r in ('pair','trio','leaver','duel','quitter'):
    fs=sorted(glob.glob(f'{L}/{r}.guest*')); h=f'{L}/{r}.host'; txt=''.join(open(f,errors='replace').read() for f in [h]+fs)
    ck('SCRIPT ERROR' not in txt,r+': no script errors'); hr=json.loads(get(h,'RESULT') or 'null'); ck(hr is not None,r+': the host reaches a result')
    print('   ',get(h,'OPEN'),'|',get(h,'SEATS')); 
    if not hr: continue
    print('   ',hr['scores'],hr['seats']); hw=json.loads(get(h,'WHERE'))
    if r in ('duel','quitter'): ck(len(hr['seats'])==2 and [s[2] for s in hr['seats']]==[0,1] and not any(s[1].startswith('BOT') for s in hr['seats']),r+': two people on opposite sides, no bots')
    if r=='quitter': ck('PULLED' in txt and hr['won'],r+': the one who stays wins'); continue
    if r=='leaver': ck('PULLED' in txt and any(s[1].startswith('Friend') for s in hr['seats']),r+': the match goes on after a phone dies'); continue
    for f in fs:
        ck('FOUND [{' in open(f).read(),r+': the room is found without a code'); g=json.loads(get(f,'RESULT') or 'null'); ck(g is not None,r+': '+f[-6:]+' sees the result')
        if not g: continue
        ck(g['scores']==hr['scores'] and g['seats']==hr['seats'],r+': same score and tally on both phones'); ck(g['won']==(g['winner']==g['team']),r+': the guest is told his own result')
        me=[s for s in hr['seats'] if s[0]==g['seat']][0]; print('    guest',me,'fired',g['shots']); ck(g['shots']>10,r+': the guest really took part')
        w=json.loads(get(f,'WHERE')); d=sorted(((hw[k][0]-w[k][0])**2+(hw[k][1]-w[k][1])**2)**.5 for k in w if k in hw); print('    positions compared',len(d),'median %.2f m  p95 %.2f m'%(d[len(d)//2],d[int(len(d)*.95)])); ck(len(d)>60 and d[len(d)//2]<(1.3 if __import__('os').environ.get('BAD') else .9) and d[int(len(d)*.95)]<(3.4 if __import__('os').environ.get('BAD') else 2.6),r+': people stand in the same places on both phones')
print('logs in',L); sys.exit(bad>0)
P
