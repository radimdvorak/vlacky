#!/usr/bin/env python3
"""Dependency graph and preload cycle analysis over scripts/ and tests/ at a revision.

Edges come from preload("...gd") and load("...gd") calls (comments ignored, calls written
inside string literals ignored); targets resolve as res:// or relative paths in the repository tree.
Cycles are strongly connected components with more than one node; self-loads are listed
separately (documented VIII-A result: 0 preload cycles, one load self-reference).

Usage: python tools/audit/dependency_graph.py [--rev <sha>] [--repo <dir>] [--top N] [--json]
"""
from __future__ import annotations

import argparse
import sys

sys.dont_write_bytecode = True
import posixpath
from collections import Counter
from typing import Dict, List, Sequence, Set, Tuple

import _common as common


def find_cycles(graph: Dict[str, Set[str]]):
    """Return (multi_node_cycles, self_loop_nodes), deterministic and recursive Tarjan."""
    nodes: Set[str] = set(graph)
    for targets in graph.values():
        nodes.update(targets)
    index: Dict[str, int] = {}
    low: Dict[str, int] = {}
    stack: List[str] = []
    on_stack: Set[str] = set()
    components: List[List[str]] = []
    counter = [0]

    def strongconnect(node: str) -> None:
        index[node] = low[node] = counter[0]
        counter[0] += 1
        stack.append(node)
        on_stack.add(node)
        for target in sorted(graph.get(node, ())):
            if target not in index:
                strongconnect(target)
                low[node] = min(low[node], low[target])
            elif target in on_stack:
                low[node] = min(low[node], index[target])
        if low[node] == index[node]:
            component: List[str] = []
            while True:
                item = stack.pop()
                on_stack.remove(item)
                component.append(item)
                if item == node:
                    break
            components.append(sorted(component))

    for node in sorted(nodes):
        if node not in index:
            strongconnect(node)
    multi = sorted([component for component in components if len(component) > 1])
    self_nodes = sorted(node for node in nodes if node in graph.get(node, ()))
    return multi, self_nodes


def resolve_target(source: str, literal: str, gd_set: Set[str]):
    target = literal[len("res://"):] if literal.startswith("res://") else literal
    if target in gd_set:
        return target
    relative = posixpath.normpath(posixpath.join(posixpath.dirname(source), target))
    if relative in gd_set:
        return relative
    for prefix in ("scripts/", "tests/"):
        candidate = prefix + target
        if candidate in gd_set:
            return candidate
    return None


def analyze_sources(texts: Dict[str, str], top: int = 10) -> Dict[str, object]:
    gd_set = set(texts)
    edges_preload: Set[Tuple[str, str]] = set()
    edges_all: Set[Tuple[str, str]] = set()
    literal_occurrences = 0
    self_loops: List[Dict[str, object]] = []
    unresolved: List[Dict[str, object]] = []
    for path in sorted(texts):
        code = common.strip_gd(texts[path], keep_strings=True)
        # Same length as code; a call token that is blank here sits inside a string literal.
        outside = common.strip_gd(texts[path])
        for match in common.PRELOAD_RE.finditer(code):
            if outside[match.start(1):match.end(1)] != match.group(1):
                continue
            kind = match.group(1)
            literal = match.group(2)
            line_no = code[:match.start()].count("\n") + 1
            target = resolve_target(path, literal, gd_set)
            if target is None:
                unresolved.append({"file": path, "line": line_no, "literal": literal})
                continue
            literal_occurrences += 1
            edges_all.add((path, target))
            if kind == "preload":
                edges_preload.add((path, target))
            if target == path:
                self_loops.append({"file": path, "line": line_no, "kind": kind, "literal": literal})
    graph: Dict[str, Set[str]] = {}
    fan_in: Counter = Counter()
    for source, target in sorted(edges_all):
        graph.setdefault(source, set()).add(target)
        fan_in[target] += 1
    multi_cycles, self_nodes = find_cycles(graph)
    fan_out = {path: len(targets) for path, targets in graph.items()}
    return {
        "gd_files": len(texts),
        "edges": {
            "preload_unique": len(edges_preload),
            "all_unique": len(edges_all),
            "literal_occurrences": literal_occurrences,
        },
        "cycles": {
            "multi_node": multi_cycles,
            "self_loop_nodes": self_nodes,
            "self_loops": self_loops,
        },
        "unresolved": unresolved,
        "top_fan_in": [[path, count] for path, count in sorted(fan_in.items(), key=lambda kv: (-kv[1], kv[0]))[:top]],
        "top_fan_out": [[path, count] for path, count in sorted(fan_out.items(), key=lambda kv: (-kv[1], kv[0]))[:top]],
    }


def analyze(repo, rev: str, top: int = 10) -> Dict[str, object]:
    full = common.resolve_rev(repo, rev)
    sources = common.load_gd_sources(repo, full)
    data = analyze_sources({source.path: source.text for source in sources}, top)
    return {"revision": full, **data}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    common.add_common_arguments(parser)
    parser.add_argument("--top", type=int, default=10, help="number of fan-in/out rows (default: 10)")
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
    print("GD files (scripts+tests): %d" % data["gd_files"])
    edges = data["edges"]
    print("Edges: unique preload %d, unique preload+load %d, literal occurrences %d" % (
        edges["preload_unique"], edges["all_unique"], edges["literal_occurrences"]))
    cycles = data["cycles"]
    print("Cycles (SCC > 1 node): %d" % len(cycles["multi_node"]))
    for component in cycles["multi_node"]:
        print("  cycle: %s" % ", ".join(component))
    print("Self-loop nodes: %d" % len(cycles["self_loop_nodes"]))
    for loop in cycles["self_loops"]:
        print("  self-loop: %s:%d  %s(%s)" % (loop["file"], loop["line"], loop["kind"], loop["literal"]))
    if data["unresolved"]:
        print("Unresolved .gd literals: %d" % len(data["unresolved"]))
        for row in data["unresolved"]:
            print("  unresolved: %s:%d  %s" % (row["file"], row["line"], row["literal"]))
    print("Top fan-out:")
    for path, count in data["top_fan_out"]:
        print("  %4d  %s" % (count, path))
    print("Top fan-in:")
    for path, count in data["top_fan_in"]:
        print("  %4d  %s" % (count, path))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
