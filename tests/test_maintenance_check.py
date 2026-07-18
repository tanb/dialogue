"""Pin the contract of check-maintenance (continuous knowledge-maintenance detection).

check-maintenance is a product deliverable, driven by the test venv's Python.
It detects the six maintenance categories and splits them into a fail-closed
``blocking`` tier (a canonical conflict) and a non-blocking ``review`` tier.
"""

from __future__ import annotations

import json
import subprocess
import sys

from dialogue_support import MAINTENANCE_CHECKER


def _write(root, name, front, body="# doc\n"):
    (root / name).write_text(f"---\n{front}\n---\n\n{body}", encoding="utf-8")


def _run(root):
    proc = subprocess.run(
        [sys.executable, str(MAINTENANCE_CHECKER), "--document-root", str(root)],
        capture_output=True,
        text=True,
    )
    payload = json.loads(proc.stdout or proc.stderr)
    return proc.returncode, payload


def _categories(findings):
    return {f["category"] for f in findings}


def test_clean_repository_is_clean(tmp_path):
    _write(
        tmp_path,
        "STATE-A.md",
        "id: STATE-A\ntype: state\ntitle: a\nstatus: active\n"
        "scope:\n  project: p\n  domain: d\n  subject: a\n"
        "canonical_for: p/d/a\n",
    )
    _write(
        tmp_path,
        "PROPOSAL-0001.md",
        "id: PROPOSAL-0001\ntype: proposal\ntitle: pr\nstatus: approved\n"
        "change_class: C3\nproposal_ref: null\n"
        "extensions:\n  change_record: CHANGE-0001\n",
    )
    _write(
        tmp_path,
        "CHANGE-0001.md",
        "id: CHANGE-0001\ntype: change_record\ntitle: c\nstatus: applied\n"
        "change_class: C3\nproposal_ref: PROPOSAL-0001\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    assert payload["outcome"] == "clean"
    assert payload["blocking"] == []
    assert payload["review"] == []


def test_canonical_conflict_is_fail_closed(tmp_path):
    for name in ("STATE-A", "STATE-B"):
        _write(
            tmp_path,
            f"{name}.md",
            f"id: {name}\ntype: state\ntitle: s\nstatus: active\n"
            f"scope:\n  project: p\n  domain: d\n  subject: {name}\n"
            "canonical_for: p/d/same\n",
        )
    code, payload = _run(tmp_path)
    assert code == 2, "two Active States claiming one canonical_for must be fail-closed"
    assert payload["outcome"] == "integrity_violation"
    assert "conflict" in _categories(payload["blocking"])


def test_duplicate_scope_is_review(tmp_path):
    for name in ("STATE-A", "STATE-B"):
        _write(
            tmp_path,
            f"{name}.md",
            f"id: {name}\ntype: state\ntitle: s\nstatus: active\n"
            "scope:\n  project: p\n  domain: d\n  subject: dup\n"
            f"canonical_for: p/d/{name}\n",
        )
    code, payload = _run(tmp_path)
    assert code == 0
    assert payload["outcome"] == "maintenance_items"
    assert "duplicate" in _categories(payload["review"])


def test_broken_structural_reference_is_review(tmp_path):
    _write(
        tmp_path,
        "CHANGE-0002.md",
        "id: CHANGE-0002\ntype: change_record\ntitle: c\nstatus: applied\n"
        "change_class: C3\nproposal_ref: PROPOSAL-9999\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    assert "broken_reference" in _categories(payload["review"])
    assert any(f.get("missing_ref") == "PROPOSAL-9999" for f in payload["review"])


def test_free_form_related_is_not_flagged(tmp_path):
    # `related` may point at protocol ids that live outside this root.
    _write(
        tmp_path,
        "STATE-A.md",
        "id: STATE-A\ntype: state\ntitle: a\nstatus: active\n"
        "scope:\n  project: p\n  domain: d\n  subject: a\n"
        "canonical_for: p/d/a\n"
        "related:\n  - GOVERNANCE-001\n  - CONFORMANCE-001\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    assert payload["outcome"] == "clean"


def test_missing_change_record_is_review(tmp_path):
    _write(
        tmp_path,
        "PROPOSAL-0003.md",
        "id: PROPOSAL-0003\ntype: proposal\ntitle: pr\nstatus: approved\n"
        "change_class: C4\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    assert "missing_change_record" in _categories(payload["review"])


def test_abandoned_pending_proposal_is_staleness(tmp_path):
    _write(
        tmp_path,
        "PROPOSAL-0004.md",
        "id: PROPOSAL-0004\ntype: proposal\ntitle: pr\nstatus: proposed\n"
        "change_class: C3\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    assert "staleness" in _categories(payload["review"])


def test_derived_artifact_drift_is_review(tmp_path):
    _write(
        tmp_path,
        "STATE-SRC.md",
        "id: STATE-SRC\ntype: state\ntitle: s\nstatus: active\nrevision: 5\n"
        "scope:\n  project: p\n  domain: d\n  subject: src\n"
        "canonical_for: p/d/src\n",
    )
    _write(
        tmp_path,
        "INDEX.md",
        "id: INDEX-001\ntype: state\ntitle: idx\nstatus: active\n"
        "scope:\n  project: p\n  domain: d\n  subject: idx\n"
        "canonical_for: p/d/idx\n"
        "extensions:\n  derived_from: STATE-SRC\n  source_revision: 3\n",
    )
    code, payload = _run(tmp_path)
    assert code == 0
    drift = [f for f in payload["review"] if f["category"] == "derived_drift"]
    assert drift and drift[0]["current_revision"] == 5
