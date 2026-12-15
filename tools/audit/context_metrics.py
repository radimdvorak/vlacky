#!/usr/bin/env python3
"""Mandatory AI context byte metrics (AGENTS.md + CLAUDE.md + selected work/ai-workflow.md cuts).

Cuts (matching work/maintenance-viii.md VIII-A and VIII-B):
  old  = worker same-methodology cut: AGENTS.md + §2 points 7-8 + whole §3.7 + §3.8 intro
  new  = worker new-scope cut: AGENTS.md + §2 points 7-8 + §3.7 Zadani/Vychozi revize/Izolace
         + §3.8 intro + §3.8 practical conclusions (worker+leader) + §3.9 message_lead
Leader = full AGENTS.md + CLAUDE.md + work/ai-workflow.md.
Every selected line is counted including its trailing LF.

Usage: python tools/audit/context_metrics.py --rev <sha> --cut old|new [--repo <dir>] [--json]
"""
from __future__ import annotations

import argparse
import sys

sys.dont_write_bytecode = True
from typing import Dict, List, Optional, Tuple

import _common as common


def line_bytes(line: str) -> int:
    return len((line + "\n").encode("utf-8"))


def span_bytes(lines: List[str]) -> int:
    return sum(line_bytes(line) for line in lines)


def _find(lines: List[str], prefix: str, start: int = 0) -> Optional[int]:
    for index in range(start, len(lines)):
        if lines[index].startswith(prefix):
            return index
    return None


def _heading_end(lines: List[str], start: int) -> int:
    for index in range(start + 1, len(lines)):
        if lines[index].startswith("### ") or lines[index].startswith("## "):
            return index
    return len(lines)


def _section(lines: List[str], prefix: str) -> Tuple[int, int]:
    start = _find(lines, prefix)
    if start is None:
        raise common.AuditError("section %r not found" % prefix)
    return start, _heading_end(lines, start)


def slice_points_7_8(lines: List[str]) -> List[str]:
    start = None
    for index, line in enumerate(lines):
        if line.startswith("7. "):
            start = index
            break
    if start is None:
        raise common.AuditError("section 2 point 7 not found")
    end = None
    for index in range(start + 1, len(lines)):
        if lines[index].startswith("9. "):
            end = index
            break
    if end is None:
        raise common.AuditError("section 2 point 9 not found (cannot delimit points 7-8)")
    return lines[start:end]


def slice_old_worker(lines: List[str]) -> Dict[str, object]:
    points = slice_points_7_8(lines)
    sec_start, sec_end = _section(lines, "### 3.7")
    whole_37 = lines[sec_start:sec_end]
    core_start, _ = _section(lines, "### 3.8")
    core_end = None
    for index in range(core_start + 1, len(lines)):
        line = lines[index]
        if line.startswith("### ") or line.startswith("## "):
            core_end = index
            break
        if line.startswith("**Praktick") or line.startswith("- **Zkušenost"):
            core_end = index
            break
    if core_end is None:
        raise common.AuditError("cannot delimit section 3.8 intro")
    intro_38 = lines[core_start:core_end]
    parts = [
        ("s2_points_7_8", points),
        ("s3_7_whole", whole_37),
        ("s3_8_intro", intro_38),
    ]
    return _parts_result(parts)


def _bullet_blocks(lines: List[str], start: int, end: int, labels: List[str]) -> Tuple[List[str], List[str]]:
    selected: List[str] = []
    found: List[str] = []
    index = start
    while index < end:
        line = lines[index]
        matched = None
        for label in labels:
            if line.startswith("- **" + label + ":**"):
                matched = label
                break
        if matched is not None:
            found.append(matched)
            selected.append(line)
            index += 1
            while index < end:
                nxt = lines[index]
                if not nxt.strip() or nxt.startswith("- ") or nxt.startswith("#"):
                    break
                selected.append(nxt)
                index += 1
            continue
        index += 1
    return selected, found


def _find_practical(lines: List[str], start: int, must_contain: str) -> Optional[int]:
    for index in range(start, len(lines)):
        line = lines[index]
        if line.startswith("**Praktick") and must_contain in line:
            return index
    return None


def slice_new_worker(lines: List[str]) -> Dict[str, object]:
    points = slice_points_7_8(lines)
    sec_start, sec_end = _section(lines, "### 3.7")
    labels = ["Zadání", "Výchozí revize", "Izolace"]
    chosen_37, found = _bullet_blocks(lines, sec_start + 1, sec_end, labels)
    missing = [label for label in labels if label not in found]
    if missing:
        raise common.AuditError("new-cut section 3.7 bullets not found: %s" % ", ".join(missing))
    core_start, _ = _section(lines, "### 3.8")
    practical_worker = _find_practical(lines, core_start + 1, "pracov")
    if practical_worker is None:
        raise common.AuditError("new-cut practical conclusions for worker+leader not found")
    intro_38 = lines[core_start:practical_worker]
    practical_leader = _find_practical(lines, practical_worker + 1, "vedouc")
    if practical_leader is not None:
        practical_end = practical_leader
    else:
        practical_end = len(lines)
        for index in range(practical_worker + 1, len(lines)):
            if lines[index].startswith("### ") or lines[index].startswith("## "):
                practical_end = index
                break
    practical = lines[practical_worker:practical_end]
    sec39_start, sec39_end = _section(lines, "### 3.9")
    message_lead: List[str] = []
    index = sec39_start + 1
    while index < sec39_end:
        if lines[index].startswith("- ") and "`message_lead`" in lines[index]:
            message_lead.append(lines[index])
            index += 1
            while index < sec39_end and lines[index].strip() and not lines[index].startswith("- ") and not lines[index].startswith("#"):
                message_lead.append(lines[index])
                index += 1
            break
        index += 1
    if not message_lead:
        raise common.AuditError("new-cut message_lead bullet not found in section 3.9")
    parts = [
        ("s2_points_7_8", points),
        ("s3_7_zadani_vychozi_revize_izolace", chosen_37),
        ("s3_8_intro", intro_38),
        ("s3_8_practical_worker_leader", practical),
        ("s3_9_message_lead", message_lead),
    ]
    return _parts_result(parts)


def _parts_result(parts: List[Tuple[str, List[str]]]) -> Dict[str, object]:
    breakdown = {name: span_bytes(lines) for name, lines in parts}
    return {"bytes": sum(breakdown.values()), "parts": breakdown}


def measure_texts(agents_text: str, claude_text: str, ai_workflow_text: str, cut: str = "new") -> Dict[str, object]:
    agents = len(agents_text.encode("utf-8"))
    claude = len(claude_text.encode("utf-8"))
    workflow = len(ai_workflow_text.encode("utf-8"))
    lines = ai_workflow_text.splitlines()
    leader = agents + claude + workflow
    result: Dict[str, object] = {
        "leader": {
            "bytes": leader,
            "parts": {"AGENTS.md": agents, "CLAUDE.md": claude, "work/ai-workflow.md": workflow},
        },
        "cut": cut,
    }
    if cut == "old":
        worker = slice_old_worker(lines)
        result["worker"] = {"bytes": agents + int(worker["bytes"]), "parts": {"AGENTS.md": agents, **worker["parts"]}}
    elif cut == "new":
        worker = slice_new_worker(lines)
        result["worker"] = {"bytes": agents + int(worker["bytes"]), "parts": {"AGENTS.md": agents, **worker["parts"]}}
    else:
        raise common.AuditError("unknown cut %r (use old or new)" % cut)
    return result


def measure(repo, rev: str, cut: str = "new") -> Dict[str, object]:
    full = common.resolve_rev(repo, rev)
    texts = {}
    for path in ("AGENTS.md", "CLAUDE.md", "work/ai-workflow.md"):
        text = common.show_text(repo, full, path)
        if text is None:
            raise common.AuditError("missing %s at revision %s" % (path, full))
        texts[path] = text
    data = measure_texts(texts["AGENTS.md"], texts["CLAUDE.md"], texts["work/ai-workflow.md"], cut)
    return {"revision": full, **data}


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    common.add_common_arguments(parser)
    parser.add_argument("--cut", choices=("old", "new"), default="new", help="worker metric cut (default: new)")
    args = parser.parse_args(argv)
    try:
        repo, _ = common.resolve_cli_repo(args)
        data = measure(repo, args.rev, args.cut)
    except common.AuditError as exc:
        parser.error(str(exc))
        return 2
    if args.json:
        common.print_json(data)
        return 0
    print("Revision: %s" % data["revision"])
    leader = data["leader"]
    lp = leader["parts"]
    print("Leader (AGENTS.md + CLAUDE.md + work/ai-workflow.md): %d B (%d + %d + %d)" % (
        leader["bytes"], lp["AGENTS.md"], lp["CLAUDE.md"], lp["work/ai-workflow.md"]))
    worker = data["worker"]
    wp = worker["parts"]
    detail = " + ".join(str(wp[key]) for key in wp)
    print("Worker (cut=%s): %d B (%s)" % (args.cut, worker["bytes"], detail))
    for name, value in wp.items():
        if name != "AGENTS.md":
            print("  %-38s %5d B" % (name, value))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
