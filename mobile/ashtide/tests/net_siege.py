"""Compares what the phones of a shared siege noted. Called by net_siege.sh: net_siege.py <log dir> <rooms...>"""
import json,re,sys,glob
L,tags=sys.argv[1],sys.argv[2:]; bad=0
def ck(ok,w):
    global bad; print(('ok    ' if ok else 'FAIL  ')+w); bad+=not ok
def get(f,k):
    m=re.findall(r'\] '+k+r' (.*)',open(f,errors='replace').read()); return m[-1] if m else None
def far(a,b): return ((a[0]-b[0])**2+(a[1]-b[1])**2)**.5
def q(d,p): d=sorted(d); return d[min(len(d)-1,int(len(d)*p))] if d else 99
for t in tags:
    h=f'{L}/{t}.host'; gs=sorted(glob.glob(f'{L}/{t}.guest*')); txt=''.join(open(f,errors='replace').read() for f in [h]+gs)
    errs=set(re.findall(r'(?:SCRIPT ERROR|handle_crash).*',txt)); ck(not errs,f'{t}: no script errors {list(errs)[:4]}')
    if t=='drill':
        for l in re.findall(r'^(?:ok|FAIL) .*',txt,re.M): print(l); bad+=l.startswith('FAIL')
        ck(len(re.findall(r'^ok    drill',txt,re.M))>=27,'drill: every step was reached'); continue
    r=json.loads(get(h,'RESULT') or 'null'); ck(r is not None,f'{t}: the match ends')
    if not r: print('   ',[l for l in open(h,errors='replace')][-3:]); continue
    print('    ',r['mode'],'home',r['home'],'wave',r['wave'],f"{r['time']}s",[(c['name'],c['kills'],c['earned'],c['spent'],c['downs'],c['revives']) for c in r['crew']]); print('    host',get(h,'TOLD'))
    hn=json.loads(get(h,'NOTES'))
    for g in gs:
        n=g.rsplit('.',1)[1]; gr=json.loads(get(g,'RESULT') or 'null')
        if gr is None: ck('PULLED' in open(g).read(),f'{t}: {n} left on purpose'); continue
        if t=='cutback':
            b=json.loads(get(g,'BACK') or '{}'); print('    ',get(g,'CUT'),'->',b); ck(b.get('in') and b.get('cash',0)>0 and b.get('guns',0)>0,'cutback: the same seat, money and guns after the link broke')
        ck(gr['crew']==r['crew'] and gr['home']==r['home'],f'{t}: {n} sees the same result'); me=[c for c in r['crew'] if c['id']==gr['seat']][0]
        print('    ',n,'shots',gr['shots'],'hits',gr['hits'],'guns',gr['guns'],me['kills'],'kills',get(g,'TOLD'))
        ck(gr['shots']>20 and me['kills']>3 and me['earned']>300,f'{t}: {n} really fought, and was paid'); ck(me['spent']>0 and len(gr['guns'])>1,f'{t}: {n} bought something')
        gn=json.loads(get(g,'NOTES')); ks=[k for k in gn if k in hn]
        p=[far(a,b) for k in ks for a,b in zip(hn[k]['p'],gn[k]['p']) if a[2] and b[2]]; z=[far(hn[k]['a'][i],gn[k]['a'][i]) for k in ks for i in gn[k]['a'] if i in hn[k]['a']]
        extra=sum(i not in hn[k]['a'] for k in ks for i in gn[k]['a']); miss=sum(i not in gn[k]['a'] for k in ks for i in hn[k]['a']); same=sum(hn[k]['n'][:4]==gn[k]['n'][:4] for k in ks)/max(1,len(ks)); cash=sum(hn[k]['n'][4:]==gn[k]['n'][4:] for k in ks)/max(1,len(ks))
        print(f'     compared {len(ks)} moments: people median {q(p,.5):.2f} p95 {q(p,.95):.2f} m, Ashen {len(z)} median {q(z,.5):.2f} p95 {q(z,.95):.2f} m, only there {extra}, missing {miss}, state equal {same:.0%}, money equal {cash:.0%}')
        slack=1.5 if 'bad' in t else 1
        ck(q(p,.5)<.9*slack and q(p,.95)<2.6*slack,f'{t}: {n} people stand in the same places'); ck(len(z)>100 and q(z,.5)<.7*slack and q(z,.95)<2.0*slack,f'{t}: {n} the Ashen too'); ck(same>.93 and (extra+miss)/max(1,len(z))<.05*slack,f'{t}: {n} same stage, gates and bodies')
print('NET SIEGE PASSED' if not bad else f'logs in {L}'); sys.exit(bad>0)
