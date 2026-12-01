#!/usr/bin/env python3
"""Summary of a railside_cost or railside_zoom run from tools/experiment-3d-android.ps1.

  python tools/railside_summary.py <results.json> <railside_cost.log | railside_zoom.log> [...]

Several run directories can be given as pairs; every case is averaged over all rounds (the
profiles run each variant twice, the second time in the opposite order). Variants: s0 = the
current look, sB = style B, sBL = B-lite. Prints mean, P95, P99, max, draw calls, primitives,
decoration count and the world rebuild time per view and variant.
"""
import collections
import json
import re
import sys


def load(results_path, log_path):
    data = json.load(open(results_path, encoding="utf-8-sig"))
    results = data["results"] if isinstance(data, dict) else data[0]["results"]
    log = open(log_path, encoding="utf-8", errors="ignore").read()
    extra = {}
    for line in re.findall(r"RAILSIDE_CASE (\{.*?\})\s*$", log, re.M):
        item = json.loads(line)
        extra[item["mode"]] = item
    return results, extra


def main(paths):
    groups = collections.defaultdict(list)
    for i in range(0, len(paths), 2):
        results, extra = load(paths[i], paths[i + 1])
        for r in results:
            parts = r["mode"].split("_")
            groups[("_".join(parts[1:-1]), parts[0])].append((r, extra.get(r["mode"], {})))
    order = {"s0": 0, "sB": 1, "sBL": 2}
    print("view, variant: mean / P95 / P99 / max (ms), draw calls, primitives, items, rebuild ms, long >33.3 / >40 / >50, runs")
    for key in sorted(groups, key=lambda k: (k[0], order.get(k[1], 9))):
        cases = groups[key]
        avg = lambda name, source=0: sum((c[source].get(name, 0) or 0) for c in cases) / len(cases)
        print("%s %s: %.2f / %.1f / %.1f / %.0f, %.0f, %.0f, %.0f, %.0f, %.0f / %.0f / %.0f, %d, mean per run %s" % (
            key[0], key[1], avg("mean_ms"), avg("p95_ms"), avg("p99_ms"), avg("max_ms"),
            avg("draw_calls_mean"), avg("primitives_mean"), avg("items", 1), avg("rebuild_ms", 1),
            avg("long_33", 1), avg("long_40", 1), avg("long_50", 1), len(cases),
            [round(c[0]["mean_ms"], 2) for c in cases]))


if __name__ == "__main__":
    if len(sys.argv) < 3 or len(sys.argv) % 2 == 0:
        sys.exit(__doc__)
    main(sys.argv[1:])
