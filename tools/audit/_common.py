#!/usr/bin/env python3
"""Shared helpers for tools/audit/*.py (Python 3 stdlib only).

All repository reads go through git show / git ls-tree at a resolved commit,
so a --rev never checks anything out and never modifies the worktree.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Sequence, Tuple


class AuditError(RuntimeError):
    pass


def _decode(data: bytes) -> str:
    return data.decode("utf-8", errors="replace")


def run_git_bytes(repo: Path, args: Sequence[str]) -> bytes:
    proc = subprocess.run(
        ["git", "-C", str(repo)] + list(args),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        detail = _decode(proc.stderr).strip()
        raise AuditError("git %s failed: %s" % (" ".join(args), detail or "exit %d" % proc.returncode))
    return proc.stdout


def run_git(repo: Path, args: Sequence[str]) -> str:
    return _decode(run_git_bytes(repo, args))


def find_repo(start: Optional[str] = None) -> Path:
    root = Path(start) if start else Path(__file__).resolve().parent
    try:
        return Path(run_git(root, ["rev-parse", "--show-toplevel"]).strip())
    except AuditError as exc:
        raise AuditError("not inside a git repository: %s" % exc)


def resolve_rev(repo: Path, rev: str) -> str:
    if not rev:
        raise AuditError("empty revision")
    try:
        return run_git(repo, ["rev-parse", "--verify", rev + "^{commit}"]).strip()
    except AuditError:
        raise AuditError("cannot resolve revision %r in %s" % (rev, repo))


def show_bytes(repo: Path, rev: str, path: str) -> Optional[bytes]:
    proc = subprocess.run(
        ["git", "-C", str(repo), "show", "%s:%s" % (rev, path)],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout


def show_text(repo: Path, rev: str, path: str) -> Optional[str]:
    data = show_bytes(repo, rev, path)
    return None if data is None else _decode(data)


def ls_files(repo: Path, rev: str, roots: Sequence[str] = ("scripts", "tests"), suffix: Optional[str] = None) -> List[str]:
    out = run_git_bytes(repo, ["ls-tree", "-r", "--name-only", "-z", rev, "--"] + list(roots))
    files = [part for part in _decode(out).split("\0") if part]
    if suffix:
        files = [name for name in files if name.endswith(suffix)]
    return sorted(files)


def documented_lines(data: bytes) -> int:
    """Line count documented in VIII-A: LF count + 1 only when not ending with LF."""
    if not data:
        return 0
    return data.count(b"\n") + (0 if data.endswith(b"\n") else 1)


@dataclass
class GdFile:
    path: str
    raw: bytes
    text: str

    @property
    def area(self) -> str:
        return "scripts" if self.path.startswith("scripts/") else "tests"


def load_gd_sources(repo: Path, rev: str) -> List[GdFile]:
    sources = []
    for path in ls_files(repo, rev, ("scripts", "tests"), ".gd"):
        data = show_bytes(repo, rev, path)
        if data is None:
            raise AuditError("missing blob %s:%s" % (rev, path))
        sources.append(GdFile(path=path, raw=data, text=_decode(data)))
    return sources


def strip_gd(text: str, keep_strings: bool = False) -> str:
    """Blank GDScript # comments and string literals while keeping line breaks and indices.

    Handles single, double and triple quoted strings and backslash escapes.
    With keep_strings=True string contents stay intact; comments are still blanked.
    """
    out: List[str] = []
    i = 0
    n = len(text)
    while i < n:
        c = text[i]
        if c == "#":
            while i < n and text[i] != "\n":
                out.append(" ")
                i += 1
            continue
        if c in ('"', "'"):
            quote = c
            triple = text[i:i + 3] == quote * 3
            qlen = 3 if triple else 1
            if keep_strings:
                out.append(text[i:i + qlen])
            else:
                out.extend(" " * qlen)
            i += qlen
            while i < n:
                ch = text[i]
                if ch == "\\":
                    if keep_strings and i + 1 < n:
                        out.append(text[i:i + 2])
                        i += 2
                        continue
                    out.append(" ")
                    i += 1
                    if i < n:
                        out.append("\n" if text[i] == "\n" else " ")
                        i += 1
                    continue
                if triple and text[i:i + 3] == quote * 3:
                    if keep_strings:
                        out.append(text[i:i + 3])
                        i += 3
                        break
                    out.extend("   ")
                    i += 3
                    break
                if not triple and ch == quote:
                    if keep_strings:
                        out.append(ch)
                        i += 1
                        break
                    out.append(" ")
                    i += 1
                    break
                if keep_strings:
                    out.append(ch)
                else:
                    out.append("\n" if ch == "\n" else " ")
                i += 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


WORLD_RE = re.compile(r"\bworld\._\w+")
CHAIN_RE = re.compile(r"\bworld\._\w+\._\w+")
GENERIC_RE = re.compile(r"\._[a-zA-Z]\w*")
GENERIC_CALL_RE = re.compile(r"\._[a-zA-Z]\w*\s*\(")
PRELOAD_RE = re.compile(r'(preload|load)\s*\(\s*"((?:res://)?[^"]+\.gd)"')
FUNC_RE = re.compile(r"^(\s*)(?:static\s+)?func\s+(_?\w+)")


def add_common_arguments(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--rev", default="HEAD", help="revision to read via git show / git ls-tree (default: HEAD)")
    parser.add_argument("--repo", default=None, help="repository root (default: discovered from this script)")
    parser.add_argument("--json", action="store_true", help="print JSON instead of text")


def resolve_cli_repo(args: argparse.Namespace) -> Tuple[Path, str]:
    repo = find_repo(args.repo)
    return repo, resolve_rev(repo, args.rev)


def print_json(data: object) -> None:
    import json

    json.dump(data, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")
