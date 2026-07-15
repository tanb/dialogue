---
id: PROTOCOL-001
type: state
title: Knowledge Management Protocol
status: active
scope:
  project: dialogue
  domain: governance
  subject: knowledge-management-protocol
revision: 4
created_at: "2026-07-16T00:00:00+09:00"
updated_at: "2026-07-16T04:00:43+09:00"
created_by: agent:codex
updated_by: agent:codex
related:
  - GOVERNANCE-001
  - STATE-TRUSTED-APPROVAL-001
canonical_for: dialogue/governance/knowledge-management-protocol
owners:
  - person:project-owner
extensions:
  document_kind: specification
  version: 0.2.0
  created_time_precision: date
---

# Knowledge Management Protocol v0.2

## 1. 目的

Knowledge Item の作成、探索、変更、承認、統合、非アクティブ化、Archive、復元を、Knowledge Backend に依存しない操作として定義する。本仕様は論理モデルと事後条件を規定し、保存形式とAPI操作はAdapterへ委ねる。

## 2. 適合水準

- **Core Conformance:** 文書モデル、状態遷移、正本解決、変更適用、安全不変条件を満たす。
- **Adapter Conformance:** Core操作を特定Backendへ写像し、revision検証、権限、回復、監査を提供する。
- **Agent Conformance:** Governanceに従って操作を選択し、不明または競合時にエスカレーションする。

AdapterまたはAgentは、適合する水準と未対応の任意機能を明示しなければならない。

## 3. 表現

Knowledge Item はJSONへ損失なく変換可能な論理オブジェクトとして扱う。Markdown Backendでは、メタデータをYAML front matter、説明内容を本文として表現してよい。

JSON SchemaはDraft 2020-12を使用する。スキーマの`format`検証を実装がannotationとして扱う場合でも、Protocol検証器は日時形式を別途検証しなければならない。

未知の拡張フィールドは`extensions`オブジェクト内へ格納する。Coreフィールドと同名の拡張を定義してはならない。

## 4. 共通データモデル

すべてのKnowledge Itemは次を持たなければならない。

```yaml
id: STATE-AUTH-001
type: state
title: 認証方式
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

- `id`はRepository内で永続的かつ一意でなければならない。
- IDを再利用してはならない。
- Backend上のパスやページ名をIDとして仮定してはならない。

### 4.2 Scope

`scope`は最低限`project`、`domain`、`subject`を持つ。正本、権限、競合は同一または包含関係にあるscope内で評価する。

### 4.3 Revision

- `revision`は1以上の整数とする。
- Knowledge Itemの意味またはCoreメタデータを変更するたびに増加させる。
- 更新要求は`expected_revision`を指定しなければならない。
- 新規作成要求では`expected_revision: 0`を「同じIDの対象が存在しない」という事前条件として使用する。
- Adapterは書き込み直前に現在revisionと一致することを検証しなければならない。

### 4.4 Actor reference

Actorは`person:`、`agent:`、`service:`など、種類を含む安定した参照で表す。表示名だけを識別子として使用してはならない。

### 4.5 Related references

`related`は補助参照であり、正本、Evidence、Approval、後継など意味のある関係は専用フィールドで表す。

## 5. Knowledge Item Types

### 5.1 State

現在または候補状態を表す。

必須追加フィールド:

```yaml
canonical_for: example/authentication/auth-method
owners:
  - person:alice
```

同じ`canonical_for`に複数のActiveなStateが存在してはならない。

### 5.2 Proposal

意味変更の候補を表す。Proposalは現在状態として使用してはならない。

必須追加フィールド:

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
reason: 運用要件の変更
evidence_refs:
  - EVIDENCE-SECURITY-001
impact: 認証APIとクライアント実装を変更する
```

### 5.3 Change Record

意味変更の決定、適用、結果を追跡する。Gitコミット履歴で代替してはならない。[Trusted Approval](trusted-approval.md) profile採用時は、その追加要件にも従う。

必須追加フィールド:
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
reason: 運用要件の変更
applied_at: 2026-07-16T11:05:00+09:00
applied_by: agent:knowledge-editor
```

`status: applied`となったChange Recordの決定内容を上書きしてはならない。訂正は新しいChange Recordで行う。

### 5.4 Authority Registry

Human AuthorityとDelegationを表す。Registryの変更はC4として扱う。

必須追加フィールド:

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

許可する主要状態遷移は次のとおりとする。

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
  draft → proposed → approved → applied
                   ├→ rejected
                   └→ failed

Authority Registry:
  draft → proposed → active → superseded → archived
```

任意の状態から`archived`へ直接移動してはならない。削除はLifecycle操作ではなく、別途定義された保持ポリシーに従う管理操作とする。

## 7. Core Operations

### 7.1 Resolve

対象、scope、時点を入力し、現在の正本と根拠を返す。

1. scopeに一致するAuthority Registryと正本規則を取得する。
2. `canonical_for`、type、statusで候補を絞る。
3. 通常探索ではArchivedを除外する。
4. Active候補の一意性を検証する。
5. Change Recordとrevisionを照合する。
6. 一意なら`resolved`、競合なら`conflict`、不足なら`unknown`を返す。

検索結果が空であることだけを理由に`unknown`を`not_exists`へ変換してはならない。

### 7.2 Propose

変更クラス、対象action、対象revision、変更前後、理由、Evidence、影響を記録したProposalを作成する。既存対象のC1以上では現在revisionを必須とし、新規作成では`action: create`と`expected_revision: 0`を指定する。

### 7.3 Review and Approve

Governanceに従ってReviewerとHuman Authorityを解決する。Approvalは対象Proposalのrevisionを固定しなければならない。Approval後にProposalが変更された場合、再承認を要求する。

### 7.4 Apply

適用は次の順序で行う。

1. ActorのDelegationと変更クラスを再検証する。
2. Proposal、Approval、対象revisionを再検証する。Createでは同じIDが存在しないことを検証する。
3. 競合、重複正本、壊れた参照を検査する。
4. Change Recordを`approved`として準備する。
5. StateとChange Recordを一つのChange Setとして更新する。
6. revision、状態遷移、正本一意性、参照を事後検証する。
7. 成功時はChange Recordを`applied`、失敗時は`failed`として結果を残す。

Backendが原子的更新を提供しない場合、Adapterはtransaction markerを作成し、部分適用を検出・回復できなければならない。

### 7.5 Consolidate

Duplicate候補を比較し、残す正本、移動する内容、置換する独立記述、更新する参照をProposalとして提示する。意味を変える統合はC3とする。

### 7.6 Deactivate and Archive

- 年齢だけを根拠にInactiveまたはArchivedへ移行してはならない。
- 利用状況、後継、未完了参照、保持要件、復元方法を確認する。
- Archive後もID、来歴、Change Record、後継参照を解決可能にする。
- 通常の検索インデックスから除外し、履歴検索では明示的に含められるようにする。

### 7.7 Restore

ArchivedなKnowledge Itemは`proposed`へ戻し、現在のEvidence、競合、Authorityによる再評価を受ける。直接`active`へ戻してはならない。

## 8. Operation Result

すべての変更操作は、次の結果形式と同等の情報を返さなければならない。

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

`outcome`は`resolved`、`applied`、`rejected`、`conflict`、`unknown`、`escalation_required`、`failed`のいずれかとする。

## 9. Escalation

`conflict`、`unknown`、権限不足、Approval不足、意味的に安全でない再適用では、Failure ModelのEscalation Packageを返す。エージェントは質問、候補、Evidence、影響、選択肢、必要な決定主体を提示し、更新を停止しなければならない。

## 10. Conformance

Backend契約、信頼境界、検証順序、テスト実行要件は[Protocol Conformance Specification](protocol-conformance.md)に従う。
