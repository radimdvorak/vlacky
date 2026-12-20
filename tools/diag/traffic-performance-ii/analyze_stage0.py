"""Stage 0 analysis: A (474de118) vs B (ebd32991) on the Galaxy Tab A7.

Usage: python -I analyze_stage0.py <runs-dir> <out.json>
Protocol 1 runs (s0p1-*) come from the tl_a7_bench harness (result.json, frame_ms per segment);
protocol 2 runs (s0p2-*) come from hitch_gameplay (hitch_gameplay-hitch-cab.json, frame_times).
Percentiles are nearest rank, like the harness (sorted[ceil(n * p) - 1]).
"""
import json
import math
import os
import sys


def pct(sorted_values, p):
    return sorted_values[math.ceil(len(sorted_values) * p) - 1]


def stats(times, threshold=40.0):
    s = sorted(times)
    n = len(s)
    return {
        "frames": n,
        "mean_ms": round(sum(s) / n, 2),
        "p50_ms": round(pct(s, 0.50), 2),
        "p95_ms": round(pct(s, 0.95), 2),
        "p99_ms": round(pct(s, 0.99), 2),
        "max_ms": round(s[-1], 2),
        "over_40_share": round(sum(1 for v in s if v > threshold) / n, 4),
    }


def load(path, bom=False):
    with open(path, encoding="utf-8-sig" if bom else "utf-8") as handle:
        return json.load(handle)


def main(runs, out):
    rows = []
    for name in sorted(os.listdir(runs)):
        folder = os.path.join(runs, name)
        if not os.path.exists(os.path.join(folder, "done.json")):
            continue
        identity = load(os.path.join(folder, "identity.json"), True)
        row = {"run": name, "side": identity["side"], "apk_sha256": identity["installed_apk_sha256"], "apk_match": identity["match"]}
        before = open(os.path.join(folder, "device-before.txt"), encoding="utf-8-sig").read()
        after = open(os.path.join(folder, "device-after.txt"), encoding="utf-8-sig").read()
        row["battery_temp_before_after"] = [int(line.split(":")[1]) for text in (before, after) for line in text.splitlines() if "temperature" in line]
        if name.startswith("s0p1"):
            result = load(os.path.join(folder, "result.json"))
            segment = result["segments"][0]
            row.update({"protocol": 1, "view": segment["view"], "viewport_3d": segment["viewport_3d"], "guard_max": segment["guard_max"], "shadows": segment["shadows"], "lod_on": segment["lod_on"]})
            row.update(stats(segment["frame_ms"]))
            row.update({"vehicles": segment["vehicles"], "vehicles_moving": segment["vehicles_moving"], "road_distance": segment["vehicle_distance"], "train_distance": segment["train_distance"],
                        "signal_changes": segment["signal_changes"], "ped_changes": segment["ped_changes"], "collisions": segment["collisions"], "draw_calls_mean": segment["draw_calls_mean"], "walkers": segment["walkers"], "walker_distance": segment["walker_distance"]})
        elif name.startswith("s0p2"):
            hitch_file = next(f for f in os.listdir(folder) if "hitch" in f and f.endswith(".json"))
            hitch = load(os.path.join(folder, hitch_file))
            times = hitch["frame_times"]
            ends = hitch["frame_ends"]
            row.update({"protocol": 2, "view": hitch["scenario"], "viewport_3d_final": hitch["viewport_3d"], "guard_level_final": hitch["guard_level"], "no_probes": hitch["hitch_no_probes"]})
            row.update(stats(times))
            settled = [t for t, e in zip(times, ends) if e >= 15.0]
            row["settled_from_15s"] = stats(settled)
            row.update({"road_distance": round(hitch["car_distance_world"], 1), "train_distance": round(hitch["train_distance_world"], 1)})
        rows.append(row)
    with open(out, "w", encoding="utf-8", newline="\n") as handle:
        json.dump(rows, handle, indent=1)
    for row in rows:
        extra = ""
        if row["protocol"] == 1:
            extra = "moving %d/%d road %.0f train %.0f signals %d ped %d" % (row["vehicles_moving"], row["vehicles"], row["road_distance"], row["train_distance"], row["signal_changes"], row["ped_changes"])
        else:
            extra = "road %.0f train %.0f settled P95 %.2f" % (row["road_distance"], row["train_distance"], row["settled_from_15s"]["p95_ms"])
        print("%-22s %s n=%4d mean %.2f p50 %.2f p95 %.2f p99 %.2f max %.1f >40 %.1f%%  %s" % (row["run"], row["side"], row["frames"], row["mean_ms"], row["p50_ms"], row["p95_ms"], row["p99_ms"], row["max_ms"], row["over_40_share"] * 100, extra))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
