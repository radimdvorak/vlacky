#!/usr/bin/env python3
"""Porovná čísla v dokumentech Maintenance VI-A se zdrojovými JSON.

Použití (jen čtení, nic nezapisuje):

    python -I tools/check-bench-docs.py [kořen-repozitáře] [--quiet]

Zdroje: work/benchmarks/maintenance-vi-a-pc-2026-12-09.json (PC) a
maintenance-vi-a-a7-2026-12-09.json (Galaxy Tab A7). Kontrolované dokumenty:
work/maintenance-vi-a-measurement.md (tabulky 3A, 3B, 3C, 3D, 4, 6A, 6B, 6C
a číselné věty v 3D/3E/6C), work/maintenance-vi.md (kapitoly 3 a 5).

Pravidlo shody: číslo v dokumentu se zaokrouhlí na stejný počet desetinných
míst jako v dokumentu; zdroj je shodný, pokud |zdroj − dokument| ≤ 0,5 × 10^-d.
Rozsahy `a–b` se kontrolují jako dvojice min/max ze zdrojových hodnot.
Ukončení: 0 bez neshod, 1 s neshodami, 2 chyba použití.
"""

import json
import re
import sys
from pathlib import Path

NUM_RE = re.compile(r'-?\d{1,3}(?: \d{3})+(?:,\d+)?|-?\d+(?:,\d+)?')
BACKTICK_RE = re.compile(r'`([^`]+)`')
PC_JSON = 'work/benchmarks/maintenance-vi-a-pc-2026-12-09.json'
A7_JSON = 'work/benchmarks/maintenance-vi-a-a7-2026-12-09.json'
MEAS = 'work/maintenance-vi-a-measurement.md'
SUMMARY = 'work/maintenance-vi.md'
RESULTS = []


def clean(s):
    return (s.replace('**', '').replace('`', '').replace(' ', ' ')
             .replace(' ', ' ').replace('−', '-'))


def nums(s):
    """Čísla v buňce v pořadí výskytu jako (hodnota, počet desetinných míst)."""
    out = []
    for m in NUM_RE.finditer(clean(s)):
        t = m.group(0).replace(' ', '')
        dec = len(t.split(',')[1]) if ',' in t else 0
        out.append((float(t.replace(',', '.')), dec))
    return out


def backticks(s):
    return BACKTICK_RE.findall(s)


def split_row(line):
    s = line.strip()
    if s.startswith('|'):
        s = s[1:]
    if s.endswith('|'):
        s = s[:-1]
    return [c.strip() for c in s.split('|')]


def parse_tables(lines):
    out = []
    heading = ''
    i = 0
    while i < len(lines):
        ln = lines[i]
        if ln.startswith('#'):
            heading = ln
        if ln.startswith('|') and i + 1 < len(lines) and re.match(r'^\|[\s:|-]+\|\s*$', lines[i + 1]):
            header = split_row(ln)
            rows, row_lines = [], []
            j = i + 2
            while j < len(lines) and lines[j].startswith('|'):
                rows.append(split_row(lines[j]))
                row_lines.append(j + 1)
                j += 1
            out.append({'line': i + 1, 'heading': heading, 'header': header,
                        'rows': rows, 'row_lines': row_lines})
            i = j
            continue
        i += 1
    return out


def record(where, label, doc, dec, src, note='', tol=None):
    if src is None:
        status = 'ZDROJ CHYBÍ'
    else:
        limit = tol if tol is not None else 0.5 * 10 ** -dec
        status = 'OK' if abs(src - doc) <= limit + 1e-9 else 'NESHODA'
    RESULTS.append((where, label, doc, src, status, note))


def record_range(where, label, doc_lo, doc_hi, dec, values, note=''):
    vals = [v for v in values if v is not None]
    if not vals:
        RESULTS.append((where, label, (doc_lo, doc_hi), None, 'ZDROJ CHYBÍ', note))
        return
    lo, hi = min(vals), max(vals)
    ok_lo = abs(lo - doc_lo) <= 0.5 * 10 ** -dec + 1e-9
    ok_hi = abs(hi - doc_hi) <= 0.5 * 10 ** -dec + 1e-9
    status = 'OK' if ok_lo and ok_hi else 'NESHODA'
    RESULTS.append((where, label, (doc_lo, doc_hi), (round(lo, 4), round(hi, 4)), status, note))


def find_line(md_lines, needle):
    want = clean(needle)
    for k, ln in enumerate(md_lines, 1):
        if want in clean(ln):
            return k
    return None


def ref(path, md_lines, needle):
    k = find_line(md_lines, needle)
    return f'{path}:{k}' if k else f'{path}:NENALEZENO({needle[:30]})'


def run(root):
    pc = json.loads((root / PC_JSON).read_text(encoding='utf-8'))
    a7 = json.loads((root / A7_JSON).read_text(encoding='utf-8'))
    meas_path = root / MEAS
    sum_path = root / SUMMARY
    meas_lines = meas_path.read_text(encoding='utf-8').split('\n')
    sum_lines = sum_path.read_text(encoding='utf-8').split('\n')
    meas = parse_tables(meas_lines)
    M = MEAS
    S = SUMMARY

    pc_smooth = {(e['fixture'], e['mode']): e for e in pc['smoothness']}
    pc_diag = {(e['fixture'], e['mode']): e for e in pc['diagnostics']}
    pc_instr = {e['mode']: e for e in pc['instrumentation_overhead_stress']}
    pc_spec = {e['profile']: e['modes'] for e in pc['specialized_scenes']}
    a7_smooth = {(e['fixture'], e['mode']): e for e in a7['smoothness']}
    a7_diag = {(e['fixture'], e['profile']): e['modes'] for e in a7['diagnostics']}
    a7_sw = {k: v['switch_diag'][0] for k, v in a7['switch_diag'].items()}
    pc_sw = pc['switch_diag']
    STRESS3D = ['near', 'cab', 'driver', 'crowd', 'parking', 'depot', 'driver_fog']
    STRESS3D_6 = ['near', 'cab', 'driver', 'crowd', 'parking', 'depot']

    # ---- 3A: PC plynulost (regular, stress)
    for t in meas:
        if not t['header'] or t['header'][0] != 'Pohled' or 'Snímků' not in t['header'][2]:
            continue
        fixture = backticks(t['heading'])[0]
        for r, rl in zip(t['rows'], t['row_lines']):
            mode = backticks(r[0])[0]
            e = pc_smooth[(fixture, mode)]
            w = f'{M}:{rl} 3A {fixture}/{mode}'
            record(w, 'snímků celkem', nums(r[2])[0][0], 0, e['frames_total'])
            for col, key, rkey in ((3, 'p50_ms', 'p50_range_ms'), (4, 'p95_ms', 'p95_range_ms'),
                                   (5, 'p99_ms', 'p99_range_ms')):
                v = nums(r[col])
                record(w, key, v[0][0], v[0][1], e[key])
                if len(v) >= 3:
                    record_range(w, key + ' rozsah', v[1][0], v[2][0], v[1][1], e[rkey])
            record(w, 'průměr', nums(r[6])[0][0], nums(r[6])[0][1], e['mean_ms'])
            record(w, 'max', nums(r[7])[0][0], nums(r[7])[0][1], e['max_ms'])
            record(w, 'main', nums(r[9])[0][0], nums(r[9])[0][1], e['main_update_ms'])
            record(w, 'render', nums(r[10])[0][0], nums(r[10])[0][1], e['render_phase_ms'])
            dc = nums(r[11])
            record(w, 'draw calls', dc[0][0], 0, e['draw_calls_mean'])
            record(w, 'primitiva', dc[1][0], 0, e['primitives_mean'])
            record(w, 'VRAM', nums(r[12])[0][0], nums(r[12])[0][1], e['video_mb_mean'])

    # ---- 3B: PC přepnutí 2D<->3D
    for t in meas:
        if not t['header'] or t['header'][0] != 'Svět' or not t['header'][1].startswith('Přechod'):
            continue
        for r, rl in zip(t['rows'], t['row_lines']):
            world = backticks(r[0])[0]
            trans = backticks(r[1])[0]
            sw = pc_sw[world]
            w = f'{M}:{rl} 3B {world}/{trans}'
            if trans == 'cold_2d_to_3d':
                c = sw['cold_2d_to_3d']
                record(w, 'set_mode', nums(r[2])[0][0], nums(r[2])[0][1], c['set_mode_ms'])
                record(w, 'build', nums(r[3])[0][0], nums(r[3])[0][1], c['build_ms'])
                record(w, 'first_frame', nums(r[4])[0][0], nums(r[4])[0][1], c['first_frame_ms'])
            else:
                lst = sw[trans]
                sm, ff = nums(r[2]), nums(r[4])
                for i, (v, d) in enumerate(sm):
                    record(w, f'set_mode {i + 1}. cyklus', v, d, lst[i]['set_mode_ms'])
                for i, (v, d) in enumerate(ff):
                    record(w, f'first_frame {i + 1}. cyklus', v, d, lst[i]['first_frame_ms'])

    # ---- 3C: režie instrumentace (stress)
    for t in meas:
        if not t['header'] or t['header'][0] != 'Pohled' or 'vypnutá' not in t['header'][4]:
            continue
        for r, rl in zip(t['rows'], t['row_lines']):
            mode = backticks(r[0])[0]
            e = pc_instr[mode]
            w = f'{M}:{rl} 3C {mode}'
            for col, key in ((1, 'smooth_baseline_main_ms'), (2, 'diag_off_main_ms'), (3, 'diag_on_main_ms'),
                             (4, 'disabled_delta_ms'), (5, 'enabled_delta_ms')):
                v = nums(r[col])
                record(w, key, v[0][0], v[0][1], e[key])
            p95 = nums(r[6])
            for (v, d), key in zip(p95, ('smooth_baseline_p95_ms', 'diag_off_p95_ms', 'diag_on_p95_ms')):
                record(w, key, v, d, e[key])
            record(w, 'volání sond/snímek', nums(r[7])[0][0], nums(r[7])[0][1], e['probe_calls_per_frame'])

    # ---- 3D: _draw a queue_redraw (PC, stress a regular)
    for t in meas:
        if not t['header'] or len(t['header']) < 2 or 'draws' not in t['header'][1]:
            continue
        fixture = next(x for x in backticks(t['heading']) if x in ('stress', 'regular'))
        for c in range(1, len(t['header'])):
            mode = backticks(t['header'][c])[0]
            fm = re.search(r'(\d[\d ]*)\s*fr\)', clean(t['header'][c]))
            e = pc_diag[(fixture, mode)]
            if fm:
                record(f'{M}:{t["line"]} 3D {fixture}/{mode}', 'snímky (medián)',
                       float(fm.group(1).replace(' ', '')), 0, e['frames_median'])
            for r, rl in zip(t['rows'], t['row_lines']):
                name = backticks(r[0])[0]
                w = f'{M}:{rl} 3D {fixture}/{mode} {name}'
                parts = [p.strip() for p in r[c].split(' / ')]
                if name.startswith('cargo.draw_character'):
                    probe, cen, red = name, None, None
                else:
                    probe, cen, red = 'draw:' + name, name, name
                us = nums(parts[-1])
                src_us = e['probes'].get(probe, {}).get('exclusive_us_per_frame', 0.0)
                if us:
                    record(w, 'µs/f', us[0][0], us[0][1], src_us)
                if len(parts) >= 3 and nums(parts[0]):
                    src_draws = e['draw_census'][cen] if cen in e['draw_census'] else                         e['probes'].get(probe, {}).get('calls', 0)
                    record(w, 'draws', nums(parts[0])[0][0], 0, src_draws)
                if red and len(parts) >= 3 and nums(parts[1]):
                    record(w, 'queues', nums(parts[1])[0][0], 0, e['redraw_queues'].get(red, 0))

    # ---- 3D _process sondy
    for t in meas:
        if not t['header'] or t['header'][0] != 'Sonda':
            continue
        cols = {c: backticks(t['header'][c]) for c in range(1, len(t['header']))}
        for r, rl in zip(t['rows'], t['row_lines']):
            toks = backticks(r[0])
            keys = []
            for tok in toks:
                if tok in ('grid_index',):
                    tok = 'traffic.grid_index'
                elif tok in ('grid_build',):
                    tok = 'traffic.grid_build'
                keys.append(tok)
            if keys and keys[0] == 'traffic.grid_build' and len(toks) == 2:
                keys = ['traffic.grid_build', 'traffic.grid_index']
            for c, hdr in cols.items():
                fixture, mode = hdr[0].split('/')
                e = pc_diag[(fixture, mode)]
                cell = nums(r[c])
                if not cell:
                    continue
                src = sum(e['probes'].get(k, {}).get('exclusive_us_per_frame', 0.0) for k in keys)
                record(f'{M}:{rl} 3D-proc {fixture}/{mode} {toks[0]}', 'µs/f', cell[0][0], cell[0][1], src)

    # ---- 4: rozdělení main_update (PC diag)
    cats = ['draw_2d', 'sim_traffic_train', 'view3d_sync_ctrl', 'other_process', 'unmeasured_main_update']
    for t in meas:
        if not t['header'] or not t['header'][0].startswith('Svět') or 'main_update' not in t['header'][1]:
            continue
        for r, rl in zip(t['rows'], t['row_lines']):
            fixture, mode = backticks(r[0])[0].split('/')
            e = pc_diag[(fixture, mode)]
            w = f'{M}:{rl} 4 {fixture}/{mode}'
            m = nums(r[1])[0]
            record(w, 'main_update', m[0], m[1], e['main_update_ms'])
            for k, key in enumerate(cats):
                v, pct = nums(r[2 + k])[0], nums(r[2 + k])[1]
                record(w, key, v[0], v[1], e['categories_ms'][key])
                src_pct = e['categories_ms'][key] / e['main_update_ms'] * 100
                record(w, key + ' %', pct[0], pct[1], src_pct, tol=0.15)
            record(w, 'render_phase', nums(r[7])[0][0], nums(r[7])[0][1], e['render_phase_ms'])
            vp = nums(r[8])
            record(w, 'viewport_cpu', vp[0][0], vp[0][1], e['viewport_cpu_ms'])
            record(w, 'viewport_gpu', vp[1][0], vp[1][1], e['viewport_gpu_ms'])

    # ---- 6A: A7 plynulost
    for t in meas:
        if not t['header'] or t['header'][0] != 'Svět' or 'P50' not in t['header'][2]:
            continue
        for r, rl in zip(t['rows'], t['row_lines']):
            fixture, mode = backticks(r[0])[0], backticks(r[1])[0]
            e = a7_smooth[(fixture, mode)]
            w = f'{M}:{rl} 6A {fixture}/{mode}'
            p50, p95 = nums(r[2]), nums(r[3])
            record(w, 'P50', p50[0][0], p50[0][1], e['p50_ms'])
            if len(p50) >= 3:
                record_range(w, 'P50 rozsah', p50[1][0], p50[2][0], p50[1][1], e['p50_range_ms'])
            record(w, 'P95', p95[0][0], p95[0][1], e['p95_ms'])
            if len(p95) >= 3:
                record_range(w, 'P95 rozsah', p95[1][0], p95[2][0], p95[1][1], e['p95_range_ms'])
            record(w, 'P99', nums(r[4])[0][0], nums(r[4])[0][1], e['p99_ms'])
            mx = nums(r[5])
            record(w, 'průměr', mx[0][0], mx[0][1], e['mean_ms'])
            record(w, 'max', mx[1][0], mx[1][1], e['max_ms'])
            mr = nums(r[6])
            record(w, 'main', mr[0][0], mr[0][1], e['main_update_ms'])
            record(w, 'render', mr[1][0], mr[1][1], e['render_phase_ms'])
            vz = nums(r[7])
            record(w, 'auta min', vz[0][0], 0, e['car_distance_min'])
            record(w, 'vlaky min', vz[1][0], 0, e['train_distance_min'])

    # ---- 6B: A7 přepnutí
    for t in meas:
        if not t['header'] or t['header'][0] != 'Svět' or 'Studený' not in t['header'][1]:
            continue
        for r, rl in zip(t['rows'], t['row_lines']):
            fixture = backticks(r[0])[0]
            sw = a7_sw[f'a7_switch_{fixture}_r1']
            w = f'{M}:{rl} 6B {fixture}'
            cold = nums(r[1])
            c = sw['cold_2d_to_3d']
            record(w, 'studený build', cold[0][0], cold[0][1], c['build_ms'])
            record(w, 'studený set_mode', cold[1][0], cold[1][1], c['set_mode_ms'])
            record(w, 'studený first_frame', cold[2][0], cold[2][1], c['first_frame_ms'])
            for col, key in ((2, 'warm_2d_to_3d'), (3, 'warm_3d_to_2d')):
                v = nums(r[col])
                for i in range(3):
                    record(w, f'{key} set_mode {i + 1}', v[i][0], v[i][1], sw[key][i]['set_mode_ms'])
                    record(w, f'{key} first_frame {i + 1}', v[3 + i][0], v[3 + i][1],
                           sw[key][i]['first_frame_ms'])

    # ---- 6C: A7 rozpad main_update
    for t in meas:
        if not t['header'] or not t['header'][0].startswith('Svět / Pohled') or 'Poměr' not in t['header'][7]:
            continue
        for r, rl in zip(t['rows'], t['row_lines']):
            fixture, mode = backticks(r[0])[0].split('/')
            m7 = a7_diag[(fixture, 'gameplay')][mode]
            e_pc = pc_diag[(fixture, mode)]
            w = f'{M}:{rl} 6C {fixture}/{mode}'
            record(w, 'main', nums(r[1])[0][0], nums(r[1])[0][1], m7['main_update_ms'])
            keys6c = ['draw_2d', 'sim_traffic_train', 'view3d_sync_ctrl', 'other_process', 'unmeasured_main_update']
            for k, key in enumerate(keys6c):
                v = nums(r[2 + k])[0]
                record(w, key, v[0], v[1], m7['categories_ms'][key])
            ratio = nums(r[7])[0]
            record(w, 'poměr A7/PC', ratio[0], ratio[1], m7['main_update_ms'] / e_pc['main_update_ms'], tol=0.06)

    # ---- Věty a rozsahy v textu (kapitola 3 a 5, sekce 3D/3E/6C)
    ST3D_A7 = [a7_diag[('stress', 'gameplay')][m] for m in STRESS3D]
    ST6_A7 = [a7_diag[('stress', 'gameplay')][m] for m in STRESS3D_6]
    ST3D_PC = [pc_diag[('stress', m)] for m in STRESS3D]
    st_a7_smooth = {m: a7_smooth[('stress', m)] for m in STRESS3D + ['map']}

    def fm(s):
        return ref(M, meas_lines, s)

    def fs(s):
        return ref(S, sum_lines, s)

    # 6C věty
    delta2d = a7_diag[('stress', 'gameplay')]['map']['main_update_ms'] - a7_smooth[('stress', 'map')]['main_update_ms']
    record(fm('zvyšuje na `stress` `main_update` o'), '6C: Δ main 2D stress/map (+2,0)', 2.0, 1, delta2d)
    deltas3d = [a7_diag[('stress', 'gameplay')][m]['main_update_ms'] - a7_smooth[('stress', m)]['main_update_ms'] for m in STRESS3D]
    record_range(fm('zvyšuje na `stress` `main_update` o'), '6C: Δ main 3D stress (+3,8 až +6,0)', 3.8, 6.0, 1, deltas3d)
    record_range(fm('P95 stoupá na'), '6C: P95 diag 3D stress (54,7–61,8)', 54.7, 61.8, 1,
                 [m['p95_ms'] for m in ST3D_A7])
    draw2d3d = [m['categories_ms']['draw_2d'] for m in ST6_A7]
    d2 = [a7_diag[('stress', 'gameplay')][m]['categories_ms']['draw_2d'] for m in ('near', 'driver_fog')]
    record_range(fm('bere **`1,39–1,42'), '6C: 2D _draw ve 3D (near, driver_fog) (1,39–1,42)', 1.39, 1.42, 2, d2,
                 'zdroj: categories_ms.draw_2d, pohledy uvedené v závorce')
    pct2d = [v / ref2 * 100 for v in d2 for ref2 in (a7_diag[('stress', 'gameplay')]['map']['categories_ms']['draw_2d'],
                                                     a7_diag[('stress', 'gameplay')]['crowd_2d']['categories_ms']['draw_2d'])]
    record_range(fm('bere **`1,39–1,42'), '6C: podíl 2D _draw vůči map/crowd_2d (61–68 %)', 61, 68, 0, pct2d,
                 'zdroj: poměr d2 / (map, crowd_2d)')
    tr = [m['probes']['draw:train.gd#Node2D']['exclusive_us_per_frame'] for m in ST6_A7]
    record_range(fm('`draw:train.gd#Node2D` (`_wait_indicator`) `469'), '6C: train.gd#Node2D µs/f, 6 pohledů (469–487)',
                 469, 487, 0, tr, 'zdroj: exclusive_us_per_frame, pohledy near…depot')
    record(fm('`draw:train.gd#Node2D` (`_wait_indicator`) `469'), '6C: train.gd#Node2D driver_fog (350)', 350, 0,
           a7_diag[('stress', 'gameplay')]['driver_fog']['probes']['draw:train.gd#Node2D']['exclusive_us_per_frame'])
    for name, lo, hi, needle in (
            ('draw:rail_feature.crossing', 430, 443, 'draw:rail_feature.crossing` 430'),
            ('draw:smoke.gd', 161, 169, 'draw:smoke.gd` 161'),
            ('draw:vehicle_atlas.Sheet', 113, 128, 'draw:vehicle_atlas.Sheet` 113'),
            ('draw:road_car.gd', 90, 98, 'draw:road_car.gd` 90'),
            ('draw:landscape.gd#TerrainChunk', 52, 63, 'draw:landscape.gd#TerrainChunk` 52'),
            ('draw:cargo.gd', 9, 18, '`9–18 µs/f`'),
            ('landscape.prepare_pending', 398, 543, '`398–543 µs/f`')):
        vals = [m['probes'][name]['exclusive_us_per_frame'] for m in ST6_A7 if name in m['probes']]
        record_range(fm(needle), f'6C: {name} µs/f, 6 pohledů ({lo}–{hi})', lo, hi, 0, vals)
    record(fm('vs `871 µs/f`'), '6C: draw:cargo.gd 2D map, inkluzivní (871)', 871, 0,
           a7_diag[('stress', 'gameplay')]['map']['probes']['draw:cargo.gd']['inclusive_us_per_frame'])
    nearm = a7_diag[('stress', 'gameplay')]['near']['probes']
    for name, doc, dec, needle in (('traffic.advance', 13.0, 1, 'traffic.advance` **13,01'),
                                   ('view.sync', 5.9, 1, 'view.sync` 5,90'),
                                   ('traffic.process', 1.35, 2, 'traffic.process` 1,35'),
                                   ('train.process', 1.21, 2, 'train.process` 1,21'),
                                   ('proc:rail_feature.crossing', 778, 0, 'proc:rail_feature.crossing` 778'),
                                   ('proc:main.gd', 536, 0, 'proc:main.gd` 536')):
        src = nearm[name]['exclusive_us_per_frame']
        if name in ('traffic.advance', 'view.sync', 'traffic.process', 'train.process'):
            src = src / 1000
        record(fm('Top simulace & sync'), f'A7 stress/near {name}', doc, dec, src)
    record_range(fm('Top simulace & sync'), 'A7 road_car.refresh_visual, 7 pohledů (356–424)', 356, 424, 0,
                 [m['probes']['road_car.refresh_visual']['exclusive_us_per_frame'] for m in ST3D_A7
                  if 'road_car.refresh_visual' in m['probes']])
    record(fm('Top simulace & sync'), 'A7 view.payloads (2,84 ms)', 2.84, 2,
           nearm['view.payloads']['exclusive_us_per_frame'] / 1000)
    record(fm('Top simulace & sync'), 'A7 state.read_payloads (1,79 ms)', 1.79, 2,
           nearm['state.read_payloads']['exclusive_us_per_frame'] / 1000)
    pl = a7_diag[('stress', 'gameplay_playground')]
    record(fm('overview_1` `draw:playground.gd'), 'A7 playground overview_1 µs/f (4 544,8)', 4544.8, 1,
           pl['overview_1']['probes']['draw:playground.gd']['exclusive_us_per_frame'])
    record(fm('overview_6` (6 hřišť'), 'A7 playground overview_6 µs/f (25 957,5)', 25957.5, 1,
           pl['overview_6']['probes']['draw:playground.gd']['exclusive_us_per_frame'])
    record(fm('overview_6` (6 hřišť'), 'A7 playground overview_6 main (72,31)', 72.31, 2, pl['overview_6']['main_update_ms'])
    record(fm('overview_6` (6 hřišť'), 'A7 playground overview_6 P95 (87,45)', 87.45, 2, pl['overview_6']['p95_ms'])
    record(fm('overview_6` (6 hřišť'), 'A7 playground overview_1 P95 (63,2)', 63.2, 1, pl['overview_1']['p95_ms'])
    record(fm('overview_6` (6 hřišť'), 'A7 playground overview_6 podíl % (35,9)', 35.9, 1,
           pl['overview_6']['probes']['draw:playground.gd']['exclusive_us_per_frame'] / 1000 / pl['overview_6']['main_update_ms'] * 100,
           tol=0.15)
    bs = a7_diag[('stress', 'gameplay_boat_streams')]
    record(fm('draw:boat.gd` (4×/f)'), 'A7 boat streams_overview µs/f (2 545,9)', 2545.9, 1,
           bs['streams_overview']['probes']['draw:boat.gd']['exclusive_us_per_frame'])
    record(fm('draw:boat.gd` (4×/f)'), 'A7 boat stern_bridge µs/f (2 040,1)', 2040.1, 1,
           bs['stern_bridge']['probes']['draw:boat.gd']['exclusive_us_per_frame'])
    record(fm('draw:boat.gd` (4×/f)'), 'A7 boat proc streams_overview (1 728,5)', 1728.5, 1,
           bs['streams_overview']['probes']['proc:boat.gd']['exclusive_us_per_frame'])
    record(fm('draw:boat.gd` (4×/f)'), 'A7 boat proc stern_bridge (1 458,6)', 1458.6, 1,
           bs['stern_bridge']['probes']['proc:boat.gd']['exclusive_us_per_frame'])

    # 3D/3E/6C text o PC specializovaných scénách
    pspl = pc_spec['playground_stress']
    record(fm('`gameplay_playground` (`stress`, `12 s`)'), 'PC playground overview_1 µs/f (1 353,9)', 1353.9, 1,
           pspl['overview_1']['probes']['draw:playground.gd']['exclusive_us_per_frame'])
    record(fm('`gameplay_playground` (`stress`, `12 s`)'), 'PC playground overview_6 µs/f (7 103,8)', 7103.8, 1,
           pspl['overview_6']['probes']['draw:playground.gd']['exclusive_us_per_frame'])
    record(fm('`gameplay_playground` (`stress`, `12 s`)'), 'PC playground map_6 µs/f (7 958,1)', 7958.1, 1,
           pspl['map_6']['probes']['draw:playground.gd']['exclusive_us_per_frame'])
    pbs = pc_spec['boat_streams']
    record(fm('gameplay_boat_streams` (`8 s`'), 'PC boat streams_overview µs/f (393,9)', 393.9, 1,
           pbs['streams_overview']['probes']['draw:boat.gd']['exclusive_us_per_frame'])
    record(fm('gameplay_boat_streams` (`8 s`'), 'PC boat stern_bridge µs/f (484,6)', 484.6, 1,
           pbs['stern_bridge']['probes']['draw:boat.gd']['exclusive_us_per_frame'])

    # kapitola 3 a 5 (maintenance-vi.md)
    p95_reg = [pc_smooth[('regular', m)]['p95_ms'] for m in
               ['map', 'crowd_2d', 'near', 'cab', 'driver', 'crowd', 'parking', 'depot', 'driver_fog']]
    p95_st = [pc_smooth[('stress', m)]['p95_ms'] for m in
              ['map', 'crowd_2d', 'near', 'cab', 'driver', 'crowd', 'parking', 'depot', 'driver_fog']]
    record_range(fs('P95 všude pod limitem'), 'K3 PC P95 regular (4,8–7,1)', 4.8, 7.1, 1, p95_reg)
    record_range(fs('P95 všude pod limitem'), 'K3 PC P95 stress (9,7–14,5)', 9.7, 14.5, 1, p95_st)
    cold_sm = [pc_sw['regular']['cold_2d_to_3d']['set_mode_ms'], pc_sw['stress']['cold_2d_to_3d']['set_mode_ms']]
    record_range(fs('Přepnutí: studený vstup'), 'K3 PC studený set_mode (363–394)', 363, 394, 0, cold_sm)
    post_stress_build = [p['transition_2d_to_3d_cold']['build_ms'] for p in pc['post3d_diag'] if p['fixture'] == 'stress']
    record_range(fs('Přepnutí: studený vstup'), 'K3 post3d studený build stress (494–497)', 494, 497, 0,
                 post_stress_build)
    warm_sm = [x['set_mode_ms'] for w in ('regular', 'stress') for x in pc_sw[w]['warm_2d_to_3d']]
    record_range(fs('teplý 5–7 ms'), 'K3 PC teplý set_mode (5–7)', 5, 7, 0, warm_sm)
    record(fs('Galaxy Tab A7:**'), 'K3 A7 regular P95 max (33,9)', 33.9, 1,
           max(a7_smooth[('regular', m)]['p95_ms'] for m in STRESS3D + ['map', 'crowd_2d']))
    st3d_a7 = [a7_smooth[('stress', m)] for m in STRESS3D]
    record_range(fs('Galaxy Tab A7:**'), 'K3 A7 stress 3D P95 (41,0–52,0)', 41.0, 52.0, 1, [x['p95_ms'] for x in st3d_a7])
    record_range(fs('Galaxy Tab A7:**'), 'K3 A7 stress 3D P50 (31,8–35,8)', 31.8, 35.8, 1, [x['p50_ms'] for x in st3d_a7])
    record_range(fs('Galaxy Tab A7:**'), 'K3 A7 stress 3D main (28–30)', 28, 30, 0, [x['main_update_ms'] for x in st3d_a7])
    record_range(fs('Galaxy Tab A7:**'), 'K3 A7 stress 3D render (3,9–5,3)', 3.9, 5.3, 1,
                 [x['render_phase_ms'] for x in st3d_a7])
    cold_a7 = [a7_sw[f'a7_switch_{w}_r1']['cold_2d_to_3d'][k] for w in ('regular', 'stress')
               for k in ('build_ms', 'set_mode_ms', 'first_frame_ms')]
    record_range(fs('Studený vstup do 3D 1,6'), 'K3 A7 studený vstup (1,6–1,8 s)', 1.6, 1.8, 1,
                 [v / 1000 for v in cold_a7])
    st_3to2 = [x['set_mode_ms'] for w in ('regular', 'stress') for x in a7_sw[f'a7_switch_{w}_r1']['warm_3d_to_2d'][1:]]
    record_range(fs('ustálené přepnutí 3D→2D'), 'K3 A7 ustálené 3D→2D set_mode (7,6–11,7)', 7.6, 11.7, 1, st_3to2)
    st_2to3 = [x['set_mode_ms'] for w in ('regular', 'stress') for x in a7_sw[f'a7_switch_{w}_r1']['warm_2d_to_3d'][1:]]
    record_range(fs('ustálené přepnutí 3D→2D'), 'K3 A7 ustálené 2D→3D set_mode (17,6–22,6)', 17.6, 22.6, 1, st_2to3)
    record(fs('2D→3D 17,6–22,6'), 'K3 A7 první teplé 2D→3D set_mode (108)', 108, 0,
           a7_sw['a7_switch_stress_r1']['warm_2d_to_3d'][0]['set_mode_ms'])
    near_rows = a7_diag[('stress', 'gameplay')]['near']
    record(fs('Rozpad `main_update` na A7'), 'K3 A7 near simulace (16,7)', 16.7, 1, near_rows['categories_ms']['sim_traffic_train'])
    record(fs('Rozpad `main_update` na A7'), 'K3 A7 near 3D sync (11,9)', 11.9, 1, near_rows['categories_ms']['view3d_sync_ctrl'])
    record(fs('Rozpad `main_update` na A7'), 'K3 A7 near 2D draw (1,4)', 1.4, 1, near_rows['categories_ms']['draw_2d'])
    record(fs('Rozpad `main_update` na A7'), 'K3 A7 near ostatní (2,1)', 2.1, 1, near_rows['categories_ms']['other_process'])
    record(fs('Rozpad `main_update` na A7'), 'K3 A7 near zbytek (1,5)', 1.5, 1, near_rows['categories_ms']['unmeasured_main_update'])
    record(fs('Rozpad `main_update` na A7'), 'K3 A7 near součet main (33,6)', 33.6, 1, near_rows['main_update_ms'])
    record_range(fs('Platí pro průměrný snímek'), 'K3 A7 režie sond 3D (3,8–6,0)', 3.8, 6.0, 1, deltas3d)
    pos_on = [v['diag_on_main_ms'] - v['diag_off_main_ms'] for v in pc_instr.values()]
    pos_on = [v for v in pos_on if v > 0]
    record_range(fs('zvedají main_update'),
                 'K3 PC režie sond zapnutá (0,4–1,8)', 0.4, 1.8, 1, pos_on)
    record_range(fs('Přepnutí: studený vstup'), 'K3 PC 1. odchod 3D→2D cab picker, ms (8–23)', 8, 23, 0,
                 [p2['transition_3d_to_2d']['probes']['view3d.refresh_cab_picker']['exclusive_ms']
                  for p2 in pc['post3d_diag']])
    record_range(fs('Přepnutí: studený vstup'), 'K3 A7 1. odchod 3D→2D set_mode, ms (12–48)', 12, 48, 0,
                 [a7_sw[f'a7_switch_{w}_r1']['warm_3d_to_2d'][0]['set_mode_ms'] for w in ('regular', 'stress')])
    record_range(fs('Přepnutí: studený vstup'), 'K3 PC ustálené 3D→2D set_mode, ms (2–3)', 2, 3, 0,
                 [x['set_mode_ms'] for w in ('regular', 'stress') for x in pc_sw[w]['warm_3d_to_2d'][1:]])

    # kapitola 5 (maintenance-vi.md) — řádky 1–9 a odhad
    pc_pl1 = pspl['overview_1']['probes']['draw:playground.gd']['exclusive_us_per_frame'] / 1000
    record(fs('| 1 | `Playground._draw`'), 'K5 PC playground 1 hřiště (1,35)', 1.35, 2, pc_pl1)
    record_range(fs('| 1 | `Playground._draw`'), 'K5 PC playground 6 hřišť (7,1–8,0)', 7.1, 8.0, 1,
                 [pspl['overview_6']['probes']['draw:playground.gd']['exclusive_us_per_frame'] / 1000,
                  pspl['map_6']['probes']['draw:playground.gd']['exclusive_us_per_frame'] / 1000])
    record(fs('| 1 | `Playground._draw`'), 'K5 A7 playground 1 hřiště (4,5)', 4.5, 1,
           pl['overview_1']['probes']['draw:playground.gd']['exclusive_us_per_frame'] / 1000)
    record(fs('| 1 | `Playground._draw`'), 'K5 A7 playground 6 hřišť (26)', 26, 0,
           pl['overview_6']['probes']['draw:playground.gd']['exclusive_us_per_frame'] / 1000)
    record_range(fs('| 2 | `Boat._draw`'), 'K5 PC boat (0,39–0,48)', 0.39, 0.48, 2,
                 [pbs['streams_overview']['probes']['draw:boat.gd']['exclusive_us_per_frame'] / 1000,
                  pbs['stern_bridge']['probes']['draw:boat.gd']['exclusive_us_per_frame'] / 1000])
    record_range(fs('| 2 | `Boat._draw`'), 'K5 A7 boat (2,0–2,5)', 2.0, 2.5, 1,
                 [bs['streams_overview']['probes']['draw:boat.gd']['exclusive_us_per_frame'] / 1000,
                  bs['stern_bridge']['probes']['draw:boat.gd']['exclusive_us_per_frame'] / 1000])
    rail_stress = [pc_diag[('stress', m)]['probes']['draw:rail_feature.gd']['exclusive_us_per_frame'] for m in
                   ['map', 'crowd_2d', 'near', 'cab', 'driver', 'crowd', 'parking', 'depot', 'driver_fog']]
    record_range(fs('| 3 | `RailFeature._draw`'), 'K5 PC přejezdy (0,40–0,44), stress bez driver_fog', 0.40, 0.44, 2,
                 [v / 1000 for v in rail_stress[:-1]], 'horní 0,47 v dokumentu je varianta B (3E), mimo tuto množinu')
    record_range(fs('| 3 | `RailFeature._draw`'), 'K5 A7 přejezdy (0,43–0,56)', 0.43, 0.56, 2,
                 [m['probes']['draw:rail_feature.crossing']['exclusive_us_per_frame'] / 1000 for m in ST3D_A7])
    wait_stress = [pc_diag[('stress', m)]['probes']['draw:train.gd#Node2D']['exclusive_us_per_frame'] for m in
                   ['map', 'crowd_2d', 'near', 'cab', 'driver', 'crowd', 'parking', 'depot', 'driver_fog']]
    record_range(fs('| 4 | `Train._wait_indicator`'), 'K5 PC wait-indicator (0,05–0,19)', 0.05, 0.19, 2,
                 [v / 1000 for v in wait_stress])
    record_range(fs('| 4 | `Train._wait_indicator`'), 'K5 A7 wait-indicator (0,35–0,49)', 0.35, 0.49, 2,
                 [m['probes']['draw:train.gd#Node2D']['exclusive_us_per_frame'] / 1000 for m in ST3D_A7])
    record_range(fs('| 5 | `Smoke`'), 'K5 A7 smoke _draw (0,16–0,26)', 0.16, 0.26, 2,
                 [m['probes']['draw:smoke.gd']['exclusive_us_per_frame'] / 1000 for m in ST3D_A7])
    cand_prep = [c['probes']['landscape.prepare_pending']['exclusive_us_per_frame'] / 1000
                 for c in pc['candidate_subsplits']]
    record_range(fs('| 7 | `Landscape._prepare_pending`'), 'K5 PC prepare_pending (0,003–0,004)', 0.003, 0.004, 3, cand_prep,
                 'kandidátní sub-split (baseline); 2,71–3,81 µs')
    # 3E: kandidátní sub-split (baseline) — přejezdy a prepare_pending
    cr = {(c['fixture'], c['mode']): [] for c in pc['candidate_subsplits']}
    for c in pc['candidate_subsplits']:
        cr[(c['fixture'], c['mode'])].append(c['probes']['draw:rail_feature.crossing']['exclusive_us_per_frame'])
    for key, lo, hi, needle in ((('regular', 'near'), 144.9, 207.0, '`144,9–207,0`'),
                                (('regular', 'driver_fog'), 51.1, 69.3, '`51,1–69,3`'),
                                (('stress', 'near'), 342.4, 357.0, '`342,4–357,0`'),
                                (('stress', 'driver_fog'), 140.7, 154.8, '`140,7–154,8`')):
        record_range(fs('| **`RailFeature._draw`'), f'3E přejezdy crossing {key[0]}/{key[1]}', lo, hi, 1,
                     cr[key], 'kandidátní sub-split (baseline)')
    record_range(fs('| 7 | `Landscape._prepare_pending`'), 'K5 A7 prepare_pending (0,40–0,54)', 0.40, 0.54, 2,
                 [m['probes']['landscape.prepare_pending']['exclusive_us_per_frame'] / 1000 for m in ST6_A7])
    record_range(fs('| 9 | `RoadCar._process`'), 'K5 PC RoadCar._process stress (0,045)', 0.045, 0.047, 3,
                 [44.8 / 1000, 46.6 / 1000])
    record(fs('| 9 | `RoadCar._process`'), 'K5 A7 proc:road_car.gd (~0,25)', 0.25, 2,
           near_rows['probes']['proc:road_car.gd']['exclusive_us_per_frame'] / 1000, tol=0.01)


def main(argv):
    args = [a for a in argv[1:] if not a.startswith('--')]
    quiet = '--quiet' in argv
    root = Path(args[0]).resolve() if args else Path(__file__).resolve().parent.parent
    try:
        run(root)
    except (OSError, KeyError, IndexError, StopIteration, ValueError) as e:
        print(f'Chyba: {type(e).__name__}: {e}', file=sys.stderr)
        return 2
    bad = [x for x in RESULTS if x[4] != 'OK']
    print(f'Kořen: {root}')
    print(f'Kontrol: {len(RESULTS)}, shod: {len(RESULTS) - len(bad)}, neshod nebo chybějících zdrojů: {len(bad)}')
    print()
    for where, label, doc, src, status, note in RESULTS:
        if quiet and status == 'OK':
            continue
        print(f'{status:12} {where} | {label} | dokument={doc} zdroj={src}' + (f' | {note}' if note else ''))
    return 1 if bad else 0


if __name__ == '__main__':
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8')
    sys.exit(main(sys.argv))
