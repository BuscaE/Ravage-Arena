# What became of a stand-in's blows by what the opponent was doing when they began: python tools/ai/defence.py out.txt
import collections, sys
c = collections.Counter()
for l in open(sys.argv[1], encoding='utf8', errors='replace'):
    if l.startswith('W '):
        d = dict(p.split('=') for p in l.split()[2:])
        c[(d['start'], 'chained' if d['chained'] == 'true' else 'opener', 'guard' if d['guardAfter'] != '-' else 'none', d['result'])] += 1
    elif 'rror' in l[:80]:
        print(l[:300])
for k, v in sorted(c.items()):
    print(f"{k[0]:14} {k[1]:8} {k[2]:6} {k[3]:5} {v}")
