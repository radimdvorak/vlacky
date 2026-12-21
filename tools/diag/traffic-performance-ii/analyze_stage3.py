"""Stage 3 analysis: A (0f0f6d6b) vs B (new HEAD) on the Galaxy Tab A7, protocol 1 (tl-style harness).

Usage: python -I analyze_stage3.py <runs-dir> <out.json> [prefix, default s3-]
Reads every finished run whose folder starts with the prefix (s3-: stage 3; s5-: review round 3 re-run) (result.json, identity.json, device-before/after.txt).
Percentiles are nearest rank like the harness (sorted[ceil(n * p) - 1]).
"""
import json
import math
import os
import sys


def pct(s, p):
    return s[math.ceil(len(s) * p) - 1]


def stats(times, limit=40.0):
    s = sorted(times)
    n = len(s)
    return {"frames": n, "mean_ms": round(sum(s) / n, 2), "p50_ms": round(pct(s, 0.50), 2), "p95_ms": round(pct(s, 0.95), 2), "p99_ms": round(pct(s, 0.99), 2),
            "max_ms": round(s[-1], 2), "over_40_share": round(sum(1 for v in s if v > limit) / n, 4)}


def load(path):
    with open(path, encoding="utf-8-sig") as handle:
        return json.load(handle)


def temps(path):
    text = open(path, encoding="utf-8-sig").read()
    return [int(line.split(":")[1]) / 10.0 for line in text.splitlines() if "temperature" in line]


def main(runs, out, prefix="s3-"):
    rows = []
    for name in sorted(os.listdir(runs)):
        folder = os.path.join(runs, name)
        if not name.startswith(prefix) or not os.path.exists(os.path.join(folder, "done.json")):
            continue
        identity = load(os.path.join(folder, "identity.json"))
        segment = load(os.path.join(folder, "result.json"))["segments"][0]
        row = {"run": name, "side": identity["side"], "view": segment["view"], "scenario": segment["scenario"], "started": identity["started"], "finished": identity["finished"],
               "apk_sha256": identity["installed_apk_sha256"], "apk_match": identity["match"],
               "battery_temp_c_before_after": temps(os.path.join(folder, "device-before.txt")) + temps(os.path.join(folder, "device-after.txt")),
               "viewport_3d": segment["viewport_3d"], "guard_max": segment["guard_max"]}
        row.update(stats(segment["frame_ms"]))
        row.update({"vehicles": segment["vehicles"], "vehicles_moving": segment["vehicles_moving"], "road_distance": segment["vehicle_distance"],
                    "train_distance": segment["train_distance"], "signal_changes": segment["signal_changes"], "ped_changes": segment["ped_changes"]})
        rows.append(row)
    groups = {}
    for row in rows:
        groups.setdefault((row["scenario"], row["view"], row["side"]), []).append(row)
    pairs = {}
    for (scenario, view, side), items in groups.items():
        pairs.setdefault(f"{scenario}/{view}", {})[side] = {key: round(sum(r[key] for r in items) / len(items), 2) for key in ("mean_ms", "p50_ms", "p95_ms", "p99_ms", "max_ms")} | {"over_40_share": round(sum(r["over_40_share"] for r in items) / len(items), 4), "runs": [r["run"] for r in items], "p95_each": [r["p95_ms"] for r in items]}
    with open(out, "w", encoding="utf-8") as handle:
        json.dump({"runs": rows, "pairs": pairs}, handle, indent=1)
    for row in rows:
        print(row["run"], row["side"], row["scenario"], row["view"], "mean", row["mean_ms"], "p50", row["p50_ms"], "p95", row["p95_ms"], "p99", row["p99_ms"], "max", row["max_ms"], "over40", row["over_40_share"],
              "moving", row["vehicles_moving"], "/", row["vehicles"], "road", row["road_distance"], "train", row["train_distance"], "sig", row["signal_changes"], "apk", row["apk_match"], "temp", row["battery_temp_c_before_after"], row["started"])
    for key, value in pairs.items():
        print(key, json.dumps(value))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], *(sys.argv[3:4]))
