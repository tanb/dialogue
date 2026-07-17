"""resolve-source の .knowledge.yml 解決を検証する（knowledge_source_test.rb の移植）。

resolve-source は Ruby 製の product 成果物であり、ここでは CLI として subprocess
から駆動し、JSON 出力の意味を検証する言語中立テストとして実装する。
"""

from __future__ import annotations

import json
import subprocess

import pytest

from dialogue_support import REPO_ROOT, RESOLVER, requires_ruby

pytestmark = pytest.mark.skipif(requires_ruby, reason="ruby 未インストール")


def _capture(root):
    return subprocess.run(
        ["ruby", str(RESOLVER), "--project-root", str(root)],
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
    (tmp_path / ".knowledge.yml").write_text(config, encoding="utf-8")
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


def test_resolves_dialogue_colocated_knowledge_source():
    result = _run_resolver(REPO_ROOT)

    assert result["source"]["url"] == "https://github.com/tanb/dialogue.git"
    assert result["source"]["ref"] == "main"
    assert result["source"]["document_root"] == "development/knowledge"
    assert (REPO_ROOT / result["source"]["document_root"]).is_dir()
