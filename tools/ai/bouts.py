import sys, collections, statistics
rows=collections.OrderedDict(); by=[int(x) for x in (sys.argv[2] if len(sys.argv)>2 else "0,1,2,3").split(",")]
for l in open(sys.argv[1],encoding='utf8',errors='replace'):
    if l.startswith("ERR") or "rror" in l[:40]: print(l.strip()[:300]); continue
    if not l.startswith("R "): continue
    _,key,rest=l.split(" ",2)
    d={k:float(v) for k,v in (p.split("=") for p in rest.split())}
    ks=key.split("/"); rows.setdefault(" ".join(ks[i] for i in by),[]).append(d)
print(f"{'':34} n   win% lose% | time  med | first | /min att grd kick fnt roll | gap  retr% | blk% | hit take | limbs own | ms")
for k in sorted(rows):
    r=rows[k]; T=sum(x['time'] for x in r); n=len(r)
    m=lambda q: sum(x.get(q,0) for x in r)/T*60
    s=lambda q: sum(x.get(q,0) for x in r)/n
    w=lambda q: sum(x[q]*x['time'] for x in r)/T
    f=[x['first'] for x in r if 'first' in x]
    print(f"{k:34} {n:3} {100*s('won'):4.0f} {100*sum(1 for x in r if x['lost'] and not x['won'])/n:5.0f} | {T/n:4.1f} {statistics.median(x['time'] for x in r):4.1f} | {statistics.mean(f) if f else -1:4.1f}  | {m('attacks'):5.1f} {m('guards'):5.1f} {m('kicks'):4.1f} {m('feints'):4.1f} {m('rolls'):4.1f} | {w('distance'):4.1f} {100*w('retreat'):4.0f} | {100*sum(x['blocked'] for x in r)/max(1,sum(x['swings'] for x in r)):3.0f} | {s('hits'):.1f} {s('taken'):.1f} | {s('limbs'):.1f} {s('own'):.1f} | {s('thinkMs'):.3f}")
