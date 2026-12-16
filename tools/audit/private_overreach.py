#!/usr/bin/env python3
"""Private-access overreach: world._* accesses (production scripts vs tests) and
generic ._* member accesses/calls in scripts, counted on code without comments/strings.

Usage: python tools/audit/private_overreach.py [--rev <sha>] [--repo <dir>] [--top N] [--json]
"""
from __future__ import annotations

import argparse
import sys

sys.dont_write_bytecode = True
from collections import Counter
from typing import Dict, List

import _common as common


def scan_private(sources: List[common.GdFile]) -> Dict[str, object]:
    world = {"scripts": Counter(), "tests": Counter()}
    generic = Counter()
    generic_calls = Counter()
    for source in sources:
        code = common.strip_gd(source.text)
        world_count = len(common.WORLD_RE.findall(code))
        if world_count:
            world[source.area][source.path] += world_count
        if source.area == "scripts":
            calls = len(common.GENERIC_CALL_RE.findall(code))
            occurrences = len(common.GENERIC_RE.findall(code))
            if occurrences:
                generic[source.path] += occurrences
            if calls:
                generic_calls[source.path] += calls
    return {
        "world_scripts": world["scripts"],
        "world_tests": world["tests"],
        "generic_scripts": generic,
        "generic_calls_scripts": generic_calls,
    }


def build_report(revision: str, scanned: Dict[str, object], top: int = 10) -> Dict[str, object]:
    def top_rows(counter: Counter) -> List[Dict[str, object]]:
        return [{"file": name, "count": count} for name, count in sorted(counter.items(), key=lambda kv: (-kv[1], kv[0]))[:top]]

    def total(counter: Counter) -> int:
        return sum(counter.values())

    world_scripts = scanned["world_scripts"]
    world_tests = scanned["world_tests"]
    generic = scanned["generic_scripts"]
    generic_calls = scanned["generic_calls_scripts"]
    return {
        "revision": revision,
        "world_underscore_scripts": {
            "total": total(world_scripts),
            "files": len(world_scripts),
            "top": top_rows(world_scripts),
        },
        "world_underscore_tests": {
            "total": total(world_tests),
            "files": len(world_tests),
            "top": top_rows(world_tests),
        },
        "generic_dot_underscore_scripts": {
            "occurrences": total(generic),
            "calls": total(generic_calls),
            "files": len(generic),
            "top": [
                {"file": row["file"], "occurrences": row["count"], "calls": generic_calls.get(row["file"], 0)}
                for row in top_rows(generic)
            ],
        },
    }


def analyze(repo, rev: str, top: int = 10) -> Dict[str, object]:
    full = common.resolve_rev(repo, rev)
    return build_report(full, scan_private(common.load_gd_sources(repo, full)), top)


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    common.add_common_arguments(parser)
    parser.add_argument("--top", type=int, default=10, help="number of rows in top lists (default: 10)")
    args = parser.parse_args(argv)
    try:
        repo, _ = common.resolve_cli_repo(args)
        data = analyze(repo, args.rev, max(1, args.top))
    except common.AuditError as exc:
        parser.error(str(exc))
        return 2
    if args.json:
        common.print_json(data)
        return 0
    ws = data["world_underscore_scripts"]
    wt = data["world_underscore_tests"]
    gen = data["generic_dot_underscore_scripts"]
    print("Revision: %s" % data["revision"])
    print("world._* in scripts/: %d accesses in %d files" % (ws["total"], ws["files"]))
    for row in ws["top"]:
        print("  %4d  %s" % (row["count"], row["file"]))
    print("world._* in tests/: %d accesses in %d files" % (wt["total"], wt["files"]))
    for row in wt["top"]:
        print("  %4d  %s" % (row["count"], row["file"]))
    print("generic ._* in scripts/: %d occurrences, %d calls, %d files" % (
        gen["occurrences"], gen["calls"], gen["files"]))
    for row in gen["top"]:
        print("  %4d (calls %3d)  %s" % (row["occurrences"], row["calls"], row["file"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
