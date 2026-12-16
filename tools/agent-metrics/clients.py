#!/usr/bin/env python3
"""Read-only adapters for locally available AI client session records.

Only counters, model names, timestamps and hashed session ids leave this module.
No prompts, file contents, cwd paths, emails, usernames, credentials or tokens are
stored in returned rows. Missing metrics are represented by "unavailable", never 0.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import sqlite3
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Dict, Iterator, List, Optional, Sequence, Tuple

UNAVAILABLE = "unavailable"

NUMERIC_METRICS: Tuple[str, ...] = (
    "wall_clock_seconds",
    "model_requests",
    "input_tokens",
    "cache_read_tokens",
    "cache_write_tokens",
    "output_tokens",
    "reasoning_tokens",
    "tool_calls",
    "delegations",
)

SOURCE_KINDS = {
    "claude": "claude-projects-jsonl",
    "codex": "codex-sessions-jsonl",
    "opencode": "opencode-sqlite",
    "muse": "muse-session-jsonl",
    "antigravity": "antigravity-conversation-summaries-sqlite",
}

# Task/Agent calls plus the Relay thread delegation tools used by Claude Code.
DELEGATION_TOOL_NAMES = {
    "task",
    "agent",
    "subagent",
    "sub-agent",
    "spawn_agent",
    "spawn_subagent",
    "send_input",
    "message_agent",
    "start_threads",
    "send_to_thread",
    "mcp__relay__start_threads",
    "mcp__relay__send_to_thread",
}

CODEX_TOOL_CALL_TYPES = {"function_call", "custom_tool_call", "tool_call"}


class UnsupportedFormat(Exception):
    """The selected file/storage does not contain a recognized client format."""


# Model names come from local records as free text, so only exact public labels are written out
# (Claude Code, Codex, Antigravity, Muse and the `opencode models` catalog, plus retired OpenCode
# offerings). Anything else is UNRECOGNIZED_MODEL; add new public labels here.
MODEL_CATALOG = frozenset("""
    claude-fable-5-2 claude-opus-5-5 claude-sonnet-5-5 claude-haiku-5-5
    claude-fable-5-2[1m] claude-opus-5-5[1m] claude-sonnet-5-5[1m] claude-haiku-5-5[1m]
    gpt-5.3-codex gpt-5.3-codex-spark gpt-5.4-mini gpt-5.4-nano gpt-5.5 gpt-5.5-pro gpt-5.6-terra
    gpt-6-luna gpt-6.1-terra gpt-6.2-astra gpt-6.2-sol gpt-6.3-astra
    gemini-3.5-flash-lite gemini-3.8-flash gemini-4-hydrogen gemini-4-neon
    muse-ember-1.0 muse-ember-1.1 muse-ember-1.1-free
    deepseek-v4-pro deepseek-v4.1-flash deepseek-v4.1-flash-fast deepseek-v4.1-flash-free
    deepseek-v4.1-flash-ultra-fast
    glm-5.3 glm-5.3-flash glm-5.4 kimi-k3 kimi-k3.1-pro qwen3.8-flash qwen3.8-omni-flash
    minimax-m3 minimax-m3.1-flash minimax-m4 mimo-v2.6-flash mimo-v2.6-flash-free mimo-v2.6-pro
    grok-4.7 grok-build-0.1 mistral-large-4 longcat-2.5 step-5 hy4-flash hy4-flash-free
    nemotron-3.5-lightning-free nemotron-3.5-super-vl-free
    amazon-ergo-1.0 beam-contributor big-pickle flint-v1.1-free hungerg-free iceman-free
    seaglass-alpha-free subq-savant-1.4-free tidepool-alpha-free
""".split())
UNRECOGNIZED_MODEL = "unrecognized"


def model_label(model: Any) -> str:
    """Validate a model name or a ", "-joined list of them."""
    if not isinstance(model, str) or not model:
        return UNAVAILABLE
    labels = {part if part in MODEL_CATALOG else UNRECOGNIZED_MODEL for part in model.split(", ")}
    return ", ".join(sorted(labels))


def hash_session_id(raw: Any) -> str:
    text = str(raw) if raw is not None and str(raw) != "" else "unknown"
    return hashlib.sha256(text.encode("utf-8", errors="replace")).hexdigest()[:12]


def iso_utc(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def parse_datetime(value: Any) -> Optional[datetime]:
    if value is None:
        return None
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        number = float(value)
        if number > 1e14:  # microseconds
            return datetime.fromtimestamp(number / 1e6, tz=timezone.utc)
        if number > 1e11:  # milliseconds
            return datetime.fromtimestamp(number / 1000.0, tz=timezone.utc)
        if number > 1e8:  # seconds
            return datetime.fromtimestamp(number, tz=timezone.utc)
        return None
    if not isinstance(value, str):
        return None
    text = value.strip()
    if not text:
        return None
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    # Some Windows sources emit 7 fractional digits; keep 6 for all Python 3 versions.
    match = re.match(r"^(.*\.\d{6})\d+(.*)$", text)
    if match:
        text = match.group(1) + match.group(2)
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def epoch_us_to_datetime(value: Any) -> Optional[datetime]:
    number = as_int(value)
    if number is None:
        return None
    try:
        return datetime.fromtimestamp(number / 1e6, tz=timezone.utc)
    except (OverflowError, OSError, ValueError):
        return None


def epoch_ms_to_datetime(value: Any) -> Optional[datetime]:
    number = as_int(value)
    if number is None:
        return None
    try:
        return datetime.fromtimestamp(number / 1000.0, tz=timezone.utc)
    except (OverflowError, OSError, ValueError):
        return None


def as_int(value: Any) -> Optional[int]:
    if isinstance(value, bool) or value is None:
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float) and value.is_integer():
        return int(value)
    return None


def _dict_int(mapping: Any, key: str) -> Optional[int]:
    if not isinstance(mapping, dict):
        return None
    return as_int(mapping.get(key))


def is_delegation_tool(name: Any) -> bool:
    if not isinstance(name, str):
        return False
    normalized = name.strip().lower()
    if not normalized:
        return False
    if normalized in DELEGATION_TOOL_NAMES:
        return True
    if normalized.startswith("mcp__"):
        suffix = normalized.split("__")[-1]
        return suffix in {"start_threads", "send_to_thread", "task", "agent", "spawn_agent", "subagent"}
    return False


def _scan_jsonl(path: Path, callback: Callable[[Dict[str, Any]], None]) -> int:
    skipped = 0
    try:
        handle = open(path, "r", encoding="utf-8", errors="replace")
    except OSError:
        raise UnsupportedFormat("JSONL file is not readable")
    with handle:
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
                continue
            callback(obj)
    return skipped


def _make_row(
    client: str,
    raw_session_id: Any,
    model: Optional[str],
    first_dt: Optional[datetime],
    last_dt: Optional[datetime],
    metrics: Dict[str, Any],
    skipped_invalid_lines: int,
    status: str = "ok",
) -> Dict[str, Any]:
    first_iso = iso_utc(first_dt) if first_dt is not None else UNAVAILABLE
    last_iso = iso_utc(last_dt) if last_dt is not None else UNAVAILABLE
    if first_dt is not None and last_dt is not None:
        wall: Any = round(max(0.0, (last_dt - first_dt).total_seconds()), 3)
        if first_iso > last_iso:
            first_iso, last_iso = last_iso, first_iso
    else:
        wall = UNAVAILABLE
    row: Dict[str, Any] = {
        "client": client,
        "session": hash_session_id(raw_session_id),
        "status": status,
        "model": model_label(model),
        "first_timestamp": first_iso,
        "last_timestamp": last_iso,
        "wall_clock_seconds": wall,
        "source": SOURCE_KINDS.get(client, "unknown"),
        "skipped_invalid_lines": int(skipped_invalid_lines),
    }
    for metric in NUMERIC_METRICS:
        if metric == "wall_clock_seconds":
            continue
        value = metrics.get(metric, UNAVAILABLE)
        row[metric] = value if isinstance(value, int) and not isinstance(value, bool) else UNAVAILABLE
    return row


def _unsupported_row(client: str, raw_session_id: Any, skipped: int = 0) -> Dict[str, Any]:
    return _make_row(client, raw_session_id, None, None, None, {}, skipped, status="unsupported")


def _normalized_path(path: str) -> str:
    return os.path.normcase(os.path.normpath(path)).replace("/", os.sep)


def _cwd_matches(paths: Sequence[str], cwd_filter: Optional[str], repo_filter: Optional[str]) -> bool:
    if not cwd_filter and not repo_filter:
        return True
    wanted_cwd = _normalized_path(cwd_filter) if cwd_filter else None
    wanted_repo = repo_filter.casefold() if repo_filter else None
    for raw in paths:
        if not isinstance(raw, str) or not raw:
            continue
        candidate = _normalized_path(raw)
        if wanted_cwd is not None:
            prefix = wanted_cwd.rstrip(os.sep)
            if candidate == prefix or candidate.startswith(prefix + os.sep):
                return True
        if wanted_repo is not None:
            parts = [part.casefold() for part in re.split(r"[\\/]+", raw) if part]
            if wanted_repo in parts:
                return True
    return False


def _session_matches(raw_session_id: Any, session_filter: Optional[str]) -> bool:
    if not session_filter:
        return True
    raw = str(raw_session_id) if raw_session_id is not None else ""
    return raw == session_filter or raw.startswith(session_filter)


def _time_matches(
    first_dt: Optional[datetime],
    last_dt: Optional[datetime],
    since: Optional[datetime],
    until: Optional[datetime],
) -> bool:
    if since is None and until is None:
        return True
    points = [dt for dt in (first_dt, last_dt) if dt is not None]
    if not points:
        return False
    low, high = min(points), max(points)
    if since is not None and high < since:
        return False
    if until is not None and low > until:
        return False
    return True


def _files_for_root(root: Path, pattern: str) -> List[Path]:
    if not root.exists():
        return []
    return sorted(root.rglob(pattern))


def _mtime_allowed(path: Path, since: Optional[datetime], until: Optional[datetime]) -> bool:
    # Coarse prefilter only; exact overlap is checked on record timestamps.
    try:
        mtime = datetime.fromtimestamp(path.stat().st_mtime, tz=timezone.utc)
    except OSError:
        return True
    if since is not None and mtime < since:
        return False
    return True


# --- Claude Code -----------------------------------------------------------

def parse_claude_file(
    path: Path,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> Optional[Dict[str, Any]]:
    raw_session_id: Optional[str] = None
    cwds: List[str] = []
    models = set()
    timestamps: List[datetime] = []
    assistant_records: Dict[str, Dict[str, Any]] = {}
    recognized = 0
    line_counter = [0]

    def handle(obj: Dict[str, Any]) -> None:
        nonlocal raw_session_id, recognized
        line_counter[0] += 1
        if isinstance(obj.get("sessionId"), str) and not raw_session_id:
            raw_session_id = obj["sessionId"]
        cwd = obj.get("cwd")
        if isinstance(cwd, str) and cwd:
            cwds.append(cwd)
        ts = parse_datetime(obj.get("timestamp"))
        if ts is not None:
            timestamps.append(ts)
        obj_type = obj.get("type")
        if obj_type == "assistant":
            recognized += 1
            message = obj.get("message")
            if not isinstance(message, dict):
                message = {}
            msg_id = message.get("id")
            if not isinstance(msg_id, str) or not msg_id:
                msg_id = obj.get("uuid") if isinstance(obj.get("uuid"), str) else None
            if not msg_id:
                msg_id = "line-%d" % line_counter[0]
            model = message.get("model")
            if isinstance(model, str) and model and not model.startswith("<"):
                models.add(model)
            tool_names: List[str] = []
            content = message.get("content")
            if isinstance(content, list):
                for block in content:
                    if isinstance(block, dict) and block.get("type") == "tool_use":
                        name = block.get("name")
                        if isinstance(name, str) and name:
                            tool_names.append(name)
                        else:
                            tool_names.append("")
            usage = message.get("usage")
            existing = assistant_records.get(msg_id)
            if existing is None:
                assistant_records[msg_id] = {
                    "usage": usage if isinstance(usage, dict) else None,
                    "tool_names": tool_names,
                }
            else:
                if existing.get("usage") is None and isinstance(usage, dict):
                    existing["usage"] = usage
                if not existing.get("tool_names") and tool_names:
                    existing["tool_names"] = tool_names
        elif obj_type in ("user", "system", "summary") or isinstance(obj.get("message"), dict):
            recognized += 1

    skipped = _scan_jsonl(path, handle)
    if raw_session_id is None:
        raw_session_id = path.stem
    if not _session_matches(raw_session_id, session_filter):
        return None
    if not _cwd_matches(cwds, cwd_filter, repo_filter):
        return None
    first_dt = min(timestamps) if timestamps else None
    last_dt = max(timestamps) if timestamps else None
    if not _time_matches(first_dt, last_dt, since, until):
        return None
    if recognized == 0:
        return _unsupported_row("claude", raw_session_id, skipped)

    records = list(assistant_records.values())

    def usage_sum(extractor: Callable[[Dict[str, Any]], Optional[int]]) -> Any:
        if not records:
            return UNAVAILABLE
        total = 0
        for record in records:
            usage = record.get("usage")
            if not isinstance(usage, dict):
                return UNAVAILABLE
            value = extractor(usage)
            if value is None:
                return UNAVAILABLE
            total += value
        return total

    def extract_thinking(usage: Dict[str, Any]) -> Optional[int]:
        details = usage.get("output_tokens_details")
        if not isinstance(details, dict):
            return None
        return _dict_int(details, "thinking_tokens")

    metrics: Dict[str, Any] = {
        "model_requests": len(records),
        "input_tokens": usage_sum(lambda u: _dict_int(u, "input_tokens")),
        "cache_read_tokens": usage_sum(lambda u: _dict_int(u, "cache_read_input_tokens")),
        "cache_write_tokens": usage_sum(lambda u: _dict_int(u, "cache_creation_input_tokens")),
        "output_tokens": usage_sum(lambda u: _dict_int(u, "output_tokens")),
        "reasoning_tokens": usage_sum(extract_thinking),
        "tool_calls": sum(len(record.get("tool_names") or []) for record in records),
        "delegations": sum(
            1
            for record in records
            for name in (record.get("tool_names") or [])
            if is_delegation_tool(name)
        ),
    }
    model = ", ".join(sorted(models)) if models else None
    return _make_row("claude", raw_session_id, model, first_dt, last_dt, metrics, skipped)


def collect_claude(
    root: Optional[Path] = None,
    explicit_file: Optional[Path] = None,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> List[Dict[str, Any]]:
    files: List[Path]
    if explicit_file is not None:
        if explicit_file.is_dir():
            files = sorted(explicit_file.rglob("*.jsonl"))
        elif explicit_file.is_file():
            files = [explicit_file]
        else:
            raise UnsupportedFormat("file not found")
    else:
        root = root or (Path.home() / ".claude" / "projects")
        files = _files_for_root(root, "*.jsonl")
    rows: List[Dict[str, Any]] = []
    for path in files:
        if explicit_file is None and not _mtime_allowed(path, since, until):
            continue
        try:
            row = parse_claude_file(path, session_filter, cwd_filter, repo_filter, since, until)
        except UnsupportedFormat:
            row = None
        if row is not None:
            rows.append(row)
    return rows


# --- Codex -----------------------------------------------------------------

def parse_codex_file(
    path: Path,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> Optional[Dict[str, Any]]:
    raw_session_id: Optional[str] = None
    cwds: List[str] = []
    models = set()
    timestamps: List[datetime] = []
    recognized = 0
    token_count_events = 0
    final_total: Optional[Dict[str, Any]] = None
    token_usage_records: List[Dict[str, Any]] = []
    tool_calls = 0
    delegations = 0
    known_types = {"session_meta", "event_msg", "response_item", "token_usage_record", "turn_context", "world_state"}

    def handle(obj: Dict[str, Any]) -> None:
        nonlocal raw_session_id, recognized, token_count_events, final_total, tool_calls, delegations
        obj_type = obj.get("type")
        if obj_type in known_types:
            recognized += 1
        ts = parse_datetime(obj.get("timestamp"))
        if ts is not None:
            timestamps.append(ts)
        payload = obj.get("payload")
        if not isinstance(payload, dict):
            return
        if obj_type == "session_meta":
            for key in ("id", "session_id"):
                value = payload.get(key)
                if isinstance(value, str) and value and not raw_session_id:
                    raw_session_id = value
            cwd = payload.get("cwd")
            if isinstance(cwd, str) and cwd:
                cwds.append(cwd)
        elif obj_type == "turn_context":
            model = payload.get("model")
            if isinstance(model, str) and model and not model.startswith("<"):
                models.add(model)
        elif obj_type == "token_usage_record":
            model = payload.get("model")
            if isinstance(model, str) and model and not model.startswith("<"):
                models.add(model)
            usage = payload.get("usage")
            token_usage_records.append(usage if isinstance(usage, dict) else {})
        elif obj_type == "event_msg" and payload.get("type") == "token_count":
            token_count_events += 1
            info = payload.get("info")
            if isinstance(info, dict):
                total = info.get("total_token_usage")
                if isinstance(total, dict):
                    final_total = total
        elif obj_type == "response_item":
            payload_type = payload.get("type")
            if payload_type in CODEX_TOOL_CALL_TYPES:
                tool_calls += 1
                if is_delegation_tool(payload.get("name")):
                    delegations += 1

    skipped = _scan_jsonl(path, handle)
    if raw_session_id is None:
        raw_session_id = path.stem
    if not _session_matches(raw_session_id, session_filter):
        return None
    if not _cwd_matches(cwds, cwd_filter, repo_filter):
        return None
    first_dt = min(timestamps) if timestamps else None
    last_dt = max(timestamps) if timestamps else None
    if not _time_matches(first_dt, last_dt, since, until):
        return None
    if recognized == 0:
        return _unsupported_row("codex", raw_session_id, skipped)

    def metric_from_totals(getter: Callable[[Dict[str, Any]], Optional[int]]) -> Any:
        total_map: Optional[Dict[str, Any]] = None
        if token_count_events > 0:
            if final_total is None:
                return UNAVAILABLE
            total_map = final_total
            return getter(total_map)
        if token_usage_records:
            total = 0
            for usage in token_usage_records:
                if not isinstance(usage, dict):
                    return UNAVAILABLE
                value = getter(usage)
                if value is None:
                    return UNAVAILABLE
                total += value
            return total
        return UNAVAILABLE

    def input_non_cache(mapping: Dict[str, Any]) -> Optional[int]:
        total_input = _dict_int(mapping, "input_tokens")
        cached = _dict_int(mapping, "cached_input_tokens")
        if total_input is None or cached is None or total_input < cached:
            return None
        return total_input - cached

    if token_count_events > 0:
        model_requests: Any = token_count_events
    elif token_usage_records:
        model_requests = len(token_usage_records)
    else:
        model_requests = UNAVAILABLE

    metrics: Dict[str, Any] = {
        "model_requests": model_requests,
        "input_tokens": metric_from_totals(input_non_cache),
        "cache_read_tokens": metric_from_totals(lambda m: _dict_int(m, "cached_input_tokens")),
        "cache_write_tokens": metric_from_totals(lambda m: _dict_int(m, "cache_write_input_tokens")),
        "output_tokens": metric_from_totals(lambda m: _dict_int(m, "output_tokens")),
        "reasoning_tokens": metric_from_totals(lambda m: _dict_int(m, "reasoning_output_tokens")),
        "tool_calls": tool_calls,
        "delegations": delegations,
    }
    model = ", ".join(sorted(models)) if models else None
    return _make_row("codex", raw_session_id, model, first_dt, last_dt, metrics, skipped)


def collect_codex(
    root: Optional[Path] = None,
    explicit_file: Optional[Path] = None,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> List[Dict[str, Any]]:
    files: List[Path]
    if explicit_file is not None:
        if explicit_file.is_dir():
            files = sorted(explicit_file.rglob("*.jsonl"))
        elif explicit_file.is_file():
            files = [explicit_file]
        else:
            raise UnsupportedFormat("file not found")
    else:
        root = root or (Path.home() / ".codex" / "sessions")
        files = _files_for_root(root, "*.jsonl")
    rows: List[Dict[str, Any]] = []
    for path in files:
        if explicit_file is None and not _mtime_allowed(path, since, until):
            continue
        try:
            row = parse_codex_file(path, session_filter, cwd_filter, repo_filter, since, until)
        except UnsupportedFormat:
            row = None
        if row is not None:
            rows.append(row)
    return rows


# --- OpenCode --------------------------------------------------------------

def _sqlite_uri(path: Path) -> str:
    return path.resolve().as_uri() + "?mode=ro"


def _chunks(items: Sequence[str], size: int = 400) -> Iterator[Sequence[str]]:
    for index in range(0, len(items), size):
        yield items[index:index + size]


def _parse_opencode_model(raw: Any) -> Optional[str]:
    if not isinstance(raw, str) or not raw.strip():
        return None
    try:
        parsed = json.loads(raw)
    except (json.JSONDecodeError, ValueError):
        return raw.strip() or None
    if isinstance(parsed, dict):
        model_id = parsed.get("id") or parsed.get("model")
        if isinstance(model_id, str) and model_id:
            return model_id
    if isinstance(parsed, str) and parsed:
        return parsed
    return None


def collect_opencode(
    explicit_file: Optional[Path] = None,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> List[Dict[str, Any]]:
    db_path = explicit_file or (Path.home() / ".local" / "share" / "opencode" / "opencode.db")
    if explicit_file is not None and not db_path.is_file():
        raise UnsupportedFormat("OpenCode database not found")
    if not db_path.is_file():
        return []
    try:
        connection = sqlite3.connect(_sqlite_uri(db_path), uri=True)
    except sqlite3.Error as exc:
        raise UnsupportedFormat("OpenCode database is not readable") from exc
    connection.row_factory = sqlite3.Row
    try:
        tables = {row[0] for row in connection.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        if not {"session_v2", "session_message", "session_part"}.issubset(tables):
            raise UnsupportedFormat("OpenCode database schema is not recognized")
        rows = connection.execute(
            "SELECT id, model, tokens_input, tokens_output, tokens_reasoning, "
            "tokens_cache_read, tokens_cache_write, time_created, time_updated, directory "
            "FROM session_v2"
        ).fetchall()
        candidates: List[sqlite3.Row] = []
        for row in rows:
            raw_session_id = str(row["id"])
            if not _session_matches(raw_session_id, session_filter):
                continue
            directory = row["directory"] if isinstance(row["directory"], str) else ""
            if not _cwd_matches([directory] if directory else [], cwd_filter, repo_filter):
                continue
            candidates.append(row)
        ids = [str(row["id"]) for row in candidates]
        message_stats: Dict[str, Tuple[int, Optional[int], Optional[int]]] = {}
        tool_counts: Dict[str, int] = {}
        delegation_counts: Dict[str, int] = {}
        for chunk in _chunks(ids):
            marks = ",".join("?" for _ in chunk)
            query = (
                "SELECT session_id, "
                "SUM(CASE WHEN type IN ('assistant','compaction') THEN 1 ELSE 0 END) AS requests, "
                "MIN(time_created) AS first_ms, MAX(time_updated) AS last_ms "
                "FROM session_message WHERE session_id IN (%s) GROUP BY session_id" % marks
            )
            for stat in connection.execute(query, list(chunk)):
                message_stats[str(stat["session_id"])] = (
                    as_int(stat["requests"]) or 0,
                    as_int(stat["first_ms"]),
                    as_int(stat["last_ms"]),
                )
            try:
                tool_query = (
                    "SELECT session_id, json_extract(data, '$.name') AS tool_name "
                    "FROM session_part WHERE type='tool' AND session_id IN (%s)" % marks
                )
                tool_rows = list(connection.execute(tool_query, list(chunk)))
                for tool_row in tool_rows:
                    sid = str(tool_row["session_id"])
                    tool_counts[sid] = tool_counts.get(sid, 0) + 1
                    if is_delegation_tool(tool_row["tool_name"]):
                        delegation_counts[sid] = delegation_counts.get(sid, 0) + 1
            except sqlite3.Error:
                fallback_query = (
                    "SELECT session_id, data FROM session_part WHERE type='tool' AND session_id IN (%s)" % marks
                )
                for tool_row in connection.execute(fallback_query, list(chunk)):
                    sid = str(tool_row["session_id"])
                    tool_counts[sid] = tool_counts.get(sid, 0) + 1
                    try:
                        part = json.loads(tool_row["data"]) if tool_row["data"] else {}
                    except (json.JSONDecodeError, ValueError):
                        part = {}
                    if isinstance(part, dict) and is_delegation_tool(part.get("name")):
                        delegation_counts[sid] = delegation_counts.get(sid, 0) + 1

        results: List[Dict[str, Any]] = []
        for row in candidates:
            raw_session_id = str(row["id"])
            stat = message_stats.get(raw_session_id)
            first_ms = stat[1] if stat and stat[1] is not None else as_int(row["time_created"])
            last_ms = stat[2] if stat and stat[2] is not None else as_int(row["time_updated"])
            first_dt = epoch_ms_to_datetime(first_ms)
            last_dt = epoch_ms_to_datetime(last_ms)
            if not _time_matches(first_dt, last_dt, since, until):
                continue
            tokens = {
                "input_tokens": as_int(row["tokens_input"]),
                "cache_read_tokens": as_int(row["tokens_cache_read"]),
                "cache_write_tokens": as_int(row["tokens_cache_write"]),
                "output_tokens": as_int(row["tokens_output"]),
                "reasoning_tokens": as_int(row["tokens_reasoning"]),
            }
            metrics: Dict[str, Any] = {
                "model_requests": stat[0] if stat else 0,
                "input_tokens": tokens["input_tokens"] if tokens["input_tokens"] is not None else UNAVAILABLE,
                "cache_read_tokens": tokens["cache_read_tokens"] if tokens["cache_read_tokens"] is not None else UNAVAILABLE,
                "cache_write_tokens": tokens["cache_write_tokens"] if tokens["cache_write_tokens"] is not None else UNAVAILABLE,
                "output_tokens": tokens["output_tokens"] if tokens["output_tokens"] is not None else UNAVAILABLE,
                "reasoning_tokens": tokens["reasoning_tokens"] if tokens["reasoning_tokens"] is not None else UNAVAILABLE,
                "tool_calls": tool_counts.get(raw_session_id, 0),
                "delegations": delegation_counts.get(raw_session_id, 0),
            }
            results.append(
                _make_row(
                    "opencode",
                    raw_session_id,
                    _parse_opencode_model(row["model"]),
                    first_dt,
                    last_dt,
                    metrics,
                    0,
                )
            )
        return results
    finally:
        connection.close()


# --- Muse Code -------------------------------------------------------------

def _walk_string_fields(obj: Any, wanted: set, found: List[str], depth: int = 0) -> None:
    if depth > 6:
        return
    if isinstance(obj, dict):
        for key, value in obj.items():
            if key in wanted and isinstance(value, str) and value:
                found.append(value)
            if isinstance(value, (dict, list)):
                _walk_string_fields(value, wanted, found, depth + 1)
    elif isinstance(obj, list):
        for value in obj[:20]:
            if isinstance(value, (dict, list)):
                _walk_string_fields(value, wanted, found, depth + 1)


def _walk_tool_names(obj: Any, found: List[str], depth: int = 0) -> None:
    if depth > 6:
        return
    if isinstance(obj, dict):
        value = obj.get("tool_name")
        if isinstance(value, str) and value:
            found.append(value)
        for child in obj.values():
            if isinstance(child, (dict, list)):
                _walk_tool_names(child, found, depth + 1)
    elif isinstance(obj, list):
        for child in obj[:20]:
            if isinstance(child, (dict, list)):
                _walk_tool_names(child, found, depth + 1)


def parse_muse_file(
    path: Path,
    index_meta: Optional[Dict[str, Any]] = None,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> Optional[Dict[str, Any]]:
    index_meta = index_meta or {}
    raw_session_id = index_meta.get("session_id") or path.parent.name
    cwds: List[str] = []
    workspace_root = index_meta.get("workspace_root")
    if isinstance(workspace_root, str) and workspace_root:
        cwds.append(workspace_root)
    models = set()
    timestamps: List[datetime] = []
    usage_events: List[Dict[str, Any]] = []
    tool_calls = 0
    delegations = 0
    recognized = 0
    seen_event_ids = set()
    seen_tool_ids = set()

    def handle(obj: Dict[str, Any]) -> None:
        nonlocal recognized, tool_calls, delegations
        is_known = any(key in obj for key in ("record_type", "payload_type", "retained_frame", "retained_marker"))
        if not is_known:
            return
        recognized += 1
        recorded_at = epoch_us_to_datetime(obj.get("recorded_at"))
        if recorded_at is not None:
            timestamps.append(recorded_at)
        found_paths: List[str] = []
        _walk_string_fields(obj, {"workspace_root", "cwd"}, found_paths)
        cwds.extend(found_paths)
        event_id = obj.get("id")
        payload = obj.get("payload")
        if isinstance(payload, dict):
            event = payload.get("event")
            if isinstance(event, dict) and event.get("kind") == "model_completed":
                key_to_dedupe = event_id if isinstance(event_id, str) else None
                if key_to_dedupe is None or key_to_dedupe not in seen_event_ids:
                    if key_to_dedupe is not None:
                        seen_event_ids.add(key_to_dedupe)
                    model = event.get("model")
                    if isinstance(model, str) and model:
                        models.add(model)
                    usage_events.append(event)
        if obj.get("payload_type") == "tool_batch.effect.started":
            key_to_dedupe = event_id if isinstance(event_id, str) else None
            if key_to_dedupe is None or key_to_dedupe not in seen_tool_ids:
                if key_to_dedupe is not None:
                    seen_tool_ids.add(key_to_dedupe)
                names: List[str] = []
                _walk_tool_names(payload, names)
                unique_names = list(dict.fromkeys(names))
                tool_calls += len(unique_names) if unique_names else 1
                delegations += sum(1 for name in unique_names if is_delegation_tool(name))

    skipped = _scan_jsonl(path, handle)
    if not _session_matches(raw_session_id, session_filter):
        return None
    if not _cwd_matches(cwds, cwd_filter, repo_filter):
        return None
    first_dt = min(timestamps) if timestamps else None
    last_dt = max(timestamps) if timestamps else None
    if first_dt is None and index_meta.get("created_at_us") is not None:
        first_dt = epoch_us_to_datetime(index_meta.get("created_at_us"))
    if last_dt is None and index_meta.get("updated_at_us") is not None:
        last_dt = epoch_us_to_datetime(index_meta.get("updated_at_us"))
    if not _time_matches(first_dt, last_dt, since, until):
        return None
    if recognized == 0:
        return _unsupported_row("muse", raw_session_id, skipped)

    def usage_sum(extractor: Callable[[Dict[str, Any]], Optional[int]]) -> Any:
        if not usage_events:
            return UNAVAILABLE
        total = 0
        for event in usage_events:
            usage = event.get("usage")
            if not isinstance(usage, dict):
                return UNAVAILABLE
            value = extractor(usage)
            if value is None:
                return UNAVAILABLE
            total += value
        return total

    def input_non_cache(usage: Dict[str, Any]) -> Optional[int]:
        total_input = _dict_int(usage, "input_tokens")
        cached = _dict_int(usage, "cached_tokens")
        if total_input is None or cached is None or total_input < cached:
            return None
        return total_input - cached

    fallback_model = index_meta.get("model_id")
    if not models and isinstance(fallback_model, str) and fallback_model:
        models.add(fallback_model)
    metrics: Dict[str, Any] = {
        "model_requests": len(usage_events),
        "input_tokens": usage_sum(input_non_cache),
        "cache_read_tokens": usage_sum(lambda u: _dict_int(u, "cache_read_tokens")),
        "cache_write_tokens": usage_sum(lambda u: _dict_int(u, "cache_write_tokens")),
        "output_tokens": usage_sum(lambda u: _dict_int(u, "output_tokens")),
        "reasoning_tokens": usage_sum(lambda u: _dict_int(u, "reasoning_tokens")),
        "tool_calls": tool_calls,
        "delegations": delegations,
    }
    model = ", ".join(sorted(models)) if models else None
    return _make_row("muse", raw_session_id, model, first_dt, last_dt, metrics, skipped)


def collect_muse(
    root: Optional[Path] = None,
    explicit_file: Optional[Path] = None,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> List[Dict[str, Any]]:
    if explicit_file is not None:
        path = explicit_file
        if path.is_dir():
            path = path / "session.jsonl"
        if not path.is_file():
            raise UnsupportedFormat("Muse session file not found")
        row = parse_muse_file(path, None, session_filter, cwd_filter, repo_filter, since, until)
        return [row] if row is not None else []

    root = root or (Path.home() / ".local" / "share" / "muse")
    index_db = root / "session-index.db"
    metas: List[Dict[str, Any]] = []
    if index_db.is_file():
        try:
            connection = sqlite3.connect(_sqlite_uri(index_db), uri=True)
            connection.row_factory = sqlite3.Row
            try:
                tables = {row[0] for row in connection.execute("SELECT name FROM sqlite_master WHERE type='table'")}
                if "sessions" in tables:
                    columns = {row[1] for row in connection.execute("PRAGMA table_info(sessions)")}
                    wanted = [
                        name
                        for name in (
                            "session_id",
                            "session_log_path",
                            "workspace_root",
                            "provider_id",
                            "model_id",
                            "created_at_us",
                            "updated_at_us",
                            "prompt_count",
                            "status",
                            "layout",
                        )
                        if name in columns
                    ]
                    if wanted:
                        query = "SELECT %s FROM sessions ORDER BY updated_at_us DESC" % ", ".join(wanted)
                        for row in connection.execute(query):
                            metas.append({key: row[key] for key in wanted})
            finally:
                connection.close()
        except sqlite3.Error as exc:
            raise UnsupportedFormat("Muse index database is not readable") from exc
    if not metas:
        for path in _files_for_root(root / "sessions", "session.jsonl"):
            if "local-tracing" in path.parts:
                continue
            metas.append({"session_log_path": str(path)})

    rows: List[Dict[str, Any]] = []
    for meta in metas:
        raw_session_id = meta.get("session_id")
        log_path_value = meta.get("session_log_path")
        if not isinstance(log_path_value, str) and raw_session_id:
            candidate = root / "sessions"
            matches = list(candidate.rglob(str(raw_session_id) + "/session.jsonl"))
            log_path_value = str(matches[0]) if matches else None
        if not isinstance(log_path_value, str):
            continue
        path = Path(log_path_value)
        if not path.is_file():
            continue
        workspace_root = meta.get("workspace_root") if isinstance(meta.get("workspace_root"), str) else None
        if not _session_matches(raw_session_id or path.parent.name, session_filter):
            continue
        if not _cwd_matches([workspace_root] if workspace_root else [], cwd_filter, repo_filter):
            # An explicit session file can still supply cwd in its events; only skip
            # here for index rows whose metadata lacks a matching workspace.
            if cwd_filter or repo_filter:
                continue
        meta_first = epoch_us_to_datetime(meta.get("created_at_us"))
        meta_last = epoch_us_to_datetime(meta.get("updated_at_us"))
        if explicit_file is None and (since is not None or until is not None):
            if not _time_matches(meta_first, meta_last, since, until):
                continue
        try:
            row = parse_muse_file(path, meta, session_filter, cwd_filter, repo_filter, since, until)
        except UnsupportedFormat:
            row = None
        if row is not None:
            rows.append(row)
    return rows


# --- Antigravity -----------------------------------------------------------

def collect_antigravity(
    explicit_file: Optional[Path] = None,
    session_filter: Optional[str] = None,
    cwd_filter: Optional[str] = None,
    repo_filter: Optional[str] = None,
    since: Optional[datetime] = None,
    until: Optional[datetime] = None,
) -> List[Dict[str, Any]]:
    if explicit_file is not None:
        db_paths = [explicit_file]
    else:
        home = Path.home()
        db_paths = [
            home / ".gemini" / "antigravity" / "conversation_summaries.db",
            home / ".gemini" / "antigravity-acp" / "conversation_summaries.db",
        ]
    rows: List[Dict[str, Any]] = []
    seen_ids = set()
    for db_path in db_paths:
        if not db_path.is_file():
            if explicit_file is not None:
                raise UnsupportedFormat("Antigravity summaries database not found")
            continue
        try:
            connection = sqlite3.connect(_sqlite_uri(db_path), uri=True)
        except sqlite3.Error as exc:
            raise UnsupportedFormat("Antigravity summaries database is not readable") from exc
        connection.row_factory = sqlite3.Row
        try:
            tables = {row[0] for row in connection.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            if "conversation_summaries" not in tables:
                raise UnsupportedFormat("Antigravity summaries schema is not recognized")
            columns = {row[1] for row in connection.execute("PRAGMA table_info(conversation_summaries)")}
            wanted = [
                name
                for name in (
                    "conversation_id",
                    "workspace_uris",
                    "last_modified_time",
                    "last_user_input_time",
                )
                if name in columns
            ]
            query = "SELECT %s FROM conversation_summaries" % (", ".join(wanted) if wanted else "rowid AS conversation_id")
            for row in connection.execute(query):
                raw_session_id = str(row["conversation_id"]) if "conversation_id" in row.keys() else "unknown"
                if raw_session_id in seen_ids:
                    continue
                seen_ids.add(raw_session_id)
                if not _session_matches(raw_session_id, session_filter):
                    continue
                workspace = str(row["workspace_uris"] or "") if "workspace_uris" in row.keys() else ""
                if cwd_filter or repo_filter:
                    if not _cwd_matches([workspace] if workspace else [], cwd_filter, repo_filter):
                        if cwd_filter:
                            norm_cwd = _normalized_path(cwd_filter).casefold()
                            if norm_cwd not in _normalized_path(workspace).casefold():
                                continue
                        if repo_filter and repo_filter.casefold() not in workspace.casefold():
                            continue
                last_dt = None
                for field in ("last_modified_time", "last_user_input_time"):
                    if field in row.keys():
                        candidate = parse_datetime(row[field])
                        if candidate is not None and (last_dt is None or candidate > last_dt):
                            last_dt = candidate
                if not _time_matches(None, last_dt, since, until):
                    continue
                # Local Antigravity records expose only conversation summaries here;
                # step blobs are opaque binary blobs and token fields are not exposed.
                rows.append(_make_row("antigravity", raw_session_id, None, None, last_dt, {}, 0))
        finally:
            connection.close()
    return rows


DEFAULT_COLLECTORS = {
    "claude": collect_claude,
    "codex": collect_codex,
    "opencode": collect_opencode,
    "muse": collect_muse,
    "antigravity": collect_antigravity,
}
