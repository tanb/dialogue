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
      - C3の適用にはperson:project-ownerによる対象revisionへのApprovalが必要
      - "agent:* は委任された任意のAIエージェントを表す。個々のactorはChange Recordのcreated_by/applied_byで監査する"
---

# Authority Registry (template)

このファイルは Authority Registry の起動テンプレートである。採用時に次を置き換える。

- `project: example` と `registry_for: example` を自分のプロジェクト名へ。
- `canonical_for` を自分の命名へ。
- `person:project-owner` を実際の Human Authority の Actor へ（必要なら複数）。
- `identity_bindings` の `provider`/`authenticated_id`/`assurance_level` を運用に合わせて設定する。

**Bootstrap 最小構成**: 少なくとも 1 つの Human Authority（C0–C4 と `change_governance`）と、1 つのベンダー中立な委任エージェント役割（`agent:*`, C0–C3, C3 は人間承認必須, C4 不可）を持つ。エージェントは実装名ごとに分けず `agent:*` の役割で扱い、監査は各 Change Record の `created_by`/`applied_by` で行う。より強い保証が要る場合のみ、`agent:*` を actor 固有の authority と Identity Binding で上書きする。
