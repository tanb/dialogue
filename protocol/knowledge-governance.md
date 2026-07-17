---
id: GOVERNANCE-001
type: state
title: Knowledge Governance Specification
status: active
scope: {project: dialogue, domain: governance, subject: knowledge-governance}
revision: 5
created_at: "2026-07-16T00:00:00+09:00"
updated_at: "2026-07-18T04:00:00+09:00"
created_by: agent:codex
updated_by: agent:claude
related: [PROTOCOL-001, STATE-TRUSTED-APPROVAL-001]
canonical_for: dialogue/governance/knowledge-governance
owners: ["person:project-owner"]
extensions: {document_kind: specification, version: 0.2.0, created_time_precision: date}
---

# Knowledge Governance Specification

## 1. Purpose

This specification defines decision authority, responsibility, delegation, approval, and conflict resolution for cases where multiple humans and agents handle shared knowledge. It is independent of any Knowledge Backend and states the common governance requirements that every Adapter and Agent Skill must uphold.

## 2. Scope

This specification applies to the following operations.

- Discovery, reference, creation, and editing of Knowledge Items
- Creation of Proposals and Change Records
- Approval and activation of semantic changes
- Consolidation, superseding, deactivation, archiving, and restoration
- Changes to canonical rules, authority, and the protocol itself
- Generation and use of Derived Artifacts

Data retention periods, legal preservation obligations, and organization-specific access controls are defined as additional policies.

## 3. Governance Principles

1. Final semantic decision authority belongs to humans.
2. An agent's authority is determined by explicit Delegation, not by capability.
3. Ambiguous authority, truth, or approval is not interpreted as "permitted".
4. Distinguish current state, proposals, change history, and derived artifacts.
5. Make every semantic change traceable down to its target, rationale, and deciding actor.
6. Prefer explicitly flagging a conflict and holding, over a consolidation that hides the conflict.
7. Limit authority to the minimum necessary target, operation, and duration.
8. Require approval and history for changes to Governance itself that are at least as rigorous as those in this specification.

## 4. Roles

### 4.1 Human Authority

Makes the final semantic decisions within a defined scope.

- Approves or rejects Semantic Changes.
- Decides which of conflicting Active Claims to adopt.
- Grants, modifies, and revokes Delegations.
- Explicitly approves exceptions and risk acceptance.
- Must not permit an agent to act on behalf of a Human Authority.

### 4.2 Knowledge Steward

Responsible for the quality of knowledge structure and protocol operation.

- Manages document types, canonical rules, and state transitions.
- Maintains the consistency of the Authority Registry and Delegations.
- Reviews the results of periodic maintenance.
- Coordinates resolution when the Human Authority is unclear.

### 4.3 Contributor

A human or agent that proposes Knowledge Items and changes.

- Creates Proposals accompanied by Evidence.
- Edits State Documents within its own authority.
- Makes unknowns, conflicts, and assumptions explicit rather than hiding them.

### 4.4 Reviewer

A human or agent that evaluates the validity, completeness, and impact of a change.

- Reconciles Evidence, canonical records, and related Knowledge Items.
- Points out duplication, conflicts, broken references, and missing Change Records.
- Distinguishes Review from Approval. An agent's review result is not a Human Approval.

### 4.5 Knowledge Curator

A human or agent that performs continuous maintenance of knowledge.

- Detects Duplicates, Conflicts, Staleness, and Broken References.
- Proposes consolidation, deactivation, archiving, and re-validation.
- Does not finalize semantic changes or conflict resolution unless there is an explicit Delegation.

### 4.6 Backend Custodian

Manages the availability, access control, and synchronization of the Knowledge Backend and Adapters.

- Does not interpret Backend-specific permissions more broadly than Governance-level authority.
- Maintains backups, revisions, audit records, and recoverability.
- Detects and reports synchronization failures between Backends.

A single human may hold multiple roles. For high-impact changes, an additional policy should be established that separates the proposer from the approver.

## 5. Authority Registry

Each project must have one or more Authority Registries through which Human Authority and Delegations can be discovered mechanically.

Each entry must include, at minimum, the following.

```yaml
authority_id: AUTH-001
actor_ref: person:example-user
role: human_authority
scope:
  project: example
  domains:
    - authentication
operations:
  - approve_semantic_change
  - resolve_conflict
valid_from: 2026-07-16T00:00:00+09:00
valid_until: null
delegated_by: null
status: active
```

The Registry's precedence rules must be stated explicitly. When multiple entries match the same target at equal precedence and it cannot be determined whether joint or single approval applies, this is treated as an Authority ambiguity.

Only when the [Trusted Approval](trusted-approval.md) profile is adopted do the Human Actor's Identity Binding and Approval Digest become additional requirements.

### 5.1 Bootstrap Minimal Configuration

Each Authority Registry must define at least the following two entries at initialization.

1. One or more **Human Authorities**. These are the final semantic decision-makers for the target scope, holding `approve_semantic_change`, `change_governance`, and the necessary change classes.
2. One **delegated agent role**. The default is vendor-neutral and uses `agent:*` for its `actor_ref`. Its permitted operations are limited to `propose`, `update_state`, and the like; its change classes are C0–C3; applying C3 requires Human Authority Approval; and it must not include C4 or `change_governance`.

Agent authority is bundled into a "role" and is not split per vendor name (`agent:codex`, `agent:claude`, etc.). The actions of individual agents are audited via the `created_by`/`applied_by` fields of Change Records. In operations requiring stronger guarantees, `agent:*` may be overridden with individual Identity Bindings and actor-specific authority (opt-in).

### 5.2 Safe Default for Unregistered Actors

An actor that matches no authority may, by default, only perform `read`, `search`, and `propose`. `update_state`, `approve`, and applying C1 or higher require a matching valid authority. Because a proposal is merely a draft awaiting Human approval, it may be permitted without prior registration. This makes the system fail-closed for unregistered actors (stopping semantic changes) while not blocking the proposal path.

### 5.3 Authority Gap Detection

The safe default does not halt the system, but at the same time it renders "registration omissions" invisible. The Knowledge Curator (§4.5) must mechanically reconcile the actors appearing in governed documents (`created_by`, `updated_by`, `applied_by`, `proposed_by`, `approvals[].actor_ref`) against the Authority Registry, and must detect and surface Authority gaps.

- **hard gap**: A C3 or C4 Change Record / Proposal has been approved by an actor that matches no corresponding valid Human Authority. Because a gap in approval contaminates provenance, this is fail-closed: the change is not trusted as canonical, and the system halts and escalates (F11, F12, F16).
- **soft gap**: An actor that matches no valid authority appears in a governed document. This does not halt the system and is surfaced to humans as a maintenance item.

This reconciliation must not depend on the presence of CI. It is provided as a deterministic check that an Agent Skill can run at each read, write, and maintenance point.

## 6. Operations

Governance must distinguish at least the following operations.

- `read`: Read a Knowledge Item.
- `search`: Discover candidates.
- `propose`: Propose a new creation or a change.
- `edit_nonsemantic`: Make edits that do not change meaning, such as wording, links, or formatting.
- `update_state`: Change the meaning of a State Document.
- `review`: Evaluate the validity of a change.
- `approve`: Approve a semantic change.
- `activate`: Make an approved change Active.
- `supersede`: Mark as replaced, designating a successor.
- `deactivate`: Make Inactive.
- `archive`: Exclude from normal discovery.
- `restore`: Return from Archived or Inactive to a state that can be re-evaluated.
- `change_governance`: Change authority, canonical rules, or state transitions.

Being editable on the Backend does not imply holding the authority for these operations.

## 7. Change Classes

### C0: Derived operation

Regeneration of derived artifacts, cache updates, and format validation that do not change meaning.

- May be delegated to an agent with appropriate execution authority.
- Must not change the canonical record.

### C1: Non-semantic change

Edits that do not change the meaning of a Claim, such as typos, formatting, and broken references.

- May be applied by an explicitly delegated agent.
- If the possibility that meaning changes cannot be ruled out, classify as C2 or higher.

### C2: Evidence-bound state synchronization

A change that synchronizes a State Document to mechanically verifiable Evidence and an existing Decision.

- The Human Authority may delegate its application, limited by target, Evidence, and conditions.
- Must not include new policy choices, conflict resolution, or changes in the interpretation of Evidence.

### C3: Semantic change

A change that alters project participants' judgment or actions, such as requirements, design, plans, constraints, or priorities.

- Requires the explicit Approval of a Human Authority.
- An agent may propose, analyze, review, and apply the change after approval, but cannot be the final approver.

### C4: Governance or high-impact change

A change that affects authority, canonical rules, the protocol, safety, laws and regulations, contracts, or confidentiality.

- Requires the explicit Approval of a Human Authority.
- The project should define additional conditions such as multi-person approval, expert review, and waiting periods.

When classification is uncertain, treat the change as the higher change class.

## 8. Delegation

A Delegation must, at minimum, constrain the following.

- The delegating party and the delegate
- The permitted operations
- The target scope and Knowledge Item types
- The permitted change classes
- The validity period
- The required Evidence and preconditions
- The scope of impact per action or within a period
- The audit and notification requirements
- The revocation conditions

A blanket "edit everything" must not be granted to an Agent. An expired, revoked, or mismatched Delegation is treated as an operation denial.

## 9. Approval

A valid Approval must satisfy all of the following.

- The approver can be uniquely identified.
- The approver is a Human Authority for the target scope.
- The target Proposal or change content can be identified by a revision, digest, identifier, or the like.
- It explicitly states `approved`, `rejected`, or `changes_requested`.
- It records the approval timestamp and the conditions for application.
- The target content has not been semantically changed after approval.

Silence, viewing, ambiguous assent, or a past similar approval must not be regarded as an Approval. Approvals made in chat or meetings must be transcribed or linked to a trail that can be referenced from the Change Record.

## 10. Standard Flow for Semantic Changes

1. Identify the target, scope, canonical record, and current revision.
2. Determine the change class and the required Human Authority.
3. Create a Proposal that includes Evidence, the before state, the after state, the rationale, and the impact.
4. Search for related Knowledge Items and conflicts.
5. Obtain the required Review and Approval.
6. Immediately before writing, re-verify authority, Approval, and revision.
7. Apply the State Document and the Change Record as a single Change Set.
8. Verify required metadata, references, state transitions, and canonical uniqueness.
9. Record the result, any unreflected items, and failures, and notify the necessary Actors.

If the Backend does not provide atomic updates, the Adapter must make intermediate states detectable and must have a recovery procedure.

## 11. Truth Resolution Rules

When answering a question or making a change, an agent evaluates candidates in the following order.

1. Identify the target, point in time, and scope of the question.
2. Read the Authority Registry and canonical rules.
3. For normal judgment, prefer Active candidates and exclude Archived ones.
4. Identify the explicit Source of Truth for the target scope.
5. Verify currency and provenance using Change Records and Evidence.
6. Re-confirm the results of Derived Artifacts against the canonical record.
7. If it cannot be uniquely resolved, escalate it as a Conflict or Ambiguity.

Global precedence must not be inferred from a document type's name alone. For example, whether Decision or Design takes precedence is determined by the canonical rules and point in time for the target scope.

## 12. Lifecycle governance

- `Draft → Proposed` can be executed by a Contributor.
- `Proposed → Active` requires the necessary Approval and application verification.
- `Active → Superseded` requires a reference to the successor and approval of the semantic change.
- `Active → Inactive` requires an impact assessment of discontinuation.
- `Inactive → Archived` requires verification of retention requirements and referenceability.
- `Archived → Proposed` can restore the item as a reuse candidate.
- A direct `Archived → Active` transition is prohibited.

When a periodic maintenance policy delegates deactivation or archiving, the conditions must be objective, recoverable, and auditable. Age alone must not be the sole condition.

## 13. Agent Autonomy Boundaries

An Agent with appropriate read authority may autonomously perform the following.

- Discovery, comparison, summarization, and provenance investigation
- Candidate detection of Duplicates, Conflicts, Staleness, and Broken References
- Drafting of Proposals and Change Records, and creation of escalation packages
- C0, and C1 operations within a Delegation

An Agent may apply C2 only when there is an explicit Delegation and preconditions. An Agent must not give final approval to C3 or C4.

## 14. Audit Requirements

A change operation must, at minimum, make the following traceable.

- The Actor and the role used
- The operation, target, and scope
- The revision or digest before and after the change
- The change class
- The Evidence, Proposal, Approval, and Change Record
- The execution timestamp and the result
- The Adapter and Knowledge Backend
- Failures, partial applications, and recovery operations

Audit information may be stored in Git history, but must not depend on Git history alone.

## 15. Changes to Governance

Changes to this specification, the Authority Registry, canonical rules, or the state machine are classified as C4. Approve under the rules in effect before the change; the rules after the change must not be applied retroactively. Even when establishing an emergency exception, record the deadline, scope, rationale, approver, and termination conditions.

## 16. Conformance Conditions

A Governance implementation must be able to demonstrate at least the following.

1. It can mechanically identify the Human Authority for a target scope.
2. It can reject an Agent's operations outside its Delegation.
3. It can distinguish a valid Approval from ambiguous assent.
4. It cannot make an unapproved C3 change Active.
5. It can escalate conflicting Active Claims rather than selecting one automatically.
6. It can detect a Lost update and prevent an unconditional overwrite.
7. It can exclude Archived knowledge from normal judgment.
8. It can trace a semantic change back to the Change Record and the deciding actor.
