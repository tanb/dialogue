"""共有 Knowledge の discover→read→edit→push→reload を検証する（knowledge_git_e2e_test.rb の移植）。"""

from __future__ import annotations

import json
import pathlib
import subprocess

import pytest

from dialogue_support import RESOLVER, requires_git, requires_ruby

pytestmark = pytest.mark.skipif(
    requires_ruby or requires_git, reason="ruby / git 未インストール"
)

INITIAL_STATE = (
    "---\n"
    "id: STATE-AUTH-001\n"
    "type: state\n"
    "status: active\n"
    "revision: 1\n"
    "canonical_for: example/authentication/session\n"
    "---\n\n"
    "# Authentication design\n\n"
    "Session authentication expires after 15 minutes.\n"
)
UPDATED_STATE = INITIAL_STATE.replace("revision: 1", "revision: 2").replace(
    "15 minutes", "30 minutes"
)
CHANGE_RECORD = (
    "---\n"
    "id: CHANGE-0001\n"
    "type: change_record\n"
    "status: applied\n"
    "target: STATE-AUTH-001\n"
    "---\n\n"
    "# Authentication timeout changed\n\n"
    "before: 15 minutes\n"
    "after: 30 minutes\n"
    "reason: Align the shared design with the agreed session policy.\n"
)


def _run(*command):
    proc = subprocess.run(command, capture_output=True, text=True, check=False)
    assert proc.returncode == 0, f"{' '.join(map(str, command))}\n{proc.stderr}"
    return proc.stdout


def _run_git(repository, *arguments):
    return _run("git", "-C", str(repository), *arguments)


def _capture_git(repository, *arguments):
    return subprocess.run(
        ["git", "-C", str(repository), *arguments],
        capture_output=True,
        text=True,
        check=False,
    )


def _commit_all(repository, message):
    _run_git(repository, "add", ".")
    _run_git(
        repository,
        "-c",
        "user.name=Dialogue E2E",
        "-c",
        "user.email=dialogue-e2e@example.invalid",
        "commit",
        "-m",
        message,
    )


def _knowledge_config(remote):
    return (
        "version: 1\n"
        "source:\n"
        "  type: git\n"
        f"  url: {remote}\n"
        "  ref: main\n"
        "  path: knowledge\n"
    )


@pytest.fixture
def fixture(tmp_path):
    root = tmp_path
    remote = root / "knowledge-remote.git"
    seed = root / "seed"
    project = root / "project"
    project.mkdir(parents=True)

    _run("git", "init", "--bare", str(remote))
    _run("git", "init", str(seed))

    knowledge = seed / "knowledge"
    (knowledge / "docs").mkdir(parents=True)
    (knowledge / "AGENTS.md").write_text(
        "# Knowledge guide\n\nUse active state documents.\n", encoding="utf-8"
    )
    (knowledge / "docs" / "current-design.md").write_text(
        INITIAL_STATE, encoding="utf-8"
    )

    _commit_all(seed, "docs: seed shared knowledge")
    _run_git(seed, "branch", "-M", "main")
    _run_git(seed, "remote", "add", "origin", str(remote))
    _run_git(seed, "push", "-u", "origin", "main")
    _run("git", "--git-dir", str(remote), "symbolic-ref", "HEAD", "refs/heads/main")

    (project / ".knowledge.yml").write_text(_knowledge_config(remote), encoding="utf-8")

    return {"root": root, "remote": remote, "project": project}


def _resolve_source(project):
    output = _run("ruby", str(RESOLVER), "--project-root", str(project))
    result = json.loads(output)
    assert result["outcome"] == "resolved"
    return result


def _clone_source(source, checkout):
    _run(
        "git",
        "clone",
        "--branch",
        source["ref"],
        "--single-branch",
        source["url"],
        str(checkout),
    )
    assert _run_git(checkout, "remote", "get-url", "origin").strip() == source["url"]


def test_discovers_reads_edits_pushes_and_reloads_shared_knowledge(fixture):
    resolved = _resolve_source(fixture["project"])
    checkout = fixture["root"] / "agent-checkout"
    _clone_source(resolved["source"], checkout)

    document_root = checkout / resolved["source"]["document_root"]
    state_path = document_root / "docs" / "current-design.md"
    initial = state_path.read_text(encoding="utf-8")
    assert "status: active" in initial
    assert "revision: 1" in initial
    assert "Session authentication" in initial

    state_path.write_text(UPDATED_STATE, encoding="utf-8")
    change_path = document_root / "changes" / "CHANGE-0001-auth-timeout.md"
    change_path.parent.mkdir(parents=True, exist_ok=True)
    change_path.write_text(CHANGE_RECORD, encoding="utf-8")
    _commit_all(checkout, "docs: update authentication timeout")
    _run_git(checkout, "push", "origin", "HEAD:main")

    verifier = fixture["root"] / "verifier-checkout"
    _run(
        "git",
        "clone",
        "--branch",
        "main",
        "--single-branch",
        str(fixture["remote"]),
        str(verifier),
    )
    verified_root = verifier / "knowledge"
    verified_state = (verified_root / "docs" / "current-design.md").read_text(
        encoding="utf-8"
    )
    verified_change = (
        verified_root / "changes" / "CHANGE-0001-auth-timeout.md"
    ).read_text(encoding="utf-8")

    assert "revision: 2" in verified_state
    assert "30 minutes" in verified_state
    assert "before: 15 minutes" in verified_change
    assert "after: 30 minutes" in verified_change
    assert (
        _run_git(verifier, "log", "-1", "--pretty=%s").strip()
        == "docs: update authentication timeout"
    )
    assert not (fixture["project"] / "knowledge").exists()


def _write_progress(repository, message):
    path = pathlib.Path(repository) / "knowledge" / "progress.md"
    path.write_text(f"# Progress\n\n{message}\n", encoding="utf-8")


def test_rejects_stale_concurrent_push(fixture):
    first = fixture["root"] / "first-agent"
    second = fixture["root"] / "second-agent"
    _run("git", "clone", "--branch", "main", str(fixture["remote"]), str(first))
    _run("git", "clone", "--branch", "main", str(fixture["remote"]), str(second))

    _write_progress(second, "Second agent update")
    _commit_all(second, "docs: second agent progress")
    _run_git(second, "push", "origin", "HEAD:main")

    _write_progress(first, "First agent stale update")
    _commit_all(first, "docs: first agent stale progress")
    proc = _capture_git(first, "push", "origin", "HEAD:main")

    assert proc.returncode != 0
    assert any(
        marker in proc.stderr.lower()
        for marker in ("rejected", "fetch first", "non-fast-forward")
    )
    assert (
        _run(
            "git",
            "--git-dir",
            str(fixture["remote"]),
            "log",
            "-1",
            "--pretty=%s",
            "main",
        ).strip()
        == "docs: second agent progress"
    )
