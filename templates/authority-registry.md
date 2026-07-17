---
id: AUTHORITY-REGISTRY-001
type: authority_registry
title: Authority Registry
status: active
scope:
  project: example
  domain: "*"
  subject: "*"
revision: 1
created_at: "2026-01-01T00:00:00+09:00"
updated_at: "2026-01-01T00:00:00+09:00"
created_by: person:project-owner
updated_by: person:project-owner
canonical_for: example/governance/authority-registry
registry_for: example
identity_bindings:
  - binding_id: IDENTITY-OWNER-001
    provider: os_account
    authenticated_id: uid:0
    actor_ref: person:project-owner
    assurance_level: local_account
    valid_from: "2026-01-01T00:00:00+09:00"
    valid_until: null
    status: active
authorities:
  # Human Authority: the human who holds the final semantic decision.
  - authority_id: AUTH-HUMAN-001
    actor_ref: person:project-owner
    role: human_authority
    scope:
      project: example
      domain: "*"
      subject: "*"
    operations:
      - read
      - search
      - propose
      - review
      - approve
      - approve_semantic_change
      - resolve_conflict
      - activate
      - supersede
      - deactivate
      - archive
      - restore
      - change_governance
    change_classes: [C0, C1, C2, C3, C4]
    valid_from: "2026-01-01T00:00:00+09:00"
    valid_until: null
    delegated_by: null
    status: active
    conditions: []
  # Delegated agent role: vendor-neutral. Covers any agent via agent:*.
  # C4 and change_governance stay human-only; C3 needs human approval.
  - authority_id: AUTH-AGENT-001
    actor_ref: "agent:*"
    role: agent
    scope:
      project: example
      domain: "*"
      subject: "*"
    operations:
      - read
      - search
      - propose
      - edit_nonsemantic
      - update_state
      - review
      - activate
      - supersede
      - deactivate
      - archive
      - restore
    change_classes: [C0, C1, C2, C3]
    valid_from: "2026-01-01T00:00:00+09:00"
    valid_until: null
    delegated_by: AUTH-HUMAN-001
    status: active
    conditions:
      - Applying C3 requires an Approval by person:project-owner for the target revision
      - "agent:* represents any delegated AI agent. Individual actors are audited via created_by/applied_by in the Change Record"
---

# Authority Registry (template)

This file is a starter template for an Authority Registry. When adopting it, replace the following.

- `project: example` and `registry_for: example` with your own project name.
- `canonical_for` with your own naming.
- `person:project-owner` with the Actor of your actual Human Authority (multiple if needed).
- `provider`/`authenticated_id`/`assurance_level` in `identity_bindings`, configured to match your operations.

**Minimal bootstrap configuration**: Have at least one Human Authority (C0–C4 and `change_governance`) and one vendor-neutral delegated agent role (`agent:*`, C0–C3, C3 requiring human approval, C4 not permitted). Handle agents under the `agent:*` role rather than splitting them by vendor name, and audit via `created_by`/`applied_by` in each Change Record. Only when stronger assurance is required, override `agent:*` with an actor-specific authority and Identity Binding.
