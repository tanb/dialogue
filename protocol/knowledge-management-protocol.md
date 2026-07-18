---
id: PROTOCOL-001
type: state
title: Knowledge Management Protocol
status: active
scope:
  project: dialogue
  domain: governance
  subject: knowledge-management-protocol
revision: 5
created_at: "2026-07-16T00:00:00+09:00"
updated_at: "2026-07-18T00:00:00+09:00"
created_by: agent:codex
updated_by: agent:claude
related:
  - GOVERNANCE-001
  - STATE-TRUSTED-APPROVAL-001
canonical_for: dialogue/governance/knowledge-management-protocol
owners:
  - person:project-owner
extensions:
  document_kind: specification
  version: 0.3.0
  created_time_precision: date
---

# Knowledge Management Protocol v0.3

## 1. Purpose

This specification defines the creation, discovery, modification, approval, consolidation, deactivation, Archive, and restoration of a Knowledge Item as operations that are independent of the Knowledge Backend. It specifies the logical model and postconditions, delegating the storage format and API operations to the Adapter.

## 2. Conformance Levels

- **Core Conformance:** Satisfies the document model, state transitions, canonical resolution, change application, and safety invariants.
- **Adapter Conformance:** Maps Core operations onto a specific Backend and provides revision validation, authority, recovery, and auditing.
- **Agent Conformance:** Selects operations in accordance with Governance and escalates when uncertain or in conflict.

An Adapter or Agent must state the level it conforms to and any optional features it does not support.

## 3. Representation

A Knowledge Item is treated as a logical object that can be losslessly converted to JSON. On a Markdown Backend, metadata may be represented as YAML front matter and the descriptive content as the body.

JSON Schema uses Draft 2020-12. Even when an implementation treats schema `format` validation as an annotation, the Protocol validator must separately validate date-time formats.

Unknown extension fields are stored within the `extensions` object. An extension must not be defined with the same name as a Core field.

## 4. Common Data Model

Every Knowledge Item must have the following.

```yaml
id: STATE-AUTH-001
type: state
title: Authentication method
status: active
scope:
  project: example
  domain: authentication
  subject: auth-method
revision: 3
created_at: 2026-07-01T10:00:00+09:00
updated_at: 2026-07-16T10:00:00+09:00
created_by: person:alice
updated_by: agent:knowledge-editor
related: []
extensions: {}
```

### 4.1 ID

- `id` must be persistent and unique within the Repository.
- An ID must not be reused.
- A path or page name on the Backend must not be assumed to be the ID.

### 4.2 Scope

`scope` has at minimum `project`, `domain`, and `subject`. Canonicality, authority, and conflicts are evaluated within scopes that are identical or in a containment relationship.

### 4.3 Revision

- `revision` is an integer of 1 or greater.
- Increment it each time the meaning or Core metadata of a Knowledge Item changes.
- An update request must specify `expected_revision`.
- A creation request uses `expected_revision: 0` as the precondition that "no target with the same ID exists."
- The Adapter must validate that the current revision matches immediately before writing.

### 4.4 Actor reference

An Actor is represented by a stable reference that includes its kind, such as `person:`, `agent:`, or `service:`. A display name alone must not be used as an identifier.

### 4.5 Related references

`related` is an auxiliary reference; meaningful relationships such as canonical source, Evidence, Approval, and successor are expressed by dedicated fields.

## 5. Knowledge Item Types

### 5.1 State

Represents a current or candidate state.

Required additional fields:

```yaml
canonical_for: example/authentication/auth-method
owners:
  - person:alice
```

Multiple Active States must not exist for the same `canonical_for`.

### 5.2 Proposal

Represents a candidate for a semantic change. A Proposal must not be used as a current state.

Required additional fields:

```yaml
change_class: C3
proposed_by: person:bob
targets:
  - id: STATE-AUTH-001
    action: update
    expected_revision: 3
requested_changes:
  - field: content.auth_method
    before: jwt
    after: session
reason: Change in operational requirements
evidence_refs:
  - EVIDENCE-SECURITY-001
impact: Changes the authentication API and client implementation
```

### 5.3 Change Record

Tracks the decision, application, and outcome of a semantic change. It must not be substituted by Git commit history. When the [Trusted Approval](trusted-approval.md) profile is adopted, its additional requirements must also be followed.

Required additional fields:
```yaml
change_set_id: CHANGESET-001
proposal_ref: PROPOSAL-AUTH-001
change_class: C3
decision: approved
approvals:
  - approval_id: APPROVAL-001
    actor_ref: person:alice
    decision: approved
    subject_revision: 1
    decided_at: 2026-07-16T11:00:00+09:00
targets:
  - id: STATE-AUTH-001
    action: update
    before_revision: 3
    after_revision: 4
    result: applied
reason: Change in operational requirements
applied_at: 2026-07-16T11:05:00+09:00
applied_by: agent:knowledge-editor
```

The decided content of a Change Record that has reached `status: applied` must not be overwritten. Corrections are made with a new Change Record.

#### 5.3.1 Merge

When two or more Change Records independently advance the same canonical target from the same base revision — a divergence, typically produced by concurrent branches or checkouts — they must not be renumbered, rebased, or overwritten. Reconcile them with a **Merge**: a new Change Record whose `merge_of` lists the divergent Change Records, and whose target records the reconciled `after_revision` together with the superseded divergent revisions in `reconciles`. A Merge is decided under the normal Review, Approval, and Apply flow and, because it resolves conflicting meaning, is at least C3. A Merge appends a single reconciled successor; it never mutates the records it reconciles, so it does not conflict with the immutability rule above. Change Records that touch different canonical targets do not diverge and require no Merge.

### 5.4 Authority Registry

Represents Human Authority and Delegation. A change to the Registry is treated as C4.

Required additional fields:

```yaml
registry_for: example
authorities:
  - authority_id: AUTH-001
    actor_ref: person:alice
    role: human_authority
    scope:
      project: example
      domain: authentication
      subject: "*"
    operations:
      - approve_semantic_change
      - resolve_conflict
    change_classes:
      - C3
      - C4
    valid_from: 2026-07-01T00:00:00+09:00
    valid_until: null
    delegated_by: null
    status: active
```

## 6. Lifecycle

The permitted primary state transitions are as follows.

```text
State:
  draft → proposed → active → superseded → archived
                        └────→ inactive → archived
  archived → proposed

Proposal:
  draft → proposed → approved
                   ├→ rejected
                   └→ withdrawn

Change Record:
  draft → proposed → approved → applied → archived
                   ├→ rejected → archived
                   └→ failed → archived

Authority Registry:
  draft → proposed → active → superseded → archived
```

Moving directly to `archived` from any arbitrary state must not be allowed. A Change Record may enter `archived` only from a terminal state (`applied`, `rejected`, or `failed`) under a retention policy ([7.6](#76-deactivate-and-archive)); archiving excludes it from normal discovery but preserves its decided content and keeps it referable, so it does not conflict with [5.3](#53-change-record). Deletion is not a Lifecycle operation; it is an administrative operation governed by a separately defined retention policy.

A Merge ([5.3.1](#531-merge)) introduces no new state: it is an ordinary Change Record that follows the `draft → proposed → approved → applied` path. Pack ([7.8](#78-pack-adapter-capability)) is likewise not a Lifecycle transition; it relocates already-terminal Change Records without changing their state.

## 7. Core Operations

### 7.1 Resolve

Takes a target, scope, and point in time as input and returns the current canonical record and its basis.

1. Retrieve the Authority Registry and canonical rules matching the scope.
2. Narrow candidates by `canonical_for`, type, and status.
3. Exclude Archived items in normal discovery.
4. Validate the uniqueness of the Active candidate.
5. Reconcile against Change Records and revisions.
6. Return `resolved` if unique, `conflict` if in conflict, and `unknown` if insufficient.

An `unknown` must not be converted to `not_exists` solely on the basis that the search result is empty.

### 7.2 Propose

Creates a Proposal that records the change class, target action, target revision, before-and-after values, reason, Evidence, and impact. For C1 or higher on an existing target, the current revision is required; for a new creation, specify `action: create` and `expected_revision: 0`.

### 7.3 Review and Approve

Resolve the Reviewer and Human Authority in accordance with Governance. An Approval must fix the revision of the target Proposal. If the Proposal is modified after Approval, re-approval is required.

### 7.4 Apply

Application proceeds in the following order.

1. Re-validate the Actor's Delegation and the change class.
2. Re-validate the Proposal, Approval, and target revision. For Create, validate that the same ID does not exist.
3. Inspect for conflicts, duplicate canonical records, and broken references.
4. Prepare the Change Record as `approved`.
5. Update the State and Change Record as a single Change Set.
6. Post-validate revisions, state transitions, canonical uniqueness, and references.
7. On success, leave the Change Record as `applied`; on failure, as `failed`.

If the Backend does not provide atomic updates, the Adapter must create a transaction marker and be able to detect and recover from partial application.

### 7.5 Consolidate

Compare Duplicate candidates and present, as a Proposal, the canonical record to keep, the content to move, the independent descriptions to replace, and the references to update. A consolidation that changes meaning is C3.

### 7.6 Deactivate and Archive

- A transition to Inactive or Archived must not be made on the basis of age alone.
- Confirm usage, successors, outstanding references, retention requirements, and the restoration method.
- Keep the ID, provenance, Change Record, and successor references resolvable even after Archive.
- Exclude items from the normal search index and allow them to be explicitly included in historical searches.

### 7.7 Restore

An Archived Knowledge Item is returned to `proposed` and subjected to re-evaluation against current Evidence, conflicts, and Authority. It must not be returned directly to `active`.

### 7.8 Pack (Adapter capability)

Pack relocates the Change Records of a closed partition into a smaller number of physical objects — for example, an append-only pack file plus a manifest — so that a long-lived history does not accumulate an unbounded number of files. It is a storage-layout operation performed by the Adapter, not a Core Lifecycle transition, and Core mandates only the invariants below.

- **Lossless.** The decided content of every packed Change Record is preserved byte-for-byte and is verifiable by content hash. Pack must not summarize, squash, or collapse records. The Change Record set remains the canonical ledger; a Pack must never substitute a derived summary for it.
- **Seal precondition.** A partition may be sealed only when every Change Record in it is terminal (`applied`, `rejected`, `failed`, or `archived`). An in-flight record (`draft`, `proposed`, or approved-but-not-applied) blocks sealing so that Pack never freezes an undecided change.
- **Referability.** After Pack, the ID, provenance, Approvals, and successor and `merge_of` references of every packed record remain resolvable through the manifest. Packed records are excluded from normal discovery and are included only in explicit historical investigation, exactly as for Archive ([7.6](#76-deactivate-and-archive)).
- **Immutability preserved.** Pack changes physical layout only and never rewrites decided content, so it does not conflict with [5.3](#53-change-record). Packing is relocation, not deletion.

Partitioning granularity is deployment configuration, not part of Core. An implementation selects it through the `history.pack` setting in `.dialogue.yml` — `strategy: time` with a `period`, or `strategy: count` with a `size` — and `strategy: none` disables Pack. The readable per-record sequence number resets at each partition boundary, so it is an intra-partition ordering hint and never overflows.

## 8. Operation Result

Every change operation must return information equivalent to the following result format.

```yaml
outcome: applied
operation: apply
actor_ref: agent:knowledge-editor
targets:
  - id: STATE-AUTH-001
    before_revision: 3
    after_revision: 4
change_record_ref: CHANGE-AUTH-001
warnings: []
escalation: null
```

`outcome` is one of `resolved`, `applied`, `rejected`, `conflict`, `unknown`, `escalation_required`, or `failed`.

## 9. Escalation

For `conflict`, `unknown`, insufficient authority, insufficient Approval, or a semantically unsafe re-application, return the Escalation Package of the Failure Model. The agent must present the question, candidates, Evidence, impact, options, and the required decision-maker, and must halt updates.

## 10. Conformance

The Backend contract, trust boundaries, validation order, and test execution requirements follow the [Protocol Conformance Specification](protocol-conformance.md).
