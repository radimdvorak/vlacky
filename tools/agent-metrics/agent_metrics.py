#!/usr/bin/env python3
"""Collect simple per-session agent metrics from native local client records.

Output JSON contains only counters, model names, timestamps and hashed session ids.
It never stores prompts, file contents, paths, emails, usernames or credentials.
Quota is never fetched; an optional local quota snapshot file can be embedded.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sqlite3
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import clients  # noqa: E402

FORMAT = "vlacky-agent-metrics/1"
ALL_CLIENTS = ("claude", "codex", "opencode", "muse", "antigravity")
METRIC_KEYS = [metric for metric in clients.NUMERIC_METRICS]


def log(message: str) -> None:
    print(message)


def parse_cli_datetime(value: str) -> datetime:
    parsed = clients.parse_datetime(value)
    if parsed is None:
        raise argparse.ArgumentTypeError("invalid ISO-8601 timestamp: %s" % value)
    return parsed


def _detect_sqlite_client(path: Path) -> Optional[str]:
    try:
        connection = sqlite3.connect(clients._sqlite_uri(path), uri=True)
        try:
            tables = {row[0] for row in connection.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        finally:
            connection.close()
    except sqlite3.Error:
        return None
    if {"session_v2", "session_message", "session_part"}.issubset(tables):
        return "opencode"
    if "conversation_summaries" in tables:
        return "antigravity"
    if "sessions" in tables:
        return "muse"
    return None


def _detect_jsonl_client(path: Path) -> Optional[str]:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            checked = 0
            for line in handle:
                if not line.strip():
                    continue
                try:
                    obj = json.loads(line)
                except (json.JSONDecodeError, ValueError):
                    checked += 1
                    if checked >= 5:
                        break
                    continue
                checked += 1
                if not isinstance(obj, dict):
                    if checked >= 5:
                        break
                    continue
                if obj.get("record_type") in ("event", "frame") or "payload_type" in obj or "retained_marker" in obj:
                    return "muse"
                if obj.get("type") in ("session_meta", "event_msg", "response_item", "token_usage_record", "turn_context", "world_state"):
                    return "codex"
                if obj.get("type") in ("assistant", "user", "system", "summary") or "sessionId" in obj:
                    return "claude"
                if checked >= 5:
                    break
    except OSError:
        return None
    return None


def detect_client_for_file(path: Path) -> Optional[str]:
    suffix = path.suffix.lower()
    if suffix in (".db", ".sqlite", ".sqlite3"):
        return _detect_sqlite_client(path)
    if suffix in (".jsonl", ".ndjson", ".json"):
        return _detect_jsonl_client(path)
    return None


def _unsupported_unknown(raw_id: Any = "unknown", skipped: int = 0) -> Dict[str, Any]:
    return clients._unsupported_row("unknown", raw_id, skipped)


def _count_invalid_json_lines(path: Path) -> int:
    skipped = 0
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            for line in handle:
                if not line.strip():
                    continue
                try:
                    obj = json.loads(line)
                except (json.JSONDecodeError, ValueError):
                    skipped += 1
                    continue
                if not isinstance(obj, dict):
                    skipped += 1
    except OSError:
        return 0
    return skipped


def _collect_one(
    client: str,
    explicit_file: Optional[Path],
    session_filter: Optional[str],
    cwd_filter: Optional[str],
    repo_filter: Optional[str],
    since: Optional[datetime],
    until: Optional[datetime],
) -> List[Dict[str, Any]]:
    collector = clients.DEFAULT_COLLECTORS[client]
    if client in ("claude", "codex"):
        return collector(
            explicit_file=explicit_file,
            session_filter=session_filter,
            cwd_filter=cwd_filter,
            repo_filter=repo_filter,
            since=since,
            until=until,
        )
    if client == "muse":
        return collector(
            explicit_file=explicit_file,
            session_filter=session_filter,
            cwd_filter=cwd_filter,
            repo_filter=repo_filter,
            since=since,
            until=until,
        )
    return collector(
        explicit_file=explicit_file,
        session_filter=session_filter,
        cwd_filter=cwd_filter,
        repo_filter=repo_filter,
        since=since,
        until=until,
    )


def collect(
    requested_clients: Sequence[str],
    explicit_file: Optional[Path] = None,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> List[Dict[str, Any]]:
    rows: List[Dict[str, Any]] = []
    if explicit_file is not None:
        if explicit_file.is_dir():
            # Directories are supported for JSONL roots and Muse session dirs.
            if len(requested_clients) == 1 and requested_clients[0] in ("claude", "codex"):
                try:
                    rows.extend(
                        _collect_one(
                            requested_clients[0], explicit_file, session_filter, cwd_filter, repo_filter, since, until
                        )
                    )
                except clients.UnsupportedFormat:
                    rows.append(_unsupported_unknown(explicit_file.name))
                return rows
            if len(requested_clients) == 1 and requested_clients[0] == "muse":
                try:
                    rows.extend(
                        _collect_one("muse", explicit_file, session_filter, cwd_filter, repo_filter, since, until)
                    )
                except clients.UnsupportedFormat:
                    rows.append(_unsupported_unknown(explicit_file.name))
                return rows
            rows.append(_unsupported_unknown(explicit_file.name))
            return rows
        detected: Optional[str] = None
        if len(requested_clients) == 1:
            detected = requested_clients[0]
        else:
            detected = detect_client_for_file(explicit_file)
        if detected is None:
            skipped = _count_invalid_json_lines(explicit_file) if explicit_file.suffix.lower() in (".jsonl", ".ndjson") else 0
            rows.append(_unsupported_unknown(explicit_file.stem, skipped))
            return rows
        try:
            collected = _collect_one(detected, explicit_file, session_filter, cwd_filter, repo_filter, since, until)
            if collected:
                rows.extend(collected)
            else:
                skipped = _count_invalid_json_lines(explicit_file) if explicit_file.suffix.lower() in (".jsonl", ".ndjson") else 0
                rows.append(_unsupported_unknown(explicit_file.stem, skipped))
        except clients.UnsupportedFormat:
            skipped = _count_invalid_json_lines(explicit_file) if explicit_file.suffix.lower() in (".jsonl", ".ndjson") else 0
            rows.append(_unsupported_unknown(explicit_file.stem, skipped))
        except Exception as exc:  # unknown format must not crash the collector
            skipped = _count_invalid_json_lines(explicit_file) if explicit_file.suffix.lower() in (".jsonl", ".ndjson") else 0
            row = _unsupported_unknown(explicit_file.stem, skipped)
            row["client"] = detected
            row["source"] = clients.SOURCE_KINDS.get(detected, "unknown")
            rows.append(row)
        return rows

    for client in requested_clients:
        try:
            rows.extend(
                _collect_one(client, None, session_filter, cwd_filter, repo_filter, since, until)
            )
        except clients.UnsupportedFormat:
            rows.append(_unsupported_unknown("root-%s" % client))
        except Exception:
            row = _unsupported_unknown("root-%s" % client)
            row["client"] = client
            row["source"] = clients.SOURCE_KINDS.get(client, "unknown")
            rows.append(row)
    return rows


def aggregate_metric(values: Sequence[Any]) -> Dict[str, Any]:
    total = len(values)
    if total == 0:
        return {"status": clients.UNAVAILABLE, "sum": None, "available_sessions": 0, "unavailable_sessions": 0}
    numeric = [
        value
        for value in values
        if isinstance(value, (int, float)) and not isinstance(value, bool)
    ]
    unavailable = total - len(numeric)
    if not numeric:
        return {
            "status": clients.UNAVAILABLE,
            "sum": None,
            "available_sessions": 0,
            "unavailable_sessions": unavailable,
        }
    total_value = sum(numeric)
    if any(isinstance(value, float) for value in numeric):
        total_value = round(total_value, 3)
    if unavailable == 0:
        return {
            "status": "available",
            "sum": total_value,
            "available_sessions": len(numeric),
            "unavailable_sessions": 0,
        }
    return {
        "status": "partial",
        "sum": total_value,
        "available_sessions": len(numeric),
        "unavailable_sessions": unavailable,
    }


def aggregate_rows(rows: Sequence[Dict[str, Any]]) -> Dict[str, Any]:
    metrics = {name: aggregate_metric([row.get(name, clients.UNAVAILABLE) for row in rows]) for name in METRIC_KEYS}
    first_values = [row["first_timestamp"] for row in rows if row.get("first_timestamp") != clients.UNAVAILABLE]
    last_values = [row["last_timestamp"] for row in rows if row.get("last_timestamp") != clients.UNAVAILABLE]
    models: Dict[str, int] = {}
    for row in rows:
        model = row.get("model")
        if isinstance(model, str) and model and model != clients.UNAVAILABLE:
            models[model] = models.get(model, 0) + 1
    skipped = sum(int(row.get("skipped_invalid_lines") or 0) for row in rows)
    return {
        "sessions": len(rows),
        "metrics": metrics,
        "models": models,
        "first_timestamp": min(first_values) if first_values else clients.UNAVAILABLE,
        "last_timestamp": max(last_values) if last_values else clients.UNAVAILABLE,
        "skipped_invalid_lines": skipped,
    }


# Typed allowlist: nothing else from a quota snapshot reaches the output, neither keys nor strings.
QUOTA_NUMBERS = (
    "used", "limit", "remaining", "used_percent", "remaining_percent",
    "window_minutes", "window_hours", "window_days",
)
QUOTA_TIMES = ("resets_at", "captured_at")
QUOTA_ENUMS = {
    "client": ALL_CLIENTS,
    "window": ("session", "5h", "daily", "weekly", "monthly"),
}
QUOTA_LISTS = ("quotas", "limits", "windows")


def sanitize_quota_value(value: Any, depth: int = 0) -> Any:
    """Return the allowlisted fields of a quota object or list; None when nothing is left."""
    if depth > 4:
        return None
    if isinstance(value, list):
        items = [sanitize_quota_value(child, depth + 1) for child in value]
        return [item for item in items if item is not None] or None
    if not isinstance(value, dict):
        return None
    result: Dict[str, Any] = {}
    for key, child in value.items():
        if key in QUOTA_NUMBERS:
            if type(child) in (int, float) and 0 <= child <= 1e15:
                result[key] = child
        elif key in QUOTA_TIMES:
            try:
                parsed = clients.parse_datetime(child)
                if parsed is not None:
                    result[key] = clients.iso_utc(parsed)
            except (OverflowError, OSError, ValueError):
                pass
        elif key in QUOTA_ENUMS:
            if isinstance(child, str) and child in QUOTA_ENUMS[key]:
                result[key] = child
        elif key in QUOTA_LISTS and isinstance(child, list):
            nested = sanitize_quota_value(child, depth + 1)
            if nested is not None:
                result[key] = nested
    return result or None


def _default_output_path() -> Path:
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
    return Path(tempfile.gettempdir()) / ("vlacky-agent-metrics-%s-%d.json" % (stamp, os.getpid()))


def build_document(
    rows: Sequence[Dict[str, Any]],
    requested_clients: Sequence[str],
    session_filter: Optional[str],
    cwd_filter: Optional[str],
    repo_filter: Optional[str],
    since: Optional[datetime],
    until: Optional[datetime],
    explicit_file: Optional[Path],
    quota_snapshot: Any = None,
) -> Dict[str, Any]:
    per_client: Dict[str, Any] = {}
    for client in requested_clients:
        client_rows = [row for row in rows if row.get("client") == client]
        if client_rows:
            per_client[client] = aggregate_rows(client_rows)
    unknown_rows = [row for row in rows if row.get("client") not in ALL_CLIENTS]
    if unknown_rows:
        per_client["unknown"] = aggregate_rows(unknown_rows)
    document: Dict[str, Any] = {
        "format": FORMAT,
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z",
        "selection": {
            "clients": list(requested_clients),
            "since": clients.iso_utc(since) if since is not None else None,
            "until": clients.iso_utc(until) if until is not None else None,
            "session_filter": bool(session_filter),
            "file_filter": explicit_file is not None,
            "cwd_filter": bool(cwd_filter),
            "repo_filter": bool(repo_filter),
        },
        "aggregates": {
            "all": aggregate_rows(rows),
            "by_client": per_client,
        },
        "sessions": list(rows),
    }
    quota = sanitize_quota_value(quota_snapshot)
    if quota is not None:
        document["quota_snapshot"] = quota
    return document


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client", default="all", help="all, or comma-separated: claude,codex,opencode,muse,antigravity")
    parser.add_argument("--file", default="", help="specific local record file or session directory")
    parser.add_argument("--session", default="", help="session id or id prefix (matched before hashing)")
    parser.add_argument("--since", type=parse_cli_datetime, default=None, help="ISO-8601 start of requested range")
    parser.add_argument("--until", type=parse_cli_datetime, default=None, help="ISO-8601 end of requested range")
    parser.add_argument("--cwd", default="", help="worktree/cwd path match (never written to output)")
    parser.add_argument("--repo", default="", help="repository directory-name match (e.g. vlacky)")
    parser.add_argument("--quota", default="", help="optional local quota snapshot JSON to embed (never fetched)")
    parser.add_argument("--output", default="", help="output JSON path (default %%TEMP%%\\vlacky-agent-metrics-*.json)")
    args = parser.parse_args(argv)

    raw_clients = [part.strip().lower() for part in args.client.split(",") if part.strip()]
    if not raw_clients or raw_clients == ["all"]:
        requested = list(ALL_CLIENTS)
    else:
        unknown = [name for name in raw_clients if name not in ALL_CLIENTS]
        if unknown:
            parser.error("unknown client: %s" % ", ".join(unknown))
        requested = list(dict.fromkeys(raw_clients))

    explicit_file = Path(args.file).expanduser() if args.file else None
    quota_snapshot = None
    if args.quota:
        try:
            with open(Path(args.quota).expanduser(), "r", encoding="utf-8") as handle:
                quota_snapshot = json.load(handle)
        except (OSError, json.JSONDecodeError, ValueError) as exc:
            parser.error("cannot read quota snapshot: %s" % type(exc).__name__)

    rows = collect(
        requested,
        explicit_file=explicit_file,
        session_filter=args.session or None,
        cwd_filter=args.cwd or None,
        repo_filter=args.repo or None,
        since=args.since,
        until=args.until,
    )
    document = build_document(
        rows,
        requested,
        args.session or None,
        args.cwd or None,
        args.repo or None,
        args.since,
        args.until,
        explicit_file,
        quota_snapshot,
    )
    output_path = Path(args.output).expanduser() if args.output else _default_output_path()
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with open(output_path, "w", encoding="utf-8", newline="\n") as handle:
        json.dump(document, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
    log("Wrote agent metrics JSON: %s (%d sessions)" % (output_path.name, len(rows)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
