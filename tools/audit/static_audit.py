#!/usr/bin/env python3
"""Static architecture audit: file sizes, function counts, largest functions and
world._a._b private-access chains (code without comments/strings, production vs tests).

Usage: python tools/audit/static_audit.py [--rev <sha>] [--repo <dir>] [--top N] [--json]
"""
from __future__ import annotations

import argparse
import sys

sys.dont_write_bytecode = True
from collections import Counter
from typing import Dict, List

import _common as common


def find_functions(text: str) -> List[Dict[str, object]]:
    code = common.strip_gd(text)
    lines = code.splitlines()
    funcs: List[Dict[str, object]] = []
    for index, line in enumerate(lines, 1):
        match = common.FUNC_RE.match(line)
        if match:
            funcs.append({"name": match.group(2), "line": index, "indent": len(match.group(1))})
    return funcs


def function_spans(text: str) -> List[Dict[str, object]]:
    code = common.strip_gd(text)
    lines = code.splitlines()
    funcs = find_functions(text)
    for position, func in enumerate(funcs):
        end_line = len(lines)
        for following in funcs[position + 1:]:
            if int(following["indent"]) <= int(func["indent"]):
                end_line = int(following["line"]) - 1
                break
        func["span_lines"] = max(0, end_line - int(func["line"]) + 1)
    return funcs


def scan_chains(sources: List[common.GdFile]) -> List[Dict[str, object]]:
    chains: List[Dict[str, object]] = []
    for source in sources:
        code = common.strip_gd(source.text)
        for line_no, line in enumerate(code.splitlines(), 1):
            for match in common.CHAIN_RE.finditer(line):
                chains.append({
                    "file": source.path,
                    "area": source.area,
                    "line": line_no,
                    "expr": match.group(0),
                })
    return chains


def analyze(repo, rev: str, top: int = 10) -> Dict[str, object]:
    full = common.resolve_rev(repo, rev)
    sources = common.load_gd_sources(repo, full)
    groups = {"scripts": [s for s in sources if s.area == "scripts"], "tests": [s for s in sources if s.area == "tests"]}
    files_summary = {}
    largest_files = {}
    largest_functions = {}
    for area in ("scripts", "tests"):
        records = []
        for source in groups[area]:
            funcs = find_functions(source.text)
            records.append({
                "path": source.path,
                "lines": common.documented_lines(source.raw),
                "bytes": len(source.raw),
                "functions": len(funcs),
            })
        files_summary[area] = {
            "files": len(records),
            "lines": sum(r["lines"] for r in records),
            "bytes": sum(r["bytes"] for r in records),
            "functions": sum(r["functions"] for r in records),
        }
        largest_files[area] = [
            r for r in sorted(records, key=lambda r: (-r["lines"], -r["bytes"], r["path"]))[:top]
        ]
        func_records = []
        for source in groups[area]:
            for func in function_spans(source.text):
                func_records.append({
                    "file": source.path,
                    "line": func["line"],
                    "name": func["name"],
                    "span_lines": func["span_lines"],
                })
        largest_functions[area] = [
            r for r in sorted(func_records, key=lambda r: (-r["span_lines"], r["file"], r["line"]))[:top]
        ]
    chains = scan_chains(sources)
    production_chains = [c for c in chains if c["area"] == "scripts"]
    test_chains = [c for c in chains if c["area"] == "tests"]
    test_counts = Counter(str(c["file"]) for c in test_chains)
    chain_summary = {
        "total": len(chains),
        "production": len(production_chains),
        "production_chains": [
            {"file": c["file"], "line": c["line"], "expr": c["expr"]} for c in production_chains
        ],
        "tests": len(test_chains),
        "tests_files": len(test_counts),
        "tests_top": [{"file": name, "count": count} for name, count in test_counts.most_common(top)],
    }
    return {
        "revision": full,
        "files": files_summary,
        "largest_files": largest_files,
        "largest_functions": largest_functions,
        "chains": chain_summary,
    }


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
    print("Revision: %s" % data["revision"])
    for area in ("scripts", "tests"):
        summary = data["files"][area]
        print("%s: %d files, %d lines, %d bytes, %d functions" % (
            area, summary["files"], summary["lines"], summary["bytes"], summary["functions"]))
    for area in ("scripts", "tests"):
        print("Largest %s files (lines / bytes / functions):" % area)
        for row in data["largest_files"][area]:
            print("  %6d L  %8d B  %4d f  %s" % (row["lines"], row["bytes"], row["functions"], row["path"]))
    for area in ("scripts", "tests"):
        print("Largest %s functions (span lines):" % area)
        for row in data["largest_functions"][area]:
            print("  %5d L  %s:%d  %s" % (row["span_lines"], row["file"], row["line"], row["name"]))
    chains = data["chains"]
    print("world._a._b chains: total %d, production %d, tests %d in %d files" % (
        chains["total"], chains["production"], chains["tests"], chains["tests_files"]))
    for row in chains["production_chains"]:
        print("  production: %s:%d  %s" % (row["file"], row["line"], row["expr"]))
    for row in chains["tests_top"]:
        print("  tests: %4d  %s" % (row["count"], row["file"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
