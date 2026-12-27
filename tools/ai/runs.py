# python tools/ai/runs.py out.txt [more files]: per difficulty, skill and wave the share that is survived, seconds and themes,
# and the wave in which a run ends: where half of the runs are over, and the mean.
import sys, collections, statistics
t = collections.defaultdict(list)
deaths = collections.defaultdict(list)
for name in sys.argv[1:]:
    for line in open(name, encoding='utf8', errors='replace'):
        if line.startswith('ERR') or 'rror' in line[:40]: print(line.strip()[:300])
        if line.startswith('D '):
            _, d, skill, wave, seed, cause, blows, time = line.split()
            deaths[d, skill].append((cause, int(blows)))
        if line.startswith('W '):
            _, d, skill, style, wave, seed, theme, count, end, time, limbs, most = line.split()
            t[d, skill, int(wave)].append((end, float(time), theme, int(count), int(limbs), style))
for d, skill in sorted({k[:2] for k in t}):
    print(f'== {d}, {skill}')
    alive, mean, half = 1, 0, None
    for wave in sorted(k[2] for k in t if k[:2] == (d, skill)):
        r = t[d, skill, wave]
        # one in two more than was seen: a wave nobody lost out of a few is not one that is never lost
        p = (sum(x[0] != 'fell' for x in r) + 0.5) / (len(r) + 1)
        mean += alive * (1 - p) * wave
        alive *= p
        if alive < 0.5 and half is None: half = wave
        themes = collections.Counter(x[2] for x in r)
        print(f"  {wave:3}  n={len(r):2} survived {100*sum(x[0]!='fell' for x in r)/len(r):4.0f}%  still in the run {100*alive:3.0f}%  {statistics.mean(x[1] for x in r):5.1f} s  {statistics.mean(x[3] for x in r):.1f} came  time up {sum(x[0]=='time' for x in r)}  " + ' '.join(f'{k}:{sum(x[0]=="fell" for x in r if x[2]==k)}/{v}' for k, v in themes.items()))
    print(f'  half of the runs end by wave {half}; mean {mean + alive * wave:.1f}{"+" if alive > 0.1 else ""}')
    if deaths[d, skill]:
        causes = collections.Counter(c for c, _ in deaths[d, skill])
        print('  died of ' + ', '.join(f'{c} {n}' for c, n in causes.most_common()) + f"; {sum(b <= 1 for _, b in deaths[d, skill])} of {len(deaths[d, skill])} with the first blow, HeadLost with the first {sum(b <= 1 and c == 'HeadLost' for c, b in deaths[d, skill])}")
