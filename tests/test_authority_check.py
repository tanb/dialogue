"""Pin the contract of check-authority (Authority gap detection).

check-authority is a product deliverable, driven by the test venv's Python.
"""

from __future__ import annotations

import json
import subprocess
import sys
import textwrap

from dialogue_support import CHECKER

REGISTRY = textwrap.dedent(
    """\
    ---
    id: AUTHORITY-REGISTRY-001
    type: authority_registry
    title: Test Registry
    status: active
    registry_for: test
    authorities:
      - authority_id: AUTH-HUMAN-001
        actor_ref: person:project-owner
        role: human_authority
        operations: [approve_semantic_change, change_governance]
        change_classes: [C0, C1, C2, C3, C4]
        status: active
      - authority_id: AUTH-AGENT-001
        actor_ref: "agent:*"
        role: agent
        operations: [propose, update_state]
        change_classes: [C0, C1, C2, C3]
        status: active
    ---

    # Test Registry
    """
)


def _write(root, name, front):
    (root / name).write_text(f"---\n{front}\n---\n\n# doc\n", encoding="utf-8")


def _run(root):
    proc = subprocess.run(
        [sys.executable, str(CHECKER), "--document-root", str(root)],
        capture_output=True,
        text=True,
    )
    payload = json.loads(proc.stdout or proc.stderr)
    return proc.returncode, payload


def _registry(root):
    (root / "AUTHORITY-REGISTRY-001.md").write_text(REGISTRY, encoding="utf-8")


def test_clean_when_approver_registered_and_agent_wildcarded(tmp_path):
    _registry(tmp_path)
    _write(
        tmp_path,
        "CHANGE-0001.md",
        "id: CHANGE-0001\ntype: change_record\ntitle: c\nstatus: applied\n"
        "change_class: C4\ncreated_by: agent:claude\napplied_by: agent:claude\n"
        "approvals:\n  - actor_ref: person:project-owner\n    decision: approved\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    assert payload["outcome"] == "clean"
    assert payload["hard_gaps"] == []
    assert payload["soft_gaps"] == []


def test_hard_gap_when_c4_approved_by_unregistered_person(tmp_path):
    _registry(tmp_path)
    _write(
        tmp_path,
        "CHANGE-0002.md",
        "id: CHANGE-0002\ntype: change_record\ntitle: c\nstatus: applied\n"
        "change_class: C4\ncreated_by: agent:claude\n"
        "approvals:\n  - actor_ref: person:stranger\n    decision: approved\n",
    )
    code, payload = _run(tmp_path)
    assert code == 2, "unregistered approver on a C4 change must be fail-closed"
    assert payload["outcome"] == "authority_gap"
    assert any(g["actor_ref"] == "person:stranger" for g in payload["hard_gaps"])


def test_agent_wildcard_covers_any_agent(tmp_path):
    _registry(tmp_path)
    _write(
        tmp_path,
        "CHANGE-0003.md",
        "id: CHANGE-0003\ntype: change_record\ntitle: c\nstatus: applied\n"
        "change_class: C3\ncreated_by: agent:gemini\napplied_by: agent:gemini\n"
        "approvals:\n  - actor_ref: person:project-owner\n    decision: approved\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    assert payload["outcome"] == "clean"
    assert not any(g["actor_ref"] == "agent:gemini" for g in payload["soft_gaps"])


def test_soft_gap_when_actor_unregistered(tmp_path):
    _registry(tmp_path)
    _write(
        tmp_path,
        "STATE-X.md",
        "id: STATE-X\ntype: state\ntitle: s\nstatus: active\ncreated_by: person:ghost\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0, "an unregistered actor doing baseline work is surfaced, not blocked"
    assert payload["outcome"] == "unregistered_actors"
    assert any(g["actor_ref"] == "person:ghost" for g in payload["soft_gaps"])
