# Table of tools/ai/strikes.luau: rows move, pitch, yaw; columns gaps. LA RA LL RL = limb lost, X = dead, number = voxels only.
import collections, sys
t = collections.defaultdict(dict); gaps = set()
for l in open(sys.argv[1], encoding='utf8', errors='replace'):
    if l.startswith('S '):
        _, move, pitch, yaw, gap, what, n = l.split()
        t[(move, float(pitch), int(yaw))][gap] = 'X' if what == 'DEAD' else what if what != '-' else (n if n != '0' else '.')
        gaps.add(gap)
    elif 'rror' in l[:80] or l.startswith('refused'):
        print(l[:300].strip())
gaps = sorted(gaps, key=float)
print(f"{'':22}" + ''.join(f"{g:>7}" for g in gaps))
for k in sorted(t):
    print(f"{k[0]:10} {k[1]:5} {k[2]:4} " + ''.join(f"{t[k].get(g, '?'):>7}" for g in gaps))
