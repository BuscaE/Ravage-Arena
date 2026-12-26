import sys, collections
swings=collections.Counter(); at=collections.defaultdict(collections.Counter); began=collections.defaultdict(collections.Counter)
for l in open(sys.argv[1],encoding='utf8',errors='replace'):
    if not l.startswith("L "):
        if "rror" in l: print(l.strip()[:200])
        continue
    _,who,kind,what,a,b=l.split()
    k=(kind,who)
    if what=="swings": swings[k]+=1
    else: at[k][a]+=1; began[k][b]+=1
for k in sorted(swings):
    n=sum(at[k].values())
    f=lambda c:", ".join(f"{x} {100*v//max(n,1)}%" for x,v in c.most_common(7))
    print(f"{k[0]:12}{k[1]:4} {swings[k]:4} swings {100*n//swings[k]:3}% land | landing on: {f(at[k])} | begun at: {f(began[k])}")
