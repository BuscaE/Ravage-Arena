# python tools/ai/runs.py out.txt [more files]: per difficulty, skill and wave the share that is survived, seconds and themes,
# and the wave in which a run ends: where half of the runs are over, and the mean.
import sys, collections, random, statistics
random.seed(1)
t = collections.defaultdict(list)
deaths = collections.defaultdict(list)
for name in sys.argv[1:]:
    for line in open(name, encoding='utf8', errors='replace'):
        if line.startswith('ERR') or 'rror' in line[:40]: print(line.strip()[:300])
        if line.startswith('D '):
            _, d, skill, wave, seed, cause, blows, time, *last = line.split()
            deaths[d, skill].append((cause, int(blows), last[0] if last else "-"))
        if line.startswith('W '):
            _, d, skill, style, wave, seed, theme, count, end, time, limbs, most = line.split()
            t[d, skill, int(wave)].append((end, float(time), theme, int(count), int(limbs), style))
for d, skill in sorted({k[:2] for k in t}):
    print(f'== {d}, {skill}')
    alive, mean, half, shares = 1, 0, None, []
    for wave in sorted(k[2] for k in t if k[:2] == (d, skill)):
        r = t[d, skill, wave]
        # as seen: the waves are drawn apart from each other, so the product of the shares leans neither way
        p = sum(x[0] != 'fell' for x in r) / len(r)
        mean += alive * (1 - p) * wave
        alive *= p
        if alive < 0.5 and half is None: half = wave
        shares.append((p, len(r)))
        themes = collections.Counter(x[2] for x in r)
        print(f"  {wave:3}  n={len(r):2} survived {100*sum(x[0]!='fell' for x in r)/len(r):4.0f}%  still in the run {100*alive:3.0f}%  {statistics.mean(x[1] for x in r):5.1f} s  {statistics.mean(x[3] for x in r):.1f} came  time up {sum(x[0]=='time' for x in r)}  " + ' '.join(f'{k}:{sum(x[0]=="fell" for x in r if x[2]==k)}/{v}' for k, v in themes.items()))
    draws = [] # how far off that can be: the same waves drawn again, nine of ten times it is between these two
    for _ in range(2000):
        left, end = 1, len(shares) + 1
        for i, (p, n) in enumerate(shares):
            left *= sum(random.random() < (p * n + 0.5) / (n + 1) for _ in range(n)) / n
            if left < 0.5: end = i + 1; break
        draws.append(end)
    draws.sort()
    name = lambda i: 'later' if i > len(shares) else str(first + i - 1)
    first = min(k[2] for k in t if k[:2] == (d, skill))
    print(f'  half of the runs end by wave {half} (between {name(draws[100])} and {name(draws[1899])}); mean {mean + alive * wave:.1f}{"+" if alive > 0.1 else ""}')
    if deaths[d, skill]:
        causes = collections.Counter(x[0] for x in deaths[d, skill])
        print('  died of ' + ', '.join(f'{c} {n}' for c, n in causes.most_common()) + f"; {sum(x[1] <= 1 for x in deaths[d, skill])} of {len(deaths[d, skill])} with the first blow: " + ', '.join(f'{c} by {l} {n}' for (c, l), n in collections.Counter((x[0], x[2]) for x in deaths[d, skill] if x[1] <= 1).most_common()))
