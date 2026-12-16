#!/usr/bin/env python3
"""Offline, cheap checks for tools/audit pure parts and tiny git fixture reads.

Run: python tools/audit/test_audit_tools.py
"""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True

import _common  # noqa: E402
import context_metrics  # noqa: E402
import dependency_graph  # noqa: E402
import private_overreach  # noqa: E402
import queue_model  # noqa: E402
import static_audit  # noqa: E402


def source(path: str, text: str) -> _common.GdFile:
    return _common.GdFile(path=path, raw=text.encode("utf-8"), text=text)


class LexerAndPrivateAccessTests(unittest.TestCase):
    def test_comments_and_strings_are_ignored(self):
        text = (
            'var a = world._one # world._ignored\n'
            'var b = "world._two" # tail world._ignored2\n'
            "var c = 'world._three'\n"
            'var d = """world._four\n'
            'world._five"""\n'
            'var e = world._six._seven\n'
            'var f = world._call()\n'
        )
        code = _common.strip_gd(text)
        self.assertIn("world._one", code)
        self.assertNotIn("world._ignored", code)
        self.assertNotIn("world._two", code)
        self.assertNotIn("world._three", code)
        self.assertNotIn("world._four", code)
        self.assertNotIn("world._five", code)
        self.assertIn("world._six._seven", code)
        self.assertEqual(code.count("\n"), text.count("\n"))
        self.assertEqual(len(_common.CHAIN_RE.findall(code)), 1)
        self.assertEqual(_common.strip_gd('var a = "x" # c\n', keep_strings=True), 'var a = "x"    \n')

    def test_private_access_counts_and_chains(self):
        script = (
            'var a = world._one # world._comment\n'
            'var b = "world._str"\n'
            'var c = world._parent._child\n'
            'var d = world._call()\n'
        )
        test = 'var t = world._test\n'
        sources = [source("scripts/a.gd", script), source("tests/t.gd", test)]
        scanned = private_overreach.scan_private(sources)
        report = private_overreach.build_report("fixture", scanned, 5)
        self.assertEqual(report["world_underscore_scripts"]["total"], 3)
        self.assertEqual(report["world_underscore_scripts"]["files"], 1)
        self.assertEqual(report["world_underscore_tests"]["total"], 1)
        self.assertEqual(report["world_underscore_tests"]["files"], 1)
        self.assertEqual(report["generic_dot_underscore_scripts"]["occurrences"], 4)
        self.assertEqual(report["generic_dot_underscore_scripts"]["calls"], 1)
        self.assertEqual(report["generic_dot_underscore_scripts"]["files"], 1)
        chains = static_audit.scan_chains(sources)
        self.assertEqual(len(chains), 1)
        self.assertEqual(chains[0]["file"], "scripts/a.gd")
        self.assertEqual(chains[0]["line"], 3)
        self.assertEqual(chains[0]["expr"], "world._parent._child")
        self.assertEqual(chains[0]["area"], "scripts")

    def test_function_counts_and_spans(self):
        text = (
            "func first():\n"
            "\tpass\n"
            "\n"
            "static func _second():\n"
            "\tpass\n"
            "func third():\n"
            "\tpass\n"
        )
        funcs = static_audit.find_functions(text)
        self.assertEqual([f["name"] for f in funcs], ["first", "_second", "third"])
        spans = static_audit.function_spans(text)
        self.assertEqual([s["span_lines"] for s in spans], [3, 2, 2])
        self.assertEqual(_common.documented_lines(text.encode("utf-8")), 7)
        self.assertEqual(_common.documented_lines(b"a\nb"), 2)
        self.assertEqual(_common.documented_lines(b"a\nb\n"), 2)
        self.assertEqual(_common.documented_lines(b""), 0)


class DependencyGraphTests(unittest.TestCase):
    def test_acyclic_and_relative_resolution(self):
        texts = {
            "scripts/a.gd": 'const B = preload("res://scripts/b.gd")\n',
            "scripts/b.gd": 'const C = preload("res://scripts/view3d/c.gd")\n',
            "scripts/view3d/c.gd": 'const D = preload("../d.gd")\n',
            "scripts/d.gd": "extends Node\n",
        }
        data = dependency_graph.analyze_sources(texts)
        self.assertEqual(data["edges"]["preload_unique"], 3)
        self.assertEqual(data["edges"]["all_unique"], 3)
        self.assertEqual(data["cycles"]["multi_node"], [])
        self.assertEqual(data["cycles"]["self_loop_nodes"], [])

    def test_two_node_cycle_positive(self):
        texts = {
            "scripts/a.gd": 'const B = preload("res://scripts/b.gd")\n',
            "scripts/b.gd": 'const A = load("res://scripts/a.gd")\n',
        }
        data = dependency_graph.analyze_sources(texts)
        self.assertEqual(data["edges"]["preload_unique"], 1)
        self.assertEqual(data["edges"]["all_unique"], 2)
        self.assertEqual(data["cycles"]["multi_node"], [["scripts/a.gd", "scripts/b.gd"]])
        self.assertEqual(data["cycles"]["self_loops"], [])

    def test_self_load_is_reported_separately_and_comment_ignored(self):
        texts = {
            "scripts/animal_model.gd": (
                '# load("res://scripts/animal_model.gd")\n'
                'var animal = load("res://scripts/animal_model.gd").new()\n'
            ),
            "scripts/other.gd": 'const A = preload("res://scripts/animal_model.gd")\n',
        }
        data = dependency_graph.analyze_sources(texts)
        self.assertEqual(data["cycles"]["multi_node"], [])
        self.assertEqual(data["cycles"]["self_loop_nodes"], ["scripts/animal_model.gd"])
        self.assertEqual(len(data["cycles"]["self_loops"]), 1)
        self.assertEqual(data["cycles"]["self_loops"][0]["line"], 2)
        self.assertEqual(data["cycles"]["self_loops"][0]["kind"], "load")
        self.assertEqual(data["edges"]["literal_occurrences"], 2)

    def test_unresolved_literal_outside_tree(self):
        texts = {"scripts/a.gd": 'const T = preload("res://tools/probe.gd")\n'}
        data = dependency_graph.analyze_sources(texts)
        self.assertEqual(data["edges"]["all_unique"], 0)
        self.assertEqual(len(data["unresolved"]), 1)
        self.assertEqual(data["unresolved"][0]["literal"], "res://tools/probe.gd")


    def test_calls_inside_string_literals_make_no_edges(self):
        texts = {
            "scripts/a.gd": 'var s = \'preload("res://scripts/b.gd")\'\n'
                            'var t = """\npreload("res://scripts/b.gd")\nload("res://scripts/b.gd")\n"""\n'
                            'var u = "x \\" load(\'y\') preload("\n',
            "scripts/b.gd": "",
            "scripts/c.gd": 'var s = "#"; const B = preload("res://scripts/b.gd")\n',
        }
        data = dependency_graph.analyze_sources(texts)
        self.assertEqual(data["edges"]["all_unique"], 1)
        self.assertEqual(data["edges"]["literal_occurrences"], 1)
        self.assertEqual(data["unresolved"], [])


class QueueModelTests(unittest.TestCase):
    def test_launch_order_must_list_each_suite_exactly_once(self):
        suites = [{"Name": "a", "Seconds": 1.0}, {"Name": "b", "Seconds": 2.0}]
        for launch, expected in ((["a"], "missing: b"), (["a", "b", "a"], "repeated: a"),
                                 (["a", "a"], "repeated: a"), (["a", "b", "c"], "without durations: c"),
                                 ([], "missing: a, b")):
            with self.assertRaisesRegex(_common.AuditError, expected):
                queue_model.extract_run({"Suites": suites, "LaunchOrder": launch})
        run = queue_model.extract_run({"Suites": suites, "LaunchOrder": ["b", "a"]})
        self.assertEqual(run["default_order"], ["b", "a"])

    def test_hand_computed_lpt_makespan(self):
        durations = {"a": 1, "b": 1, "c": 1, "d": 1, "e": 1, "f": 4}
        order = ["a", "b", "c", "d", "e", "f"]
        model = queue_model.model_run(order, durations, [2])
        row = model["makespan"][0]
        self.assertEqual(row["default_seconds"], 6.0)
        self.assertEqual(row["lpt_seconds"], 5.0)
        self.assertEqual(row["lpt_delta_percent"], -16.67)
        self.assertEqual(model["lpt_order"], ["f", "a", "b", "c", "d", "e"])
        baseline, workers = queue_model.list_schedule(order, durations, 2)
        self.assertEqual(baseline, 6.0)
        self.assertEqual([entry["name"] for entry in workers[1]], ["b", "d", "f"])

    def test_extract_results_runs_profiles(self):
        raw = {"Profile": "Full", "Suites": [
            {"Name": "b", "Seconds": 2.0, "Order": 2},
            {"Name": "a", "Seconds": 1.0, "Order": 1},
        ]}
        run = queue_model.extract_run(raw)
        self.assertEqual(run["default_order"], ["a", "b"])
        self.assertEqual(queue_model.model_run(run["default_order"], run["durations"], [1])["makespan"][0]["default_seconds"], 3.0)
        measurements = {"Runs": [
            {"Label": "one", "Suites": [{"Name": "a", "Seconds": 1.0}], "LaunchOrder": ["a"]},
            {"Label": "two", "Suites": [{"Name": "x", "Seconds": 4.0}, {"Name": "y", "Seconds": 3.0}], "LaunchOrder": ["x", "y"]},
        ]}
        selected = queue_model.extract_run(measurements, "two")
        self.assertEqual(selected["label"], "two")
        self.assertEqual(selected["durations"]["x"], 4.0)
        with self.assertRaises(_common.AuditError):
            queue_model.extract_run(measurements, "missing")
        testing = {"profiles": [
            {"profile": "Full", "jobs": 3, "seconds": 10.0, "suites": [{"name": "s1", "seconds": 6.0}, {"name": "s2", "seconds": 5.0}]},
            {"profile": "UI", "jobs": 3, "seconds": 6.0, "suites": [{"name": "s1", "seconds": 6.0}]},
        ]}
        full = queue_model.extract_run(testing, None, "Full")
        model = queue_model.model_run(full["default_order"], full["durations"], [2])
        self.assertEqual(model["makespan"][0]["default_seconds"], 6.0)
        self.assertEqual(model["makespan"][0]["lpt_seconds"], 6.0)
        with self.assertRaises(_common.AuditError):
            queue_model.extract_run(testing, None, "Nope")


class ContextMetricsTests(unittest.TestCase):
    def _workflow_text(self, include_vychozi=True):
        vychozi = "- **Výchozí revize:** C" if include_vychozi else "- **Jiné:** C"
        lines = [
            "## 1. Role",
            "",
            "## 2. Pravidla",
            "6. **Eskalace** x",
            "7. **Jedna** y",
            "8. **Předání** z",
            "9. **Merge** w",
            "",
            "### 3.7 Zadání",
            "- **Zadání:** A",
            "- **Jiné:** B",
            vychozi,
            "- **Izolace:** D",
            "- **Spotřeba:** E",
            "",
            "### 3.8 Převzetí",
            "- intro",
            "",
            "**Praktické závěry - pro pracovníka i vedoucího:**",
            "",
            "- pravidlo 1",
            "",
            "**Praktické závěry - pro vedoucího:**",
            "",
            "- vedeni",
            "",
            "### 3.9 Koordinace",
            "- jiné",
            "- `message_lead` jen kdyz",
            "- dalsi",
            "",
            "## 4. Konec",
        ]
        return "\n".join(lines) + "\n"

    def test_old_and_new_cuts_hand_computed(self):
        agents = "AGENTS\n"
        claude = "CLAUDE\n"
        workflow = self._workflow_text()
        lines = workflow.splitlines()
        def span(nums):
            return sum(context_metrics.line_bytes(lines[n - 1]) for n in nums)
        old = context_metrics.measure_texts(agents, claude, workflow, "old")
        self.assertEqual(old["leader"]["bytes"], len((agents + claude + workflow).encode("utf-8")))
        self.assertEqual(old["worker"]["parts"]["s2_points_7_8"], span([5, 6]))
        self.assertEqual(old["worker"]["parts"]["s3_7_whole"], span(range(9, 16)))
        self.assertEqual(old["worker"]["parts"]["s3_8_intro"], span(range(16, 19)))
        self.assertEqual(old["worker"]["bytes"], len(agents.encode()) + span([5, 6]) + span(range(9, 16)) + span(range(16, 19)))
        new = context_metrics.measure_texts(agents, claude, workflow, "new")
        self.assertEqual(new["worker"]["parts"]["s2_points_7_8"], span([5, 6]))
        self.assertEqual(new["worker"]["parts"]["s3_7_zadani_vychozi_revize_izolace"], span([10, 12, 13]))
        self.assertEqual(new["worker"]["parts"]["s3_8_intro"], span(range(16, 19)))
        self.assertEqual(new["worker"]["parts"]["s3_8_practical_worker_leader"], span(range(19, 23)))
        self.assertEqual(new["worker"]["parts"]["s3_9_message_lead"], span([29]))
        self.assertEqual(new["worker"]["bytes"], len(agents.encode()) + span([5, 6]) + span([10, 12, 13]) + span(range(16, 19)) + span(range(19, 23)) + span([29]))
        with self.assertRaises(_common.AuditError):
            context_metrics.measure_texts(agents, claude, self._workflow_text(include_vychozi=False), "new")


@unittest.skipUnless(shutil.which("git"), "git is not installed")
class GitFixtureTests(unittest.TestCase):
    def test_rev_reads_git_blobs_without_checkout(self):
        workflow_old = (
            "## 2. Pravidla\n"
            "7. **Jedna** y\n"
            "8. **Předání** z\n"
            "9. **Merge** w\n"
            "\n"
            "### 3.7 Zadání\n"
            "- **Zadání:** A\n"
            "- **Výchozí revize:** C\n"
            "- **Izolace:** D\n"
            "\n"
            "### 3.8 Převzetí\n"
            "- intro\n"
            "\n"
            "**Praktické závěry - pro pracovníka i vedoucího:**\n"
            "\n"
            "- pravidlo\n"
            "\n"
            "**Praktické závěry - pro vedoucího:**\n"
            "\n"
            "- vedeni\n"
            "\n"
            "### 3.9 Koordinace\n"
            "- `message_lead` jen\n"
            "\n"
            "## 4. Konec\n"
        )
        with tempfile.TemporaryDirectory(prefix="vlacky-audit-test-") as tmp:
            repo = Path(tmp)
            (repo / "work").mkdir()
            (repo / "scripts").mkdir()
            (repo / "AGENTS.md").write_text("AGENTS\n", encoding="utf-8")
            (repo / "CLAUDE.md").write_text("CLAUDE\n", encoding="utf-8")
            (repo / "work" / "ai-workflow.md").write_text(workflow_old, encoding="utf-8")
            (repo / "scripts" / "a.gd").write_text("func one():\n\tpass\n", encoding="utf-8")
            git = shutil.which("git")
            subprocess.run([git, "-C", str(repo), "init", "-q"], check=True)
            subprocess.run([git, "-C", str(repo), "config", "user.email", "test@example.invalid"], check=True)
            subprocess.run([git, "-C", str(repo), "config", "user.name", "Test"], check=True)
            subprocess.run([git, "-C", str(repo), "add", "."], check=True)
            subprocess.run([git, "-C", str(repo), "commit", "-q", "-m", "init"], check=True)
            sha = subprocess.run([git, "-C", str(repo), "rev-parse", "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
            # Dirty worktree after the commit must not affect --rev reads.
            (repo / "AGENTS.md").write_text("DIRTY WORKTREE\n", encoding="utf-8")
            (repo / "scripts" / "a.gd").write_text("var x = world._dirty\n", encoding="utf-8")
            metrics = context_metrics.measure(repo, sha, "new")
            self.assertEqual(metrics["leader"]["parts"]["AGENTS.md"], 7)
            self.assertEqual(metrics["worker"]["parts"]["AGENTS.md"], 7)
            audit = static_audit.analyze(repo, sha)
            self.assertEqual(audit["files"]["scripts"]["files"], 1)
            self.assertEqual(audit["chains"]["total"], 0)
            status = subprocess.run([git, "-C", str(repo), "status", "--porcelain"], capture_output=True, text=True, check=True).stdout
            self.assertIn("AGENTS.md", status)
            self.assertEqual((repo / "AGENTS.md").read_text(encoding="utf-8"), "DIRTY WORKTREE\n")


if __name__ == "__main__":
    unittest.main(verbosity=2)
