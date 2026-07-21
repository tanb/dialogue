"""Validate resolve-source's .dialogue.yml resolution (ported from knowledge_source_test.rb).

resolve-source is a Python product deliverable, driven as a CLI by the test
venv's Python, validating the meaning of its JSON output.
"""

from __future__ import annotations

import json
import subprocess
import sys

from dialogue_support import REPO_ROOT, RESOLVER


def _capture(root):
    return subprocess.run(
        [sys.executable, str(RESOLVER), "--project-root", str(root)],
        capture_output=True,
        text=True,
        check=False,
    )


def _run_resolver(root):
    proc = _capture(root)
    assert proc.returncode == 0, proc.stderr
    return json.loads(proc.stdout)


def _run_rejected(root):
    proc = _capture(root)
    assert proc.returncode != 0
    result = json.loads(proc.stderr)
    assert result["outcome"] == "rejected"
    return result


def _write_project(tmp_path, config):
    (tmp_path / ".dialogue.yml").write_text(config, encoding="utf-8")
    return tmp_path


def test_resolves_git_source_with_defaults(tmp_path):
    root = _write_project(
        tmp_path,
        "version: 1\n"
        "source:\n"
        "  type: git\n"
        "  url: git@example.com:team/knowledge.git\n",
    )
    result = _run_resolver(root)

    assert result["outcome"] == "resolved"
    assert result["source"]["url"] == "git@example.com:team/knowledge.git"
    assert result["source"]["ref"] == "main"
    assert result["source"]["document_root"] == "."


def test_resolves_explicit_ref_and_document_root(tmp_path):
    root = _write_project(
        tmp_path,
        "version: 1\n"
        "source:\n"
        "  type: git\n"
        "  url: https://example.com/team/knowledge.git\n"
        "  ref: shared\n"
        "  path: projects/example\n",
    )
    result = _run_resolver(root)

    assert result["source"]["ref"] == "shared"
    assert result["source"]["document_root"] == "projects/example"


def test_rejects_missing_url(tmp_path):
    root = _write_project(tmp_path, "version: 1\nsource:\n  type: git\n")
    error = _run_rejected(root)

    assert "source.url is required" in error["error"]


def test_rejects_path_outside_repository(tmp_path):
    root = _write_project(
        tmp_path,
        "version: 1\n"
        "source:\n"
        "  type: git\n"
        "  url: git@example.com:team/knowledge.git\n"
        "  path: ../private\n",
    )
    error = _run_rejected(root)

    assert "must stay inside" in error["error"]


_SOURCE = (
    "version: 1\n"
    "source:\n"
    "  type: git\n"
    "  url: git@example.com:team/knowledge.git\n"
)


def test_history_defaults_to_none_when_absent(tmp_path):
    root = _write_project(tmp_path, _SOURCE)
    result = _run_resolver(root)

    assert result["history"] == {"pack": {"strategy": "none"}}


def test_history_pack_time_requires_period(tmp_path):
    root = _write_project(
        tmp_path,
        _SOURCE + "history:\n  pack:\n    strategy: time\n    period: monthly\n",
    )
    result = _run_resolver(root)

    assert result["history"] == {"pack": {"strategy": "time", "period": "monthly"}}


def test_history_pack_count_requires_size(tmp_path):
    root = _write_project(
        tmp_path,
        _SOURCE + "history:\n  pack:\n    strategy: count\n    size: 500\n",
    )
    result = _run_resolver(root)

    assert result["history"] == {"pack": {"strategy": "count", "size": 500}}


def test_rejects_history_time_without_period(tmp_path):
    root = _write_project(
        tmp_path, _SOURCE + "history:\n  pack:\n    strategy: time\n"
    )
    error = _run_rejected(root)

    assert "period must be" in error["error"]


def test_rejects_history_strategy_off_yaml_boolean_trap(tmp_path):
    # YAML 1.1 parses a bare `off` as boolean false; the resolver must reject it
    # rather than silently disabling Pack under a misleading token.
    root = _write_project(
        tmp_path, _SOURCE + "history:\n  pack:\n    strategy: off\n"
    )
    error = _run_rejected(root)

    assert "strategy must be none, time, or count" in error["error"]


def test_rejects_unknown_history_field(tmp_path):
    root = _write_project(
        tmp_path, _SOURCE + "history:\n  retention: forever\n"
    )
    error = _run_rejected(root)

    assert "unknown history fields" in error["error"]


def test_rejects_unknown_source_field(tmp_path):
    root = _write_project(
        tmp_path,
        "version: 1\n"
        "source:\n"
        "  type: git\n"
        "  url: git@example.com:team/knowledge.git\n"
        "  token: secret\n",
    )
    error = _run_rejected(root)

    assert "unknown source fields" in error["error"]


def test_resolves_dialogue_separate_knowledge_source():
    result = _run_resolver(REPO_ROOT)

    assert result["source"]["url"] == "https://github.com/epitedeuma/dialogue-dogfooding.git"
    assert result["source"]["ref"] == "main"
    assert result["source"]["document_root"] == "."
