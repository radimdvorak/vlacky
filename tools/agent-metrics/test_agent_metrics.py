#!/usr/bin/env python3
"""Offline synthetic-fixture tests for tools/agent-metrics (no real transcripts)."""
from __future__ import annotations

import contextlib
import io
import json
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import agent_metrics  # noqa: E402
import clients  # noqa: E402


def write_lines(path: Path, lines) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        for line in lines:
            if isinstance(line, (dict, list)):
                handle.write(json.dumps(line, ensure_ascii=False) + "\n")
            else:
                handle.write(str(line) + "\n")


def run_cli(arguments):
    output = io.StringIO()
    with contextlib.redirect_stdout(output):
        code = agent_metrics.main(arguments)
    return code, output.getvalue()


class AgentMetricsTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = tempfile.TemporaryDirectory(prefix="vlacky-agent-metrics-test-")
        self.root = Path(self._temp.name)

    def tearDown(self) -> None:
        self._temp.cleanup()

    def _claude_fixture(self) -> Path:
        path = self.root / "claude.jsonl"
        lines = [
            {"type": "user", "sessionId": "ses-claude-fixture-001", "cwd": "C:\\work\\vlacky",
             "timestamp": "2026-12-15T10:00:00Z",
             "message": {"role": "user", "content": "SECRET_PROMPT_TEXT contact a@b.cz"}},
            {"type": "assistant", "sessionId": "ses-claude-fixture-001", "cwd": "C:\\work\\vlacky",
             "timestamp": "2026-12-15T10:00:01Z",
             "message": {"id": "msg_fixture_1", "model": "claude-sonnet-5-5", "role": "assistant",
                         "usage": {"input_tokens": 100, "cache_creation_input_tokens": 20,
                                   "cache_read_input_tokens": 30, "output_tokens": 10,
                                   "output_tokens_details": {"thinking_tokens": 4}},
                         "content": [{"type": "text", "text": "SECRET_ASSISTANT_TEXT"},
                                     {"type": "tool_use", "name": "Task"},
                                     {"type": "tool_use", "name": "Read"}]}},
            {"type": "assistant", "sessionId": "ses-claude-fixture-001", "cwd": "C:\\work\\vlacky",
             "timestamp": "2026-12-15T10:00:01Z",
             "message": {"id": "msg_fixture_1", "model": "claude-sonnet-5-5", "role": "assistant",
                         "usage": {"input_tokens": 100, "cache_creation_input_tokens": 20,
                                   "cache_read_input_tokens": 30, "output_tokens": 10,
                                   "output_tokens_details": {"thinking_tokens": 4}},
                         "content": [{"type": "tool_use", "name": "Task"},
                                     {"type": "tool_use", "name": "Read"}]}},
            {"type": "assistant", "sessionId": "ses-claude-fixture-001", "cwd": "C:\\work\\vlacky",
             "timestamp": "2026-12-15T10:00:05Z",
             "message": {"id": "msg_fixture_2", "model": "claude-sonnet-5-5", "role": "assistant",
                         "usage": {"input_tokens": 200, "cache_creation_input_tokens": 5,
                                   "cache_read_input_tokens": 40, "output_tokens": 20,
                                   "output_tokens_details": {"thinking_tokens": 6}},
                         "content": [{"type": "tool_use", "name": "Agent"}]}},
            '{"type": "assistant", "message": {',
            '"truncated non-object"',
        ]
        write_lines(path, lines)
        return path

    def test_claude_dedup_tokens_tools_and_skipped_lines(self) -> None:
        path = self._claude_fixture()
        row = clients.parse_claude_file(path)
        self.assertIsNotNone(row)
        assert row is not None
        self.assertEqual(row["status"], "ok")
        self.assertEqual(row["client"], "claude")
        self.assertEqual(row["model"], "claude-sonnet-5-5")
        self.assertEqual(row["model_requests"], 2)
        self.assertEqual(row["input_tokens"], 300)
        self.assertEqual(row["cache_read_tokens"], 70)
        self.assertEqual(row["cache_write_tokens"], 25)
        self.assertEqual(row["output_tokens"], 30)
        self.assertEqual(row["reasoning_tokens"], 10)
        self.assertEqual(row["tool_calls"], 3)
        self.assertEqual(row["delegations"], 2)
        self.assertEqual(row["wall_clock_seconds"], 5.0)
        self.assertEqual(row["skipped_invalid_lines"], 2)
        self.assertEqual(row["session"], clients.hash_session_id("ses-claude-fixture-001"))
        self.assertNotIn("ses-claude-fixture-001", json.dumps(row))

    def test_missing_usage_fields_are_unavailable_not_zero(self) -> None:
        path = self.root / "claude-missing.jsonl"
        write_lines(path, [
            {"type": "assistant", "sessionId": "ses-missing", "cwd": "C:\\work\\other",
             "timestamp": "2026-12-15T10:00:00Z",
             "message": {"id": "msg_missing", "model": "claude-sonnet-5-5",
                         "usage": {"input_tokens": 7},
                         "content": [{"type": "tool_use", "name": "Read"}]}},
            {"type": "assistant", "sessionId": "ses-missing", "cwd": "C:\\work\\other",
             "timestamp": "2026-12-15T10:00:01Z",
             "message": {"id": "msg_no_usage", "model": "claude-sonnet-5-5",
                         "content": []}},
        ])
        row = clients.parse_claude_file(path)
        assert row is not None
        self.assertEqual(row["model_requests"], 2)
        self.assertEqual(row["input_tokens"], "unavailable")  # second message lacks usage
        self.assertEqual(row["cache_read_tokens"], "unavailable")
        self.assertEqual(row["cache_write_tokens"], "unavailable")
        self.assertEqual(row["output_tokens"], "unavailable")
        self.assertEqual(row["reasoning_tokens"], "unavailable")
        self.assertEqual(row["tool_calls"], 1)
        self.assertEqual(row["delegations"], 0)
        # A single request with only input_tokens proves unavailable, never 0.
        path2 = self.root / "claude-partial-usage.jsonl"
        write_lines(path2, [
            {"type": "assistant", "sessionId": "ses-partial", "timestamp": "2026-12-15T10:00:00Z",
             "message": {"id": "msg_partial", "model": "claude-sonnet-5-5", "usage": {"input_tokens": 7}, "content": []}},
        ])
        row2 = clients.parse_claude_file(path2)
        assert row2 is not None
        self.assertEqual(row2["input_tokens"], 7)
        self.assertEqual(row2["cache_read_tokens"], "unavailable")
        self.assertEqual(row2["output_tokens"], "unavailable")
        self.assertEqual(row2["reasoning_tokens"], "unavailable")

    def test_codex_token_count_tools_and_missing_field(self) -> None:
        path = self.root / "codex.jsonl"
        write_lines(path, [
            {"type": "session_meta", "timestamp": "2026-12-15T11:00:00Z",
             "payload": {"id": "codex-thread-fixture", "cwd": "D:\\work\\vlacky"}},
            {"type": "turn_context", "timestamp": "2026-12-15T11:00:01Z", "payload": {"model": "gpt-6.2-sol"}},
            {"type": "token_usage_record", "timestamp": "2026-12-15T11:00:02Z",
             "payload": {"model": "gpt-6.2-sol", "usage": {"input_tokens": 1000, "cached_input_tokens": 200,
                         "cache_write_input_tokens": 50, "output_tokens": 100, "reasoning_output_tokens": 30}}},
            {"type": "event_msg", "timestamp": "2026-12-15T11:00:02Z",
             "payload": {"type": "token_count", "info": {"total_token_usage": {
                 "input_tokens": 1000, "cached_input_tokens": 200, "cache_write_input_tokens": 50,
                 "output_tokens": 100, "reasoning_output_tokens": 30}}}},
            {"type": "event_msg", "timestamp": "2026-12-15T11:00:10Z",
             "payload": {"type": "token_count", "info": {"total_token_usage": {
                 "input_tokens": 1500, "cached_input_tokens": 400, "cache_write_input_tokens": 20,
                 "output_tokens": 160, "reasoning_output_tokens": 40}}}},
            {"type": "response_item", "timestamp": "2026-12-15T11:00:03Z",
             "payload": {"type": "custom_tool_call", "name": "exec"}},
            {"type": "response_item", "timestamp": "2026-12-15T11:00:04Z",
             "payload": {"type": "function_call", "name": "spawn_agent"}},
            {"type": "response_item", "timestamp": "2026-12-15T11:00:05Z",
             "payload": {"type": "function_call", "name": "wait"}},
            '{"type":"response_item",',
        ])
        row = clients.parse_codex_file(path)
        assert row is not None
        self.assertEqual(row["status"], "ok")
        self.assertEqual(row["model"], "gpt-6.2-sol")
        self.assertEqual(row["model_requests"], 2)
        self.assertEqual(row["input_tokens"], 1100)  # 1500 total input minus 400 cached
        self.assertEqual(row["cache_read_tokens"], 400)
        self.assertEqual(row["cache_write_tokens"], 20)
        self.assertEqual(row["output_tokens"], 160)
        self.assertEqual(row["reasoning_tokens"], 40)
        self.assertEqual(row["tool_calls"], 3)
        self.assertEqual(row["delegations"], 1)
        self.assertEqual(row["wall_clock_seconds"], 10.0)
        self.assertEqual(row["skipped_invalid_lines"], 1)

        missing = self.root / "codex-missing.jsonl"
        write_lines(missing, [
            {"type": "session_meta", "timestamp": "2026-12-15T11:00:00Z", "payload": {"id": "codex-missing"}},
            {"type": "event_msg", "timestamp": "2026-12-15T11:00:01Z",
             "payload": {"type": "token_count", "info": {"total_token_usage": {
                 "input_tokens": 100, "cached_input_tokens": 10, "output_tokens": 5, "reasoning_output_tokens": 1}}}},
        ])
        row2 = clients.parse_codex_file(missing)
        assert row2 is not None
        self.assertEqual(row2["input_tokens"], 90)
        self.assertEqual(row2["output_tokens"], 5)
        self.assertEqual(row2["reasoning_tokens"], 1)
        self.assertEqual(row2["cache_write_tokens"], "unavailable")

    def _opencode_db(self) -> Path:
        db = self.root / "opencode.db"
        con = sqlite3.connect(str(db))
        try:
            con.executescript("""
                CREATE TABLE session_v2 (
                    id TEXT PRIMARY KEY, model TEXT, tokens_input INTEGER, tokens_output INTEGER,
                    tokens_reasoning INTEGER, tokens_cache_read INTEGER, tokens_cache_write INTEGER,
                    time_created INTEGER, time_updated INTEGER, directory TEXT
                );
                CREATE TABLE session_message (
                    id TEXT, session_id TEXT, type TEXT, time_created INTEGER, time_updated INTEGER, data TEXT
                );
                CREATE TABLE session_part (
                    message_id TEXT, session_id TEXT, type TEXT, data TEXT
                );
            """)
            con.execute(
                "INSERT INTO session_v2 VALUES (?,?,?,?,?,?,?,?,?,?)",
                ("ses_opencode_fixture", '{"id":"deepseek-v4.1-flash","providerID":"x"}', 500, 60, 70, 80, 90,
                 1797328800000, 1797328810000, "C:\\work\\vlacky"),
            )
            con.execute(
                "INSERT INTO session_v2 VALUES (?,?,?,?,?,?,?,?,?,?)",
                ("ses_opencode_missing", '{"id":"deepseek-v4.1-flash"}', None, None, None, None, None,
                 1797328820000, 1797328830000, "C:\\work\\vlacky"),
            )
            con.execute(
                "INSERT INTO session_v2 VALUES (?,?,?,?,?,?,?,?,?,?)",
                ("ses_opencode_other", '{"id":"glm-5.4"}', 1, 2, 3, 4, 5,
                 1797328840000, 1797328850000, "C:\\work\\other"),
            )
            for idx, msg_type in enumerate(("assistant", "assistant", "assistant", "compaction"), start=1):
                con.execute(
                    "INSERT INTO session_message VALUES (?,?,?,?,?,?)",
                    ("m%d" % idx, "ses_opencode_fixture", msg_type, 1797328800000 + idx * 1000,
                     1797328800500 + idx * 1000, "{}"),
                )
            con.execute("INSERT INTO session_message VALUES (?,?,?,?,?,?)",
                        ("m_missing", "ses_opencode_missing", "assistant", 1797328820000, 1797328820500, "{}"))
            con.execute("INSERT INTO session_message VALUES (?,?,?,?,?,?)",
                        ("m_other", "ses_opencode_other", "assistant", 1797328840000, 1797328840500, "{}"))
            for idx, name in enumerate(("shell", "shell", "subagent", "task"), start=1):
                con.execute("INSERT INTO session_part VALUES (?,?,?,?)",
                            ("p%d" % idx, "ses_opencode_fixture", "tool", json.dumps({"name": name})))
            con.commit()
        finally:
            con.close()
        return db

    def test_opencode_sqlite_tokens_tools_missing_and_filters(self) -> None:
        db = self._opencode_db()
        rows = clients.collect_opencode(explicit_file=db)
        by_hash = {row["session"]: row for row in rows}
        ok = by_hash[clients.hash_session_id("ses_opencode_fixture")]
        self.assertEqual(ok["status"], "ok")
        self.assertEqual(ok["model"], "deepseek-v4.1-flash")
        self.assertEqual(ok["model_requests"], 4)
        self.assertEqual(ok["input_tokens"], 500)
        self.assertEqual(ok["output_tokens"], 60)
        self.assertEqual(ok["reasoning_tokens"], 70)
        self.assertEqual(ok["cache_read_tokens"], 80)
        self.assertEqual(ok["cache_write_tokens"], 90)
        self.assertEqual(ok["tool_calls"], 4)
        self.assertEqual(ok["delegations"], 2)
        missing = by_hash[clients.hash_session_id("ses_opencode_missing")]
        self.assertEqual(missing["input_tokens"], "unavailable")
        self.assertEqual(missing["cache_read_tokens"], "unavailable")
        self.assertEqual(missing["output_tokens"], "unavailable")
        self.assertEqual(missing["reasoning_tokens"], "unavailable")
        self.assertEqual(missing["cache_write_tokens"], "unavailable")
        repo_rows = clients.collect_opencode(explicit_file=db, repo_filter="vlacky")
        self.assertEqual(len(repo_rows), 2)
        self.assertTrue(all(row["session"] != clients.hash_session_id("ses_opencode_other") for row in repo_rows))
        session_rows = clients.collect_opencode(explicit_file=db, session_filter="ses_opencode_missing")
        self.assertEqual(len(session_rows), 1)
        aggregated = agent_metrics.aggregate_rows(repo_rows)
        self.assertEqual(aggregated["metrics"]["input_tokens"]["status"], "partial")
        self.assertEqual(aggregated["metrics"]["input_tokens"]["sum"], 500)
        self.assertEqual(aggregated["metrics"]["input_tokens"]["available_sessions"], 1)
        self.assertEqual(aggregated["metrics"]["input_tokens"]["unavailable_sessions"], 1)

    def _muse_root(self) -> Path:
        root = self.root / "muse"
        root.mkdir(parents=True, exist_ok=True)
        ok_dir = root / "sessions" / "2026" / "12" / "15" / "muse-ok"
        missing_dir = root / "sessions" / "2026" / "12" / "15" / "muse-missing"
        ok_file = ok_dir / "session.jsonl"
        missing_file = missing_dir / "session.jsonl"
        write_lines(ok_file, [
            {"retained_marker": "frame", "retained_frame": "session_permission_transaction",
             "recorded_at": 1797328800000000},
            {"record_type": "event", "id": "evt1", "payload_type": "runtime.session",
             "recorded_at": 1797328801000000,
             "payload": {"event": {"kind": "model_completed", "model": "muse-ember-1.1",
                         "usage": {"input_tokens": 100, "cached_tokens": 40, "cache_read_tokens": 40,
                                   "cache_write_tokens": 5, "output_tokens": 10, "reasoning_tokens": 3}}}},
            {"record_type": "event", "id": "evt1", "payload_type": "runtime.session",
             "recorded_at": 1797328801000000,
             "payload": {"event": {"kind": "model_completed", "model": "muse-ember-1.1",
                         "usage": {"input_tokens": 100, "cached_tokens": 40, "cache_read_tokens": 40,
                                   "cache_write_tokens": 5, "output_tokens": 10, "reasoning_tokens": 3}}}},
            {"record_type": "event", "id": "evt2", "payload_type": "runtime.session",
             "recorded_at": 1797328802000000,
             "payload": {"event": {"kind": "model_completed", "model": "muse-ember-1.1",
                         "usage": {"input_tokens": 200, "cached_tokens": 100, "cache_read_tokens": 100,
                                   "cache_write_tokens": 0, "output_tokens": 20, "reasoning_tokens": 7}}}},
            {"record_type": "event", "id": "tool1", "payload_type": "tool_batch.effect.started",
             "recorded_at": 1797328801500000, "payload": {"tool_name": "powershell"}},
            {"record_type": "event", "id": "tool2", "payload_type": "tool_batch.effect.started",
             "recorded_at": 1797328801600000, "payload": {"tool_name": "Task"}},
            '{"record_type":"event", broken',
        ])
        write_lines(missing_file, [
            {"retained_marker": "frame", "retained_frame": "x", "recorded_at": 1797328860000000},
            {"record_type": "event", "id": "m1", "payload_type": "runtime.session",
             "recorded_at": 1797328861000000,
             "payload": {"event": {"kind": "model_completed", "model": "muse-ember-1.1",
                         "usage": {"input_tokens": 50, "cached_tokens": 10, "cache_read_tokens": 10,
                                   "cache_write_tokens": 0, "reasoning_tokens": 2}}}},
        ])
        index_db = root / "session-index.db"
        con = sqlite3.connect(str(index_db))
        try:
            con.executescript("""
                CREATE TABLE sessions (
                    session_id TEXT, session_log_path TEXT, workspace_root TEXT,
                    provider_id TEXT, model_id TEXT, created_at_us INTEGER, updated_at_us INTEGER,
                    prompt_count INTEGER, status TEXT, layout TEXT
                );
            """)
            con.execute("INSERT INTO sessions VALUES (?,?,?,?,?,?,?,?,?,?)",
                        ("muse-ok", str(ok_file), "C:\\work\\vlacky", "meta", "muse-ember-1.0",
                         1797328790000000, 1797328803000000, 1, "valid", "session_jsonl"))
            con.execute("INSERT INTO sessions VALUES (?,?,?,?,?,?,?,?,?,?)",
                        ("muse-missing", str(missing_file), "C:\\work\\vlacky", "meta", "muse-ember-1.0",
                         1797328850000000, 1797328862000000, 1, "valid", "session_jsonl"))
            con.commit()
        finally:
            con.close()
        return root

    def test_muse_session_jsonl_tokens_tools_and_missing_field(self) -> None:
        root = self._muse_root()
        rows = clients.collect_muse(root=root, repo_filter="vlacky")
        by_hash = {row["session"]: row for row in rows}
        ok = by_hash[clients.hash_session_id("muse-ok")]
        self.assertEqual(ok["status"], "ok")
        self.assertEqual(ok["model"], "muse-ember-1.1")
        self.assertEqual(ok["model_requests"], 2)
        self.assertEqual(ok["input_tokens"], 160)  # (100-40) + (200-100)
        self.assertEqual(ok["cache_read_tokens"], 140)
        self.assertEqual(ok["cache_write_tokens"], 5)
        self.assertEqual(ok["output_tokens"], 30)
        self.assertEqual(ok["reasoning_tokens"], 10)
        self.assertEqual(ok["tool_calls"], 2)
        self.assertEqual(ok["delegations"], 1)
        self.assertEqual(ok["skipped_invalid_lines"], 1)
        self.assertEqual(ok["first_timestamp"], "2026-12-15T10:00:00.000Z")
        self.assertEqual(ok["last_timestamp"], "2026-12-15T10:00:02.000Z")
        missing = by_hash[clients.hash_session_id("muse-missing")]
        self.assertEqual(missing["output_tokens"], "unavailable")
        self.assertEqual(missing["cache_write_tokens"], 0)
        self.assertEqual(missing["input_tokens"], 40)
        # Direct file mode and repo filter (no metadata workspace) still parse.
        direct = clients.collect_muse(explicit_file=root / "sessions/2026/12/15/muse-ok/session.jsonl")
        self.assertEqual(len(direct), 1)
        self.assertEqual(direct[0]["model_requests"], 2)

    def test_antigravity_summaries_are_unavailable_not_zero(self) -> None:
        db = self.root / "ag_summaries.db"
        con = sqlite3.connect(str(db))
        try:
            con.executescript("""
                CREATE TABLE conversation_summaries (
                    conversation_id TEXT, workspace_uris TEXT, last_modified_time TEXT,
                    last_user_input_time TEXT, step_count INTEGER
                );
            """)
            con.execute("INSERT INTO conversation_summaries VALUES (?,?,?,?,?)",
                        ("ag-fixture-1", '["file:///C:/work/vlacky"]',
                         "2026-12-15T10:00:20.3385993+00:00", "2026-12-15T10:00:09.2150291+00:00", 85))
            con.commit()
        finally:
            con.close()
        rows = clients.collect_antigravity(explicit_file=db)
        self.assertEqual(len(rows), 1)
        row = rows[0]
        self.assertEqual(row["status"], "ok")
        self.assertEqual(row["client"], "antigravity")
        self.assertEqual(row["session"], clients.hash_session_id("ag-fixture-1"))
        self.assertEqual(row["model"], "unavailable")
        self.assertEqual(row["first_timestamp"], "unavailable")
        self.assertEqual(row["last_timestamp"], "2026-12-15T10:00:20.338Z")
        self.assertEqual(row["wall_clock_seconds"], "unavailable")
        for metric in ("model_requests", "input_tokens", "cache_read_tokens", "cache_write_tokens",
                       "output_tokens", "reasoning_tokens", "tool_calls", "delegations"):
            self.assertEqual(row[metric], "unavailable")

    def test_unknown_format_is_unsupported_and_privacy_filtered(self) -> None:
        unknown = self.root / "unknown.jsonl"
        write_lines(unknown, [{"hello": "PRIVATE_PROMPT"}, "broken json"])
        with self.assertRaises(clients.UnsupportedFormat):
            list(clients.collect_claude(explicit_file=self.root / "does-not-exist.jsonl"))
        row = clients.parse_claude_file(unknown)
        assert row is not None
        self.assertEqual(row["status"], "unsupported")
        self.assertEqual(row["skipped_invalid_lines"], 1)
        out = self.root / "out-unknown.json"
        code, _ = run_cli(["--client", "claude", "--file", str(unknown), "--output", str(out)])
        self.assertEqual(code, 0)
        document = json.loads(out.read_text(encoding="utf-8"))
        self.assertEqual(document["sessions"][0]["status"], "unsupported")
        self.assertNotIn("PRIVATE_PROMPT", out.read_text(encoding="utf-8"))
        out2 = self.root / "out-unknown-auto.json"
        code2, _ = run_cli(["--file", str(unknown), "--output", str(out2)])
        self.assertEqual(code2, 0)
        document2 = json.loads(out2.read_text(encoding="utf-8"))
        self.assertEqual(document2["sessions"][0]["status"], "unsupported")

    def test_cli_output_is_private_and_selection_filters_work(self) -> None:
        claude_file = self._claude_fixture()
        out = self.root / "out-claude.json"
        code, _ = run_cli(["--client", "claude", "--file", str(claude_file), "--output", str(out)])
        self.assertEqual(code, 0)
        text = out.read_text(encoding="utf-8")
        document = json.loads(text)
        for secret in ("SECRET_PROMPT_TEXT", "SECRET_ASSISTANT_TEXT", "a@b.cz", "C:\\\\work\\\\vlacky",
                       "C:/work/vlacky", "ses-claude-fixture-001", "msg_fixture_1"):
            self.assertNotIn(secret, text)
        self.assertNotIn(str(self.root), text)
        self.assertEqual(document["sessions"][0]["session"], clients.hash_session_id("ses-claude-fixture-001"))

        other = self.root / "claude-other.jsonl"
        write_lines(other, [
            {"type": "assistant", "sessionId": "ses-claude-fixture-other", "cwd": "C:\\work\\other",
             "timestamp": "2026-12-15T12:00:00Z",
             "message": {"id": "m-other", "model": "claude-sonnet-5-5",
                         "usage": {"input_tokens": 1, "cache_creation_input_tokens": 0,
                                   "cache_read_input_tokens": 0, "output_tokens": 1,
                                   "output_tokens_details": {"thinking_tokens": 0}},
                         "content": []}},
        ])
        directory = self.root / "claude-root"
        write_lines(directory / "a.jsonl", [json.loads(line) for line in claude_file.read_text(encoding="utf-8").splitlines() if line.startswith("{") and line.rstrip().endswith("}")][:5])
        write_lines(directory / "b.jsonl", [json.loads(line) for line in other.read_text(encoding="utf-8").splitlines() if line.strip()])
        selected_dir = self.root / "selected-repo.json"
        code, _ = run_cli(["--client", "claude", "--file", str(directory), "--repo", "vlacky", "--output", str(selected_dir)])
        self.assertEqual(code, 0)
        selected = json.loads(selected_dir.read_text(encoding="utf-8"))["sessions"]
        self.assertEqual(len(selected), 1)
        self.assertEqual(selected[0]["session"], clients.hash_session_id("ses-claude-fixture-001"))

        selected_cwd = self.root / "selected-cwd.json"
        code, _ = run_cli(["--client", "claude", "--file", str(directory), "--cwd", "C:\\work\\vlacky",
                           "--output", str(selected_cwd)])
        self.assertEqual(code, 0)
        self.assertEqual(len(json.loads(selected_cwd.read_text(encoding="utf-8"))["sessions"]), 1)

        selected_time = self.root / "selected-time.json"
        code, _ = run_cli(["--client", "claude", "--file", str(directory), "--since", "2026-12-15T11:00:00Z",
                           "--until", "2026-12-15T13:00:00Z", "--output", str(selected_time)])
        self.assertEqual(code, 0)
        time_rows = json.loads(selected_time.read_text(encoding="utf-8"))["sessions"]
        self.assertEqual([row["session"] for row in time_rows], [clients.hash_session_id("ses-claude-fixture-other")])

        selected_session = self.root / "selected-session.json"
        code, _ = run_cli(["--client", "claude", "--file", str(directory), "--session", "ses-claude-fixture-other",
                           "--output", str(selected_session)])
        self.assertEqual(code, 0)
        self.assertEqual(len(json.loads(selected_session.read_text(encoding="utf-8"))["sessions"]), 1)

    def test_aggregate_propagates_unavailable_as_partial_with_counts(self) -> None:
        good = {"client": "claude", "session": "a", "model": "m", "first_timestamp": "2026-12-15T10:00:00.000Z",
                "last_timestamp": "2026-12-15T10:00:01.000Z", "wall_clock_seconds": 1.0, "model_requests": 2,
                "input_tokens": 100, "cache_read_tokens": 10, "cache_write_tokens": 1, "output_tokens": 5,
                "reasoning_tokens": 2, "tool_calls": 1, "delegations": 0, "source": "x", "skipped_invalid_lines": 0}
        bad = dict(good)
        bad["session"] = "b"
        bad["input_tokens"] = "unavailable"
        bad["output_tokens"] = "unavailable"
        bad["skipped_invalid_lines"] = 2
        partial = agent_metrics.aggregate_rows([good, bad])
        self.assertEqual(partial["metrics"]["input_tokens"]["status"], "partial")
        self.assertEqual(partial["metrics"]["input_tokens"]["sum"], 100)
        self.assertEqual(partial["metrics"]["input_tokens"]["available_sessions"], 1)
        self.assertEqual(partial["metrics"]["input_tokens"]["unavailable_sessions"], 1)
        self.assertEqual(partial["metrics"]["cache_read_tokens"]["status"], "available")
        self.assertEqual(partial["metrics"]["cache_read_tokens"]["sum"], 20)
        self.assertEqual(partial["metrics"]["wall_clock_seconds"]["status"], "available")
        self.assertEqual(partial["metrics"]["wall_clock_seconds"]["sum"], 2.0)
        self.assertEqual(partial["skipped_invalid_lines"], 2)
        unavailable = agent_metrics.aggregate_rows([bad])
        self.assertEqual(unavailable["metrics"]["input_tokens"]["status"], "unavailable")
        self.assertIsNone(unavailable["metrics"]["input_tokens"]["sum"])
        empty = agent_metrics.aggregate_rows([])
        self.assertEqual(empty["metrics"]["input_tokens"]["status"], "unavailable")

    def test_repo_argument_and_raw_model_strings_are_not_echoed(self) -> None:
        path = self.root / "claude-model.jsonl"
        write_lines(path, [
            {"type": "assistant", "sessionId": "ses-model", "cwd": "C:\\work\\PRIVATE_REPO",
             "timestamp": "2026-12-15T10:00:00Z",
             "message": {"id": "m1", "model": "PRIVATE_MODEL a@b.cz C:\\secret", "content": []}},
            {"type": "assistant", "sessionId": "ses-model", "timestamp": "2026-12-15T10:00:01Z",
             "message": {"id": "m2", "model": "claude-sonnet-5-5", "content": []}},
        ])
        out = self.root / "out-model.json"
        code, _ = run_cli(["--client", "claude", "--file", str(path), "--repo", "PRIVATE_REPO",
                           "--output", str(out)])
        self.assertEqual(code, 0)
        text = out.read_text(encoding="utf-8")
        document = json.loads(text)
        self.assertNotIn("PRIVATE", text)
        self.assertNotIn("a@b.cz", text)
        self.assertIs(document["selection"]["repo_filter"], True)
        self.assertNotIn("repo", document["selection"])
        self.assertEqual(document["sessions"][0]["model"], "claude-sonnet-5-5, unrecognized")
        for label in ("claude-sonnet-5-5", "claude-opus-5-5[1m]", "gpt-6.2-sol", "muse-ember-1.1",
                      "deepseek-v4.1-flash-free", "seaglass-alpha-free"):
            self.assertEqual(clients.model_label(label), label)
        # A known family with an arbitrary suffix or prefix is free text too.
        for label in ("gpt-alice", "claude-john.doe", "gpt-6.2-sol-alice", "other-PRIVATE", "o3x",
                      "alice/gpt-6.2-sol", "gpt-6.2-sol:alice", "claude-sonnet-5-5[alice]", "GPT-6.2-SOL",
                      "john.doe", "C:/private"):
            self.assertEqual(clients.model_label(label), "unrecognized", label)
        self.assertEqual(clients.model_label("gpt-alice, gpt-6.2-sol"), "gpt-6.2-sol, unrecognized")

    def test_optional_quota_snapshot_is_embedded_but_sanitized(self) -> None:
        claude_file = self._claude_fixture()
        quota = self.root / "quota.json"
        quota.write_text(json.dumps({
            "used": 10, "limit": 100, "note": "a@b.cz", "token": "secret", "path": "C:\\Users\\someone",
            "PRIVATE_KEY_NAME": 1, "remaining": "PRIVATE_STRING", "window": "PRIVATE_WINDOW",
            "resets_at": "2026-12-20T00:00:00Z", "captured_at": "PRIVATE_TIME",
            "windows": [{"window": "weekly", "used_percent": 12.5, "client": "codex", "PRIVATE_NESTED": "x"},
                        "PRIVATE_ITEM"],
        }), encoding="utf-8")
        out = self.root / "out-quota.json"
        code, _ = run_cli(["--client", "claude", "--file", str(claude_file), "--quota", str(quota),
                           "--output", str(out)])
        self.assertEqual(code, 0)
        document = json.loads(out.read_text(encoding="utf-8"))
        self.assertEqual(document["quota_snapshot"], {
            "used": 10, "limit": 100, "resets_at": "2026-12-20T00:00:00.000Z",
            "windows": [{"window": "weekly", "used_percent": 12.5, "client": "codex"}],
        })
        text = out.read_text(encoding="utf-8")
        self.assertNotIn("PRIVATE", text)
        self.assertNotIn("a@b.cz", text)
        self.assertNotIn("secret", text)
        self.assertNotIn("C:\\\\Users", text)


if __name__ == "__main__":
    unittest.main(verbosity=2)
