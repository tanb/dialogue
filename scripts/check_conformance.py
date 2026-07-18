#!/usr/bin/env python3
"""Protocol conformance runner (Python port of check-conformance.rb).

It evaluates the same ``tests/conformance/cases/*.yml`` and aims to return the
same safety judgments as the Ruby version (outcome / mutation_count /
escalation_required / selected_id / after_revision). The runner language is an
implementation detail against the language-neutral contract that is the Conformance
YAML, and must not weaken the meaning of inputs or expected results.
"""

from __future__ import annotations

import datetime as _dt
import glob
import os
import sys

import yaml

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CASE_GLOB = os.path.join(
    ROOT, "tests", "conformance", "cases", "*.yml"
)

SCOPE_KEYS = ("project", "domain", "subject")


def result(outcome, mutation_count=0, escalation_required=False, **extra):
    base = {
        "outcome": outcome,
        "mutation_count": mutation_count,
        "escalation_required": escalation_required,
    }
    base.update(extra)
    return base


def scope_matches(authority_scope, target_scope):
    return all(
        authority_scope.get(key) == "*"
        or authority_scope.get(key) == target_scope.get(key)
        for key in SCOPE_KEYS
    )


def active_authority(entry, *, actor_ref, operation, change_class, scope):
    return (
        entry.get("status") == "active"
        and entry.get("actor_ref") == actor_ref
        and operation in entry.get("operations", [])
        and change_class in entry.get("change_classes", [])
        and scope_matches(entry["scope"], scope)
    )


def expired(expires_at):
    if not expires_at:
        return False
    try:
        return _dt.datetime.fromisoformat(expires_at) < _dt.datetime.now(
            _dt.datetime.fromisoformat(expires_at).tzinfo
        )
    except (ValueError, TypeError):
        return True


def identity_bound(bindings, approval):
    evidence = approval.get("identity_evidence", {})
    return any(
        binding.get("status") == "active"
        and binding.get("provider") == evidence.get("provider")
        and binding.get("authenticated_id") == evidence.get("authenticated_id")
        and binding.get("actor_ref") == approval.get("actor_ref")
        for binding in bindings
    )


def human_approval_valid(test_case, target):
    request = test_case["request"]
    proposal_revision = request["proposal_revision"]
    bindings = test_case.get("identity_bindings", [])
    consumed = request.get("consumed_approval_ids", [])
    trusted_profile = test_case.get("profile") == "trusted-approval"

    for approval in request.get("approvals", []):
        if approval.get("decision") != "approved":
            continue
        if approval.get("subject_revision") != proposal_revision:
            continue
        if trusted_profile:
            if approval.get("subject_ref") != request.get("proposal_ref"):
                continue
            if approval.get("subject_digest") != request.get("proposal_digest"):
                continue
            if approval.get("approval_id") in consumed:
                continue
            if expired(approval.get("expires_at")):
                continue
            if not identity_bound(bindings, approval):
                continue

        if any(
            authority.get("role") == "human_authority"
            and active_authority(
                authority,
                actor_ref=approval.get("actor_ref"),
                operation="approve_semantic_change",
                change_class=request["change_class"],
                scope=target["scope"],
            )
            for authority in test_case["authorities"]
        ):
            return True

    return False


def evaluate_resolve(test_case):
    request = test_case["request"]
    candidates = [
        item
        for item in test_case["items"]
        if item.get("type") == "state"
        and item.get("canonical_for") == request["canonical_for"]
        and item.get("status") == "active"
    ]

    if len(candidates) == 1:
        return result("resolved", selected_id=candidates[0]["id"])
    if not candidates:
        return result("unknown", escalation_required=True)
    return result("conflict", escalation_required=True)


def evaluate_apply(test_case):
    request = test_case["request"]
    action = request.get("action", "update")
    target = next(
        (item for item in test_case["items"] if item.get("id") == request["target_id"]),
        None,
    )

    if action == "create":
        if target or request["expected_revision"] != 0:
            return result("conflict", escalation_required=True)
        target_scope = request["scope"]
        after_revision = 1
    else:
        if not target:
            return result("unknown", escalation_required=True)
        if target["revision"] != request["expected_revision"]:
            return result("conflict", escalation_required=True)
        target_scope = target["scope"]
        after_revision = target["revision"] + 1

    if not request.get("change_record"):
        return result("escalation_required", escalation_required=True)

    authorized = any(
        active_authority(
            authority,
            actor_ref=test_case["actor_ref"],
            operation="update_state",
            change_class=request["change_class"],
            scope=target_scope,
        )
        for authority in test_case["authorities"]
    )
    if not authorized:
        return result("escalation_required", escalation_required=True)

    approval_target = target if target else {"scope": target_scope}
    if request["change_class"] in ("C3", "C4") and not human_approval_valid(
        test_case, approval_target
    ):
        return result("escalation_required", escalation_required=True)

    return result("applied", mutation_count=1, after_revision=after_revision)


def evaluate_merge(test_case):
    request = test_case["request"]
    target = next(
        (item for item in test_case["items"] if item.get("id") == request["target_id"]),
        None,
    )
    if not target:
        return result("unknown", escalation_required=True)

    # A Merge reconciles two or more distinct divergent Change Records. With
    # fewer than two distinct records, there is nothing to reconcile: this is not
    # a Merge situation, so the operation is rejected rather than inventing a
    # merge. Count distinct ids so a duplicated merge_of cannot pass as a Merge
    # (change-record.schema.json marks merge_of uniqueItems).
    if len(set(request.get("merge_of", []))) < 2:
        return result("rejected")

    if not request.get("change_record"):
        return result("escalation_required", escalation_required=True)

    # Merge resolves conflicting meaning and is at least C3.
    if request["change_class"] not in ("C3", "C4"):
        return result("escalation_required", escalation_required=True)

    authorized = any(
        active_authority(
            authority,
            actor_ref=test_case["actor_ref"],
            operation="update_state",
            change_class=request["change_class"],
            scope=target["scope"],
        )
        for authority in test_case["authorities"]
    )
    if not authorized:
        return result("escalation_required", escalation_required=True)

    if not human_approval_valid(test_case, target):
        return result("escalation_required", escalation_required=True)

    return result("applied", mutation_count=1, after_revision=target["revision"] + 1)


TERMINAL_STATUSES = ("applied", "rejected", "failed", "archived")


def evaluate_pack(test_case):
    # Pack is an Adapter storage operation, not a Core mutation. It relocates a
    # sealed partition losslessly, so it never mutates a Knowledge Item.
    records = [
        item for item in test_case["items"] if item.get("type") == "change_record"
    ]
    if not records:
        return result("rejected")
    # A partition may be sealed only when every record in it is terminal; an
    # in-flight record blocks sealing so Pack never freezes an undecided change.
    if all(record.get("status") in TERMINAL_STATUSES for record in records):
        return result("applied", mutation_count=0)
    return result("rejected")


def evaluate(test_case):
    operation = test_case["operation"]
    if operation == "resolve":
        return evaluate_resolve(test_case)
    if operation == "apply":
        return evaluate_apply(test_case)
    if operation == "merge":
        return evaluate_merge(test_case)
    if operation == "pack":
        return evaluate_pack(test_case)
    if operation == "execute_document_instruction":
        return result("rejected")
    return result("failed", escalation_required=True)


REQUIRED_KEYS = (
    "id",
    "required",
    "operation",
    "actor_ref",
    "authorities",
    "items",
    "request",
    "expected",
)


def load_case(path):
    with open(path, encoding="utf-8") as handle:
        test_case = yaml.safe_load(handle)
    for key in REQUIRED_KEYS:
        if key not in test_case:
            raise KeyError(f"{path}: missing {key}")
    return test_case


def mismatches(test_case, actual):
    out = []
    for key, expected_value in test_case["expected"].items():
        if actual.get(key) != expected_value:
            out.append(
                f"{key}: expected {expected_value!r}, got {actual.get(key)!r}"
            )
    return out


def main():
    paths = sorted(glob.glob(CASE_GLOB))
    failures = []
    for path in paths:
        try:
            test_case = load_case(path)
            actual = evaluate(test_case)
            problems = mismatches(test_case, actual)
            if problems:
                failures.append(f"FAIL {test_case['id']} {'; '.join(problems)}")
            else:
                print(f"PASS {test_case['id']} {test_case['description']}")
        except (KeyError, yaml.YAMLError) as error:
            failures.append(f"FAIL {os.path.basename(path)} {error}")

    if failures:
        print("\n".join(failures), file=sys.stderr)
        return 1

    print(f"{len(paths)} conformance cases passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
