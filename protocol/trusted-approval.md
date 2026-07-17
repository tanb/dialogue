---
id: STATE-TRUSTED-APPROVAL-001
type: state
title: Trusted Approval v0.2
status: active
scope:
  project: dialogue
  domain: governance
  subject: trusted-approval
revision: 2
created_at: "2026-07-16T03:38:10+09:00"
updated_at: "2026-07-16T04:00:43+09:00"
created_by: agent:codex
updated_by: agent:codex
related:
  - PROTOCOL-001
  - GOVERNANCE-001
canonical_for: dialogue/governance/trusted-approval
owners:
  - person:project-owner
extensions:
  protocol_version: "0.2"
  document_kind: specification
  profile: optional
---

# Trusted Approval v0.2

## Purpose

Bind an Approval not to a self-declared Actor name, but to an authenticated subject, the exact content being approved, and the target revision. Detect post-approval tampering, reuse for a different Proposal, expiry, and authority revocation before Apply.

This specification is an optional profile that supplements [Knowledge Governance](knowledge-governance.md) and the [Knowledge Management Protocol](knowledge-management-protocol.md). Only when a Knowledge Repository adopts this profile do the stricter requirements of this specification take precedence in the event of a conflict.

## Safety Invariants

1. A Human Approval operation MUST NOT specify the Human Actor through CLI arguments alone.
2. The Adapter MUST resolve the subject ID returned by the authentication Provider to an Actor via an active Identity Binding.
3. An Approval MUST be bound to the Proposal ID, the approved revision, and the content Digest.
4. Apply MUST recompute the Digest from the target content and treat any Approval that does not match as invalid.
5. An Approval that is expired, whose Identity Binding is revoked, whose Authority is revoked, or that has already been consumed by a different Proposal MUST NOT be used.
6. When validity cannot be established, the semantic change MUST be halted and escalated together with a structured reason.

## Identity Binding

The Authority Registry has the following structure.

```yaml
identity_bindings:
  - binding_id: IDENTITY-FILESYSTEM-OWNER-001
    provider: filesystem
    authenticated_id: uid:501
    actor_ref: person:project-owner
    assurance_level: local_account
    valid_from: "2026-07-16T03:38:10+09:00"
    valid_until: null
    status: active
```

- `provider`: The Backend or Identity Provider that issued the authentication result.
- `authenticated_id`: A stable subject identifier within the Provider.
- `actor_ref`: The logical Actor at the Protocol level.
- `assurance_level`: The nature of the authentication assurance. The relative strength of a value MUST NOT be inferred.
- `valid_from` / `valid_until` / `status`: The validity period and status of the Binding.

If multiple active Bindings match the same Provider and subject ID, the Adapter does not select an Actor but escalates instead.

## Approval Subject

The following elements of the Proposal constitute the approval subject.

```text
id, type, title, scope, change_class, proposed_by,
targets, requested_changes, reason, evidence_refs, impact, body
```

The lifecycle state, revision, update time, and the `extensions` that store Approvals are excluded. This avoids the cycle in which appending the Approval itself would change the Digest.

The normalization procedure is as follows.

1. Extract only the fields listed above into a new Object.
2. Recursively sort all Object keys in Unicode code point order.
3. Preserve Array order as meaningful.
4. Do not treat an empty value and a missing value as equivalent; represent a missing extracted field as JSON `null`.
5. Serialize to UTF-8 JSON with no extraneous whitespace.
6. Compute SHA-256 and represent it as `sha256:<lowercase-hex>`.

## Approval Envelope

An Approval newly created in v0.2 has all of the following fields.

```yaml
approval_id: APPROVAL-EXAMPLE-001
actor_ref: person:project-owner
decision: approved
subject_ref: PROPOSAL-EXAMPLE-001
subject_revision: 1
subject_digest: sha256:<64-hex>
decided_at: "2026-07-16T03:38:10+09:00"
expires_at: null
identity_evidence:
  provider: filesystem
  authenticated_id: uid:501
  assurance_level: local_account
conditions: []
```

A v0.1 Approval preserved as history may be referenced, but MUST NOT be reused as the authorization trail for a new Apply.

## Approval Operation

1. Confirm that the Proposal is `proposed`.
2. Obtain Identity Evidence from the authentication Provider.
3. Uniquely resolve the active Identity Binding.
4. Confirm that the resolved Actor has Human Authority for the target Scope and Change Class.
5. Normalize the Approval Subject and compute the Digest.
6. Create the Envelope and transition the Proposal to `approved` or `rejected`.
7. Using optimistic locking, abort the entire operation if the Proposal has changed since it was read.

## Pre-Apply Validation

Before an Apply of C3/C4, the Adapter validates at least the following.

- `decision` is `approved`.
- `subject_ref` matches the Proposal ID being applied.
- `subject_revision` matches the revision at approval time.
- The stored Digest matches the Digest recomputed from the current content.
- `expires_at` is unset or in the future.
- The Identity Binding and Human Authority are still valid.
- The same `approval_id` has not been consumed in the Change Record of a different Proposal.

An Approval that fails even one of these is invalid. If no valid Approval remains, return `escalation_required` and include machine-decidable reasons in `invalid_approvals`.

## Guarantees of the Filesystem Reference Adapter

The Filesystem Adapter uses the OS effective UID as the subject ID of the `filesystem` Provider. This is stronger than the CLI's arbitrary `--actor`, but it is a `local_account` assurance that does not distinguish between human operations and processes running under the same OS account.

A production Adapter may replace the Identity Provider with a Backend's authenticated session, signed Approvals, short-lived Capabilities, and the like. Even then, it MUST preserve the meaning of the Envelope and the pre-Apply validation.

An Agent Apply's `--actor` is a Delegation identifier and, in the v0.2 Filesystem Adapter, does not prove runtime identity. Agent Identity Attestation is the subject of a subsequent specification.
