"""Gambar flame chart dari trace timeline (mode profile) skenario streaming asisten."""
import json, sys, statistics
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

def spans(path):
    ev = json.load(open(path, encoding='utf-8'))['traceEvents']
    ev = [e for e in ev if e.get('ph') in 'BE' and 'ts' in e]
    tid = next(e['tid'] for e in ev if e['name'] == 'BUILD')
    ev = sorted((e for e in ev if e['tid'] == tid), key=lambda e: e['ts'])
    stack, builds = [], []
    for e in ev:
        if e['ph'] == 'B':
            stack.append([e['name'], e['ts'], None, len(stack), []])
        elif stack:
            s = stack.pop(); s[2] = e['ts']
            if stack: stack[-1][4].append(s)
            elif s[0] == 'BUILD': builds.append(s)
            if s[0] == 'BUILD' and stack: builds.append(s)
    return builds

def count(s): return 1 + sum(count(c) for c in s[4])
def has(s, n): return s[0] == n or any(has(c, n) for c in s[4])

def pick(builds):
    st = [b for b in builds if has(b, 'ChatBubble')]
    st.sort(key=lambda b: b[2] - b[1])
    return st, st[len(st) // 2]

def draw(ax, root, xmax):
    t0, d0 = root[1], root[3]
    def rec(s):
        x, w = (s[1] - t0) / 1000, (s[2] - s[1]) / 1000
        depth = s[3] - d0
        own = s[0] in ('AssistantPage', '_MessageList', '_MessageItem', '_Composer', 'ChatBubble')
        col = '#d9534f' if own else ('#5b8def' if s[0] == 'BUILD' else '#9fb7d9')
        ax.add_patch(plt.Rectangle((x, -depth - 1), w, 0.92, color=col, lw=0))
        if w > xmax / 40:
            ax.text(x + w / 2, -depth - 0.54, s[0], ha='center', va='center', fontsize=6, clip_on=True)
        for c in s[4]: rec(c)
    rec(root)
    ax.set_xlim(0, xmax); ax.set_ylim(-45, 0); ax.set_yticks([])
    ax.set_xlabel('ms sejak awal fase BUILD')

def main(label, path, out, xmax, nmax):
    builds = spans(path)
    st, med = pick(builds)
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(13, 9), gridspec_kw={'height_ratios': [3, 1.3]})
    draw(a1, med, xmax)
    a1.set_title(f'{label}: flame chart satu frame streaming (median durasi BUILD {(med[2]-med[1])/1000:.2f} ms, '
                 f'{count(med)-1} widget dibangun). Merah = widget halaman Asisten', fontsize=10)
    n = [count(b) - 1 for b in st]
    a2.bar(range(len(n)), n, color='#5b8def')
    a2.set_ylim(0, nmax); a2.set_xlabel('frame streaming ke-'); a2.set_ylabel('widget dibangun')
    a2.set_title(f'Widget dibangun per frame selama streaming: {len(n)} frame, total {sum(n)}, '
                 f'median {statistics.median(n):.0f}/frame', fontsize=10)
    fig.tight_layout(); fig.savefig(out, dpi=110)
    print(max(n), label, len(n), sum(n), statistics.median(n), (med[2]-med[1])/1000)

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), float(sys.argv[5]))
