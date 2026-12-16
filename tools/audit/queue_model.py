#!/usr/bin/env python3
"""Test-suite queue model with LPT ordering.

Input is a results JSON with suite durations:
  - tests/run.ps1 results.json (root "Suites" with Name/Seconds and optional Order/LaunchOrder), or
  - tools/measure-test-profiles.ps1 output (root "Runs"; select with --run <Label>).
The runner assigns the next suite in order to the earliest free worker (ties: lowest worker
index). The model reports makespan for the default order and for LPT (longest processing time
first, stable on ties) for the requested worker counts (default 3 and 4). It is a pure schedule
model without CPU contention or extra startup cost.

Usage: python tools/audit/queue_model.py --results <json> [--run <label>] [--jobs 3,4]
       [--rev <sha> --repo <dir>] [--json]
"""
from __future__ import annotations

import argparse
import sys

sys.dont_write_bytecode = True
import json
import os
import sys
from collections import Counter
from typing import Dict, List, Optional, Sequence, Tuple

import _common as common


def list_schedule(order: Sequence[str], durations: Dict[str, float], jobs: int):
    """Assign each suite in order to the earliest free worker; return (makespan, workers)."""
    if jobs < 1:
        raise ValueError("jobs must be >= 1")
    free = [0.0] * jobs
    workers: List[List[Dict[str, object]]] = [[] for _ in range(jobs)]
    for name in order:
        if name not in durations:
            raise KeyError("suite %r has no duration" % name)
        worker = min(range(jobs), key=lambda i: (free[i], i))
        start = free[worker]
        end = start + float(durations[name])
        free[worker] = end
        workers[worker].append({"name": name, "start": start, "end": end})
    return max(free) if free else 0.0, workers


def lpt_order(order: Sequence[str], durations: Dict[str, float]) -> List[str]:
    position = {name: index for index, name in enumerate(order)}
    return sorted(order, key=lambda name: (-float(durations[name]), position[name]))


def model_run(order: Sequence[str], durations: Dict[str, float], jobs_list: Sequence[int]) -> Dict[str, object]:
    best_order = lpt_order(order, durations)
    rows = []
    for jobs in jobs_list:
        baseline, _ = list_schedule(order, durations, jobs)
        lpt_value, _ = list_schedule(best_order, durations, jobs)
        delta = ((lpt_value - baseline) / baseline * 100.0) if baseline else 0.0
        rows.append({
            "jobs": jobs,
            "default_seconds": round(baseline, 3),
            "lpt_seconds": round(lpt_value, 3),
            "lpt_delta_percent": round(delta, 2),
        })
    return {
        "suite_count": len(order),
        "total_work_seconds": round(sum(float(durations[name]) for name in order), 3),
        "default_order": list(order),
        "lpt_order": best_order,
        "makespan": rows,
    }


def extract_run(data: object, run_label: Optional[str] = None, profile_name: Optional[str] = None) -> Dict[str, object]:
    if isinstance(data, dict) and "profiles" in data:
        profiles = data.get("profiles") or []
        if not profiles:
            raise common.AuditError("testing JSON has no profiles")
        selected_profile = None
        if profile_name:
            for profile in profiles:
                if str(profile.get("profile", "")) == profile_name:
                    selected_profile = profile
                    break
            if selected_profile is None:
                names = ", ".join(str(p.get("profile", "?")) for p in profiles)
                raise common.AuditError("profile %r not found (available: %s)" % (profile_name, names))
        else:
            selected_profile = profiles[0]
        suites = selected_profile.get("suites") or []
        launch = None
        label = str(selected_profile.get("profile", "profile"))
        profile = label
        measured_jobs = selected_profile.get("jobs")
        measured_wall = selected_profile.get("seconds")
    elif isinstance(data, dict) and "Runs" in data:
        runs = data.get("Runs") or []
        if not runs:
            raise common.AuditError("measurement JSON has no Runs")
        selected = None
        if run_label:
            for run in runs:
                if str(run.get("Label", "")) == run_label:
                    selected = run
                    break
            if selected is None:
                labels = ", ".join(str(r.get("Label", "?")) for r in runs)
                raise common.AuditError("run %r not found (available: %s)" % (run_label, labels))
        else:
            selected = runs[0]
        suites = selected.get("Suites") or []
        launch = selected.get("LaunchOrder")
        label = str(selected.get("Label", "run"))
        profile = selected.get("Profile")
        measured_jobs = selected.get("Jobs")
        measured_wall = selected.get("WallSeconds")
    elif isinstance(data, dict) and "Suites" in data:
        selected = data
        suites = data.get("Suites") or []
        launch = data.get("LaunchOrder")
        label = str(data.get("Label", data.get("Profile", "results")))
        profile = data.get("Profile")
        measured_jobs = data.get("Jobs")
        measured_wall = data.get("Seconds")
    else:
        raise common.AuditError("unrecognised results JSON (expected Runs[] or Suites[])")
    if not suites:
        raise common.AuditError("selected run has no Suites")
    durations: Dict[str, float] = {}
    ordered_by_field: List[Tuple[int, int, str]] = []
    for index, suite in enumerate(suites):
        name = str(suite.get("Name", suite.get("name", "")))
        if not name:
            raise common.AuditError("suite entry without a Name")
        seconds = suite.get("Seconds", suite.get("seconds"))
        if seconds is None:
            raise common.AuditError("suite %r has no Seconds" % name)
        if name in durations:
            raise common.AuditError("duplicate suite name %r" % name)
        durations[name] = float(seconds)
        order_field = suite.get("Order")
        if order_field is not None:
            ordered_by_field.append((int(order_field), index, name))
    if launch is not None:
        if not isinstance(launch, list):
            raise common.AuditError("LaunchOrder must be a list of suite names")
        order = [str(name) for name in launch]
    elif ordered_by_field and len(ordered_by_field) == len(suites):
        order = [name for _, _, name in sorted(ordered_by_field)]
    else:
        order = [str(suite.get("Name", suite.get("name"))) for suite in suites]
    # Each timed suite exactly once, otherwise the makespan silently drops or repeats work.
    counts = Counter(order)
    problems = [
        ("without durations", sorted(name for name in counts if name not in durations)),
        ("repeated", sorted(name for name, count in counts.items() if count > 1)),
        ("missing", sorted(name for name in durations if name not in counts)),
    ]
    if any(names for _, names in problems):
        raise common.AuditError("launch order must list each timed suite exactly once; " + "; ".join(
            "%s: %s" % (label, ", ".join(names)) for label, names in problems if names))
    return {
        "label": label,
        "profile": profile,
        "measured_jobs": measured_jobs,
        "measured_wall_seconds": measured_wall,
        "durations": durations,
        "default_order": order,
    }


def load_results(path: str, repo: Optional[str] = None, rev: Optional[str] = None) -> object:
    if rev:
        root = common.find_repo(repo)
        full = common.resolve_rev(root, rev)
        relative = path.replace("\\", "/")
        try:
            text = common.show_text(root, full, relative)
        except common.AuditError:
            text = None
        if text is None:
            raise common.AuditError("cannot read %s at revision %s" % (relative, full))
        return json.loads(text)
    if repo:
        root = common.find_repo(repo)
        candidate = path if os.path.isabs(path) else str(root / path)
    else:
        candidate = path
    try:
        with open(candidate, "r", encoding="utf-8") as handle:
            return json.load(handle)
    except OSError as exc:
        raise common.AuditError("cannot read results JSON %s: %s" % (path, exc))


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--results", required=True, help="results JSON path (repo-relative with --rev)")
    parser.add_argument("--run", default=None, help="measurement Run Label (when JSON contains Runs[])")
    parser.add_argument("--profile", default=None, help="profile name (when JSON contains profiles[])")
    parser.add_argument("--jobs", default="3,4", help="comma-separated worker counts (default: 3,4)")
    parser.add_argument("--rev", default=None, help="read the results JSON from this git revision via git show")
    parser.add_argument("--repo", default=None, help="repository root (default: discovered from this script)")
    parser.add_argument("--json", action="store_true", help="print JSON instead of text")
    args = parser.parse_args(argv)
    try:
        try:
            jobs_list = [int(part.strip()) for part in args.jobs.split(",") if part.strip()]
        except ValueError:
            raise common.AuditError("--jobs expects comma-separated integers")
        if not jobs_list or any(job < 1 or job > 64 for job in jobs_list):
            raise common.AuditError("--jobs values must be between 1 and 64")
        data = load_results(args.results, args.repo, args.rev)
        run = extract_run(data, args.run, args.profile)
        model = model_run(run["default_order"], run["durations"], jobs_list)
        result = {
            "label": run["label"],
            "profile": run["profile"],
            "measured_jobs": run["measured_jobs"],
            "measured_wall_seconds": run["measured_wall_seconds"],
            **model,
        }
    except common.AuditError as exc:
        parser.error(str(exc))
        return 2
    if args.json:
        common.print_json(result)
        return 0
    print("Run: %s (profile %s, %d suites, total work %.3f s)" % (
        result["label"], result["profile"], result["suite_count"], result["total_work_seconds"]))
    if result["measured_wall_seconds"] is not None:
        print("Measured wall: %.3f s at Jobs=%s" % (float(result["measured_wall_seconds"]), result["measured_jobs"]))
    print("Jobs  Default(s)  LPT(s)  LPT delta")
    for row in result["makespan"]:
        print("%4d  %10.3f  %6.3f  %+6.2f%%" % (
            row["jobs"], row["default_seconds"], row["lpt_seconds"], row["lpt_delta_percent"]))
    print("LPT order: %s" % ", ".join(result["lpt_order"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
