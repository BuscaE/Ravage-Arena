import sys,collections
secs=float(sys.argv[2]); parts=int(sys.argv[3]) if len(sys.argv)>3 else 3
d=collections.defaultdict(lambda:[0,0,0,0])
for l in open(sys.argv[1],encoding='utf8',errors='replace'):
    if 'rror' in l[:60]: print(l[:300])
    if l.startswith("B "):
        _,style,ad,seed,at,who,mv,la,bl,pa=l.split()
        k=(style,ad,who,min(parts-1,int(float(at)/secs*parts)))
        x=d[k]; x[0]+=1; x[1]+=int(la); x[2]+=int(bl); x[3]+=int(pa)
for key in sorted({k[:3] for k in d}):
    print("%-9s adapt %-4s %s "%key + " | ".join("n %4d land %3.0f%% block %3.0f%% parry %3.0f%%"%(d[key+(p,)][0],*(100*d[key+(p,)][j]/max(1,d[key+(p,)][0]) for j in (1,2,3))) for p in range(parts)))
