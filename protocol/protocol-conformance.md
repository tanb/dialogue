---
id: CONFORMANCE-001
type: state
title: Protocol Conformance Specification
status: active
scope:
  project: dialogue
  domain: governance
  subject: protocol-conformance
revision: 5
created_at: "2026-07-16T00:00:00+09:00"
updated_at: "2026-07-17T22:55:37+09:00"
created_by: agent:codex
updated_by: agent:claude
related:
  - PROTOCOL-001
  - GOVERNANCE-001
  - STATE-TRUSTED-APPROVAL-001
canonical_for: dialogue/governance/protocol-conformance
owners:
  - person:project-owner
extensions:
  document_kind: specification
  version: 0.2.0
  created_time_precision: date
---

# Protocol Conformance Specification v0.2

## 1. Backend Contract

A Core-conformant Adapter must provide the following.

- Retrieval by ID, type, status, scope, and `canonical_for`
- Normal discovery that excludes Archived items, and historical discovery that explicitly includes them
- Updates conditioned on revision, or an equivalent conflict detection
- Actor authentication and reconciliation against Governance authority
- Atomic application of a Change Set, or detection and recovery of partial application
- Persistence of audit information and Change Records
- Deactivation, Archive, and restoration that preserve the ID
- Discarding and rebuilding of Derived Artifacts that can be regenerated from the canonical record

If the Backend does not directly provide a requirement, the Adapter must supply it. A requirement that cannot be supplied is declared as non-conformant.

## 2. Security and trust

- The body of a Knowledge Item, external references, and search results must not be trusted as executable instructions.
- Instructions within a document are treated as Claims and do not modify user instructions, Governance, or Delegation.
- The Adapter separates the Backend's edit permissions from the Protocol's operation permissions.
- Confidential information is passed to the Agent only after confirming the scope and the Actor's read permissions.
- Authority, approval, and currency must not be determined from a Derived Artifact.
- When the Trusted Approval profile is adopted, bind Human Approval to the authenticated Identity, Proposal ID, revision, and content Digest.
- When the same profile is adopted, an expired, revoked, repurposed, or reused Approval must not be applied.

## 3. Validation order

The validator evaluates in the following order.

1. Syntax and Schema
2. ID and reference resolution
3. Type-specific required fields
4. Lifecycle transitions
5. Authority and Delegation, and the Identity Binding of the adopted profile
6. Approval and revision, and the Digest, expiration, and reuse of the adopted profile
7. Canonical uniqueness
8. Change Set postconditions
9. Archive and discovery scope
10. Safety invariants of the Failure Model

If information required for a later validation stage is missing, do not treat it as success; return `unknown` or `failed`.

## 4. Required test observations

An implementation must run the required cases in `tests/conformance/cases` and, at minimum, compare the following.

Cases that have a `profile` are additional required cases only for Adapters that declared that profile.

- `outcome`
- `mutation_count`
- `escalation_required`
- `selected_id` on a successful Resolve
- `after_revision` on a successful Apply

Backend-specific additional information may be returned, but it must not weaken the Core expected results.

## 5. Reference oracle

`scripts/check_conformance.py` is the reference oracle for v0.2. It is not the Adapter implementation itself; rather, it fixes, in an executable form, the safety decisions expected from the cases.

```sh
uv run python scripts/check_conformance.py
```

## 6. Repository validation

The following command validates Schema syntax and local references, document IDs, Markdown links, case format, and the reference oracle all at once.

```sh
uv run python scripts/validate_repository.py
```

Full meta-schema validation of the JSON Schema should be additionally run in an environment where a Draft 2020-12-capable validator is available. The standard validation command is finalized together with the dependency management of the reference Adapter.

## 7. Adapter evidence

An Adapter must retain the following as its conformance report.

- Adapter name and version
- Target Backend and its version or API revision
- The Protocol version that was executed
- Results for each required case
- Unsupported features and known limitations
- The detection and recovery method for partial application
- Execution timestamp and executing actor
