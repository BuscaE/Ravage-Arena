# python tools/ai/first.py out.txt: per kind and move, how the first and the later blows that landed ended
import sys, collections
t = collections.defaultdict(lambda: collections.Counter())
for line in open(sys.argv[1], encoding='utf8', errors='replace'):
    if line.startswith('F '):
        _, kind, n, move, pitch, gap, result, yaw, begun = line.split()
        when = 'first' if n == '1' else 'later'
        for key in ((kind, when, 'all', ''), (kind, when, move, f'{round(float(pitch)*5)/5:+.1f}/{yaw}')): t[key][result] += 1
for key in sorted(t):
    c = t[key]; n = sum(c.values())
    print('%-12s %-6s %-10s %9s  n=%-3d dead %3.0f%%  limbs %3.0f%%  wound %3.0f%%' % (*key, n, 100*c['DEAD']/n, 100*(n-c['DEAD']-c['-'])/n, 100*c['-']/n))
