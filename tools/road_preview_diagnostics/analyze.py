import json, os, sys

d = sys.argv[1]
res_path = os.path.join(d, "results.json")
prof_path = os.path.join(d, "profile.json")
if os.path.exists(res_path):
    res = json.load(open(res_path, encoding="utf-8-sig"))
    print("=== BENCH (15) ===")
    for r in res:
        print(f"{r['case']:12} r{r['repeat']} aid={r['aided_samples']:3} in_p95={r['input_ms_p95']:6.2f} f_p95={r['frame_ms_p95']:6.2f} held_p95={r['held_frame_ms_p95']:6.2f} max={r['frame_ms_max']:6.2f} probe={r['probe_car_movement']:6.1f} tr={r['train_movement']:6.1f}")

prof = json.load(open(prof_path, encoding="utf-8-sig"))
hdrs, slots, metas = {}, {}, {}
for p in prof:
    k = p.get("kind")
    key = (p["case"], p["repeat"], p.get("group"))
    if k == "meta":
        metas[(p["case"], p["repeat"])] = p
    elif k == "group_hdr":
        hdrs[key] = p
    elif k == "group_slots":
        slots.setdefault(key, {}).update(p["slots"])

print("\n=== META ===")
for (c, rep), m in metas.items():
    print(f"{c:20} r{rep} valid={m['valid_true']}/{m['valid_false']} curves={m['curves_max']} segs={m['segments_max']} pts={m['road_points_max']} f_mean={m['frame_ms_mean']:.2f} h_mean={m['held_ms_mean']:.2f} dc={m['draw_calls_mean']}/{m['draw_calls_max']} before_pre={m['roads_draw_before_pre']}/{m['roads_draw_in_render']}")

print("\n=== GROUP HEADERS + TOP SLOTS ===")
for (c, rep, g), h in hdrs.items():
    if c in ("road_off", "road_grid") and rep != 1 and g != "drag":
        continue
    print(f"{c:20} r{rep} {g:6} n={h['n']:3} f_mean={h['frame_mean']:6.2f} f_p95={h['frame_p95']:6.2f} in_mean={h['input_mean']:6.2f} in_p95={h['input_p95']:6.2f} wait={h['wait_pre_mean']:6.2f} ren={h['render_mean']:5.2f} ren_p95={h['render_p95']:5.2f}")
    if g == "drag" and (rep == 1 or c.startswith("open_") or c.startswith("ab_")):
        sl = slots.get((c, rep, g), {})
        top = sorted(sl.items(), key=lambda kv: -kv[1]["mean"])[:16]
        print("   top:", ", ".join(f"{k}={v['mean']:.2f}/{v['p95']:.2f}(max {v['max']:.1f},c={v['calls']})" for k, v in top))
    elif g in ("idle", "cancel") and (rep == 1 or c.startswith("ab_pure")):
        sl = slots.get((c, rep, g), {})
        top = sorted(sl.items(), key=lambda kv: -kv[1]["mean"])[:10]
        print("   top:", ", ".join(f"{k}={v['mean']:.2f}/{v['p95']:.2f}(c={v['calls']})" for k, v in top))
