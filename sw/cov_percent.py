import re,collections
tot=collections.Counter();hit=collections.Counter();f=collections.defaultdict(lambda:[0,0])
for l in open('coverage_out/merged.dat',errors='replace'):
    if not l.startswith("C '"): continue
    body,n=l[3:].rsplit("' ",1)
    d=dict(p.split('\x02',1) for p in body.split('\x01') if '\x02' in p)
    if not d.get('f','').startswith('rtl/'): continue
    t=d.get('page','').split('/')[0]
    ok=int(n)>0; tot[t]+=1; hit[t]+=ok
    f[(t,d['f'])][0]+=ok; f[(t,d['f'])][1]+=1
for t in tot: print(t,hit[t],tot[t],round(100*hit[t]/tot[t],1))
for k,v in sorted(f.items()): print(k,v,round(100*v[0]/v[1],1))
