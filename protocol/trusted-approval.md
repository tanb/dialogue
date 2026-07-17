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

## 目的

Approvalを、自己申告されたActor名ではなく、認証済み主体、承認対象の正確な内容、対象revisionへ束縛する。承認後の改変、別Proposalへの転用、期限切れ、権限失効をApply前に検出する。

本仕様は[Knowledge Governance](knowledge-governance.md)と[Knowledge Management Protocol](knowledge-management-protocol.md)を補足する任意profileである。Knowledge Repositoryが本profileを採用した場合だけ、競合時に本仕様のより厳しい要件を優先する。

## 安全不変条件

1. Human Approval操作は、CLI引数だけでHuman Actorを指定してはならない（MUST NOT）。
2. Adapterは認証Providerが返した主体IDを、ActiveなIdentity BindingでActorへ解決しなければならない（MUST）。
3. ApprovalはProposal ID、承認対象revision、内容Digestへ束縛しなければならない（MUST）。
4. Applyは対象内容からDigestを再計算し、一致しないApprovalを無効としなければならない（MUST）。
5. 期限切れ、Identity Binding失効、Authority失効、または別Proposalで消費済みのApprovalを使用してはならない（MUST NOT）。
6. 有効性を確定できない場合、意味変更を停止し、構造化された理由とともにEscalationしなければならない（MUST）。

## Identity Binding

Authority Registryは次の構造を持つ。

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

- `provider`: 認証結果を発行したBackendまたはIdentity Provider。
- `authenticated_id`: Provider内で安定した主体識別子。
- `actor_ref`: Protocol上の論理Actor。
- `assurance_level`: 認証保証の性質。値の強弱を推測してはならない。
- `valid_from` / `valid_until` / `status`: Bindingの有効期間と状態。

同じProviderと主体IDに複数のActive Bindingが一致する場合、AdapterはActorを選ばずEscalationする。

## Approval Subject

Proposalの次の要素を承認対象とする。

```text
id, type, title, scope, change_class, proposed_by,
targets, requested_changes, reason, evidence_refs, impact, body
```

ライフサイクル状態、revision、更新時刻、Approvalを格納する`extensions`は対象外とする。これによりApproval自身の追記でDigestが変わる循環を避ける。

正規化手順は次のとおりとする。

1. 上記フィールドだけを新しいObjectへ抽出する。
2. すべてのObject keyをUnicode code point順に再帰的にsortする。
3. Arrayの順序は意味を持つものとして維持する。
4. 空値と欠落を同一視せず、抽出対象の欠落はJSON `null`として表現する。
5. 余分な空白を持たないUTF-8 JSONへserializeする。
6. SHA-256を計算し、`sha256:<lowercase-hex>`として表現する。

## Approval Envelope

v0.2で新規作成するApprovalは次の全項目を持つ。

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

履歴として保存されたv0.1 Approvalは参照可能だが、新しいApplyの認可証跡として再利用してはならない。

## Approval操作

1. Proposalが`proposed`であることを確認する。
2. 認証ProviderからIdentity Evidenceを取得する。
3. Active Identity Bindingを一意に解決する。
4. 解決したActorに対象ScopeとChange ClassのHuman Authorityがあることを確認する。
5. Approval Subjectを正規化しDigestを計算する。
6. Envelopeを作成し、Proposalを`approved`または`rejected`へ遷移する。
7. 楽観的ロックにより、読み取り後にProposalが変わっていれば全体を中止する。

## Apply前検証

AdapterはC3/C4のApply前に少なくとも次を検証する。

- `decision`が`approved`である。
- `subject_ref`がApply対象Proposal IDと一致する。
- `subject_revision`が承認時revisionと一致する。
- 保存Digestと現在内容から再計算したDigestが一致する。
- `expires_at`が未設定または未来である。
- Identity BindingとHuman Authorityが現在も有効である。
- 同じ`approval_id`が別ProposalのChange Recordで消費されていない。

一件でも満たさないApprovalは無効である。有効なApprovalが残らない場合は`escalation_required`を返し、`invalid_approvals`へ機械判定可能な理由を含める。

## Filesystem Reference Adapterの保証

Filesystem AdapterはOSの実効UIDを`filesystem` Providerの主体IDとして使う。これはCLIの任意`--actor`より強いが、同じOSアカウントで動く人間操作とプロセスを区別しない`local_account`保証である。

本番Adapterは、Backendの認証済みセッション、署名済みApproval、短命CapabilityなどへIdentity Providerを置換してよい。その場合もEnvelopeとApply前検証の意味を維持しなければならない。

Agent Applyの`--actor`はDelegation識別子であり、v0.2 Filesystem Adapterではランタイム本人性を証明しない。Agent Identity Attestationは後続仕様の対象とする。
