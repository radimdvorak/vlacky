"""Stage 1 analysis of a traffic_ii_bench result (PC or A7).

Usage: python -I analyze_stage1.py <result.json> <label> [<out.json>]
Reads segments with instr off/count/timed. Per instr level: whole-frame stats, passes per frame,
frame time conditional on passes (and on the previous frame), traffic cost per frame, class table
(from `count` segments, one timer per car step) and scope table (from `timed` segments, inclusive).
"""
import json
import math
import sys
from collections import Counter


def pct(values, p):
    s = sorted(values)
    return s[math.ceil(len(s) * p) - 1]


def stats(values):
    if not values:
        return None
    return {"n": len(values), "mean": round(sum(values) / len(values), 2), "p50": round(pct(values, 0.5), 2), "p95": round(pct(values, 0.95), 2), "p99": round(pct(values, 0.99), 2), "max": round(max(values), 2),
            "over_40": round(sum(1 for v in values if v > 40.0) / len(values), 4)}


def merge_counts(dst, src):
    for key, value in src.items():
        if isinstance(value, dict):
            merge_counts(dst.setdefault(key, {}), value)
        elif isinstance(value, (int, float)):
            dst[key] = dst.get(key, 0) + value


def analyse(path, label):
    data = json.load(open(path))
    segments = [s for s in data["segments"] if s.get("kind") != "calibrate" and "frame_ms" in s]
    out = {"label": label, "calibration": next((s["calibration"] for s in data["segments"] if s.get("kind") == "calibrate"), None), "levels": {}}
    merged = {}
    for seg in segments:
        level = seg["instr"]
        frame_ms = seg["frame_ms"]
        entry = out["levels"].setdefault(level, {"segments": [], "frame_ms": [], "passes": [], "traffic_us": [], "delta_us": [], "prev_ms": [], "scope_total": {}, "frames": 0})
        entry["segments"].append({"p95": round(seg["p95_ms"], 2), "mean": round(seg["mean_ms"], 2), "frames": seg["frames"], "vehicles_moving": seg["vehicles_moving"], "vehicles": seg["vehicles"], "road_distance": seg["vehicle_distance"],
                                  "train_distance": seg["train_distance"], "signal_changes": seg["signal_changes"], "viewport_3d": seg["viewport_3d"], "shadows": seg["shadows"], "guard_max": seg["guard_max"]})
        entry["frame_ms"] += frame_ms
        entry["frames"] += len(frame_ms)
        if "instrument" in seg:
            inst = seg["instrument"]
            ids = {fid: k for k, fid in enumerate(inst["frames"]["ids"])}
            for i, fid in enumerate(seg["series"]["frame_id"]):
                k = ids.get(fid)
                if k is None:
                    continue
                entry["passes"].append(inst["frames"]["passes"][k])
                entry["traffic_us"].append(inst["frames"]["us"][k])
                entry["delta_us"].append(inst["frames"]["delta_us"][k])
                entry["prev_ms"].append(frame_ms[i - 1] if i > 0 else None)
                entry.setdefault("cond", []).append((inst["frames"]["passes"][k], frame_ms[i]))
            slim = {k: v for k, v in inst.items() if k != "frames"}
            slim["n_frames"] = len(inst["frames"]["ids"])
            merge_counts(merged.setdefault(level, {}), {k: v for k, v in slim.items() if k in ("scopes", "classes", "candidate_sizes", "holds", "allocs", "stats")})
            merged[level]["candidate_sum"] = merged[level].get("candidate_sum", 0) + slim["candidate_sum"]
            merged[level]["n_frames"] = merged[level].get("n_frames", 0) + slim["n_frames"]
    for level, entry in out["levels"].items():
        entry["whole_frame"] = stats(entry["frame_ms"])
        if entry["passes"]:
            n = len(entry["passes"])
            entry["passes_distribution"] = {str(k): v for k, v in sorted(Counter(entry["passes"]).items())}
            entry["traffic_ms_per_frame"] = stats([u / 1000.0 for u in entry["traffic_us"]])
            cond = {}
            for passes, ms in entry["cond"]:
                cond.setdefault(passes, []).append(ms)
            entry["frame_ms_by_passes"] = {str(k): stats(v) for k, v in sorted(cond.items())}
            prev = {"<=16.7": [], "16.7-25": [], "25-50": [], ">50": []}
            for passes, previous in zip(entry["passes"], entry["prev_ms"]):
                if previous is None:
                    continue
                prev["<=16.7" if previous <= 16.7 else "16.7-25" if previous <= 25 else "25-50" if previous <= 50 else ">50"].append(passes)
            entry["passes_by_previous_frame_ms"] = {k: {"frames": len(v), "two_or_more_passes": sum(1 for p in v if p >= 2)} for k, v in prev.items()}
            deltas = [d / 1000.0 for d in entry["delta_us"]]
            entry["delta_ms_buckets"] = {"<=16.7 (1 pass)": sum(1 for d in deltas if d <= 16.7), "16.7-25 (2 passes)": sum(1 for d in deltas if 16.7 < d <= 25.0), "25-50 (1 pass)": sum(1 for d in deltas if 25.0 < d <= 50.0), "50-66.7 (2 passes)": sum(1 for d in deltas if 50.0 < d <= 66.7), ">66.7 (capped, 2 passes)": sum(1 for d in deltas if d > 66.7)}
        for key in ("frame_ms", "passes", "traffic_us", "delta_us", "prev_ms", "cond"):
            entry.pop(key, None)
    for level, m in merged.items():
        frames = m["n_frames"]
        tables = {"frames": frames}
        if level == "timed":
            rows = []
            for name, v in m["scopes"].items():
                rows.append({"scope": name, "calls_per_frame": round(v["calls"] / frames, 2), "ms_per_frame": round(v["us"] / frames / 1000.0, 4), "us_per_call": round(v["us"] / max(v["calls"], 1), 3)})
            tables["scopes"] = sorted(rows, key=lambda r: -r["ms_per_frame"])
        steps = sum(v["steps"] for v in m["classes"].values()) or 1
        tables["classes"] = sorted(({"class": name, "steps_per_frame": round(v["steps"] / frames, 3), "share": round(v["steps"] / steps, 4), "ms_per_frame": round(v["us"] / frames / 1000.0, 4), "us_per_step": round(v["us"] / max(v["steps"], 1), 2),
                                     "speed_steady_share": round(v["steady_speed"] / max(v["steps"], 1), 3), "far_from_junction_share": round(v["far_from_junction"] / max(v["steps"], 1), 3)} for name, v in m["classes"].items()), key=lambda r: -r["ms_per_frame"])
        queries = max(m["scopes"].get("_clear_cars_grid", {}).get("calls", 0), 1)
        tables["candidate_sets"] = {"queries_per_frame": round(queries / frames, 2), "mean_size": round(m["candidate_sum"] / queries, 2), "histogram": m["candidate_sizes"]}
        tables["holds_per_frame"] = {k: round(v / frames, 3) for k, v in m["holds"].items()}
        tables["allocs_per_frame"] = {k: round(v / frames, 2) for k, v in m["allocs"].items()}
        tables["stats_per_frame"] = {k: round(v / frames, 2) for k, v in m["stats"].items()}
        out["levels"][level]["tables"] = tables
    return out


def show(out):
    print("==", out["label"], "calibration", out["calibration"])
    for level, e in out["levels"].items():
        print(level, "whole", e["whole_frame"], "segments", [(s["mean"], s["p95"]) for s in e["segments"]])
        if "passes_distribution" in e:
            print("  passes", e["passes_distribution"], "delta", e["delta_ms_buckets"])
            print("  frame_ms by passes", {k: (v["n"], v["mean"], v["p95"]) for k, v in e["frame_ms_by_passes"].items()})
            print("  traffic ms/frame", e["traffic_ms_per_frame"])
        t = e.get("tables")
        if t and "scopes" in t:
            for r in t["scopes"][:14]:
                print("   %-26s %7.2f calls/f %8.4f ms/f %7.3f us/call" % (r["scope"], r["calls_per_frame"], r["ms_per_frame"], r["us_per_call"]))
        if t:
            for r in t["classes"]:
                print("   %-40s %6.3f steps/f %5.1f%% %8.4f ms/f %7.2f us/step steady %.2f" % (r["class"], r["steps_per_frame"], r["share"] * 100, r["ms_per_frame"], r["us_per_step"], r["speed_steady_share"]))
            print("   cand", t["candidate_sets"]["mean_size"], "queries/f", t["candidate_sets"]["queries_per_frame"], "allocs/f", t["allocs_per_frame"])


if __name__ == "__main__":
    result = analyse(sys.argv[1], sys.argv[2])
    show(result)
    if len(sys.argv) > 3:
        json.dump(result, open(sys.argv[3], "w", encoding="utf-8", newline="\n"), indent=1)
