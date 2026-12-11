"""Ringkas build/perf/<label>-{1,2,3}.json -> tabel median before vs after."""
import json, statistics, sys, os
base = sys.argv[1]
labels = sys.argv[2:] or ['before', 'after']
def load(l):
    runs = []
    for i in (1, 2, 3):
        f = os.path.join(base, f'{l}-{i}.json')
        if os.path.exists(f):
            r = json.load(open(f))
            if (r.get('metrics') or {}).get('completed') is not True:
                print(f'PERINGATAN: {l}-{i} tidak lengkap, tidak dipakai')
                continue
            runs.append(r)
    return runs
def med(runs, path):
    vals = []
    for r in runs:
        v = r
        for k in path:
            v = (v or {}).get(k) if isinstance(v, dict) else None
        if isinstance(v, bool): v = int(v)
        if isinstance(v, (int, float)): vals.append(v)
    if not vals: return None, []
    return statistics.median(vals), vals
rows = [
 ('Waktu start → daftar tampil (ms)', ('metrics','startup_to_list_ms')),
 ('Load data Bacaan saat start (tab belum dibuka)', ('metrics','posts_loads_at_startup')),
 ('Ambil 2000 catatan dari SQLite (ms)', ('metrics','repo_fetch_all_ms_avg')),
 ('Buka DB per panggilan (ms)', ('metrics','db_open_call_ms_avg')),
 ('Scroll: frame build rata-rata (ms)', ('scroll','average_frame_build_time_millis')),
 ('Scroll: frame build p90 (ms)', ('scroll','90th_percentile_frame_build_time_millis')),
 ('Scroll: frame build terburuk (ms)', ('scroll','worst_frame_build_time_millis')),
 ('Scroll: frame build > 16 ms (jank UI)', ('scroll','missed_frame_build_budget_count')),
 ('Scroll: raster rata-rata (ms)', ('scroll','average_frame_rasterizer_time_millis')),
 ('Scroll: frame raster > 16 ms', ('scroll','missed_frame_rasterizer_budget_count')),
 ('Scroll: jumlah frame', ('scroll','frame_count')),
 ('Search: frame build rata-rata (ms)', ('search','average_frame_build_time_millis')),
 ('Search: frame build terburuk (ms)', ('search','worst_frame_build_time_millis')),
 ('Search: frame build > 16 ms', ('search','missed_frame_build_budget_count')),
 ('Hapus: sampai daftar diperbarui (ms)', ('metrics','delete_to_updated_ms')),
 ('Hapus: posisi scroll sebelum (px)', ('metrics','delete_offset_before')),
 ('Hapus: posisi scroll sesudah (px)', ('metrics','delete_offset_after')),
 ('Hapus: spinner muncul (1 = ya)', ('metrics','delete_showed_spinner')),
 ('Hapus: frame build terburuk (ms)', ('delete','worst_frame_build_time_millis')),
 ('Detail ×5: frame build terburuk (ms)', ('detail_nav','worst_frame_build_time_millis')),
 ('Detail ×5: frame build > 16 ms', ('detail_nav','missed_frame_build_budget_count')),
 ('RSS awal (MB)', ('metrics','rss_mb_start')),
 ('RSS setelah scroll (MB)', ('metrics','rss_mb_after_scroll')),
 ('RSS setelah detail ×5 (MB)', ('metrics','rss_mb_after_nav')),
 ('RSS akhir (MB)', ('metrics','rss_mb_end')),
]
runs = {l: load(l) for l in labels}
print('| Metrik | ' + ' | '.join(f'{l} (median {len(runs[l])} run)' for l in labels) + ' |')
print('| --- |' + ' ---: |' * len(labels))
for name, path in rows:
    cells = []
    for l in labels:
        m, vals = med(runs[l], path)
        cells.append('–' if m is None else f'**{m:g}** ({", ".join(f"{v:g}" for v in vals)})')
    print(f'| {name} | ' + ' | '.join(cells) + ' |')
print()
print('Build widget (timeline, mode profile), median:')
keys = ['timeline_search_builds','timeline_delete_builds','timeline_assistant_builds']
for k in keys:
    names = sorted({n for l in labels for r in runs[l] for n in (r.get(k) or {})})
    print(f'\n{k}:')
    print('| Widget | ' + ' | '.join(labels) + ' |')
    print('| --- |' + ' ---: |' * len(labels))
    for n in names:
        print(f'| `{n}` | ' + ' | '.join(f'{statistics.median([(r.get(k) or {}).get(n,0) for r in runs[l]] or [0]):g}' for l in labels) + ' |')
print()
for l in labels:
    for i, r in enumerate(runs[l], 1):
        print(f'{l}-{i} search: tiles={r["metrics"].get("search_tiles_after_query")} first="{r["metrics"].get("search_first_title")}" errors={r["metrics"].get("uncaught_errors")}')

# --- Total build widget per skenario dari timeline mentah ---
def build_stats(path):
    d = json.load(open(path))
    ev = sorted([e for e in d['traceEvents'] if e.get('ph') in ('B', 'E') and e.get('cat') == 'Dart'], key=lambda e: e['ts'])
    depth = 0; frames = 0; widgets = 0
    for e in ev:
        n = e.get('name')
        if n == 'BUILD':
            if e['ph'] == 'B': depth += 1; frames += 1
            else: depth = max(0, depth - 1)
        elif depth and e['ph'] == 'B' and n and n[:1].isalpha() or (depth and e['ph'] == 'B' and n and n.startswith('_')):
            widgets += 1
    return frames, widgets
print('\nTotal build widget (semua widget di dalam fase BUILD), median:')
print('| Skenario | ' + ' | '.join(f'{l}: frame BUILD / widget / per frame' for l in labels) + ' |')
print('| --- |' + ' ---: |' * len(labels))
for sc in ('search', 'delete', 'assistant'):
    cells = []
    for l in labels:
        st = []
        for i in (1, 2, 3):
            f = os.path.join(base, f'{l}-{i}_timeline_{sc}.timeline.json')
            if os.path.exists(f): st.append(build_stats(f))
        if not st: cells.append('–'); continue
        fr = statistics.median([s[0] for s in st]); w = statistics.median([s[1] for s in st])
        cells.append(f'{fr:g} / **{w:g}** / {w/fr:.1f}' + f' ({", ".join(str(s[1]) for s in st)})')
    print(f'| {sc} | ' + ' | '.join(cells) + ' |')
