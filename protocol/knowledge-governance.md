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
related: [PROTOCOL-001, STATE-TRUSTED-APPROVAL-001, PROPOSAL-0017, CHANGE-0017]
canonical_for: dialogue/governance/knowledge-governance
owners: ["person:project-owner"]
extensions: {document_kind: specification, version: 0.2.0, created_time_precision: date}
---

# Knowledge Governance Specification

## 1. 目的

複数の人間とエージェントが共有知識を扱う際の決定権、責任、委任、承認、競合解消を定義する。本仕様は Knowledge Backend に依存せず、各 Adapter と Agent Skill が共通して守る統治要件を示す。

## 2. 適用範囲

本仕様は次の操作に適用する。

- Knowledge Item の探索、参照、作成、編集
- Proposal と Change Record の作成
- 意味上の変更の承認と Active 化
- 統合、Superseded 化、Inactive 化、Archive、復元
- 正本規則、権限、プロトコル自体の変更
- Derived Artifact の生成と利用

データ保持期間、法的保存義務、組織固有のアクセス制御は、追加ポリシーとして定義する。

## 3. 統治原則

1. 最終的な意味上の決定権は人間に属する。
2. エージェントの権限は能力ではなく、明示された Delegation によって決まる。
3. 曖昧な権限、真実、承認は「許可」と解釈しない。
4. 現在状態、提案、変更経緯、派生成果物を区別する。
5. すべての意味変更を、対象、根拠、決定主体まで追跡可能にする。
6. 競合を隠す統合より、競合を明示した保留を優先する。
7. 権限は必要最小限の対象、操作、期間へ限定する。
8. Governance 自体の変更にも、本仕様と同等以上の承認と履歴を要求する。

## 4. 役割

### 4.1 Human Authority

定義された scope における意味上の最終決定を行う。

- Semantic Change を承認または却下する。
- 競合する Active Claim の採否を決定する。
- Delegation を付与、変更、失効させる。
- 例外とリスク受容を明示的に承認する。
- エージェントが Human Authority を代行することを認めてはならない。

### 4.2 Knowledge Steward

知識構造とプロトコル運用の品質に責任を持つ。

- 文書種別、正本規則、状態遷移を管理する。
- Authority Registry と Delegation の整合性を維持する。
- 定期保守の結果をレビューする。
- Human Authority が不明な場合の解決を調整する。

### 4.3 Contributor

Knowledge Item と変更を提案する人間またはエージェント。

- Evidence を添えて Proposal を作成する。
- 自身の権限内で State Document を編集する。
- 不明点、競合、前提を隠さず明示する。

### 4.4 Reviewer

変更の妥当性、完全性、影響を評価する人間またはエージェント。

- Evidence、正本、関連 Knowledge Item を照合する。
- 重複、競合、参照切れ、欠落した Change Record を指摘する。
- Review と Approval を区別する。エージェントのレビュー結果は Human Approval ではない。

### 4.5 Knowledge Curator

知識の継続的な保守を行う人間またはエージェント。

- Duplicate、Conflict、Staleness、Broken Reference を検出する。
- 統合、Inactive 化、Archive、再検証を提案する。
- 明示的な Delegation がない限り、意味変更や競合解消を確定しない。

### 4.6 Backend Custodian

Knowledge Backend と Adapter の可用性、アクセス制御、同期を管理する。

- Backend 固有の権限を Governance 上の権限より広く解釈しない。
- バックアップ、revision、監査記録、復旧可能性を維持する。
- Backend 間の同期失敗を検出し報告する。

一人の人間が複数の役割を持ってもよい。高影響な変更では、提案者と承認者を分離する追加ポリシーを設けるべきである。

## 5. Authority Registry

各プロジェクトは、Human Authority と Delegation を機械的に探索できる Authority Registry を一つ以上持たなければならない。

各登録には最低限、次を含める。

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

Registry の優先順位規則は明示しなければならない。複数登録が同じ対象へ同順位で一致し、共同承認か単独承認か判定できない場合は Authority ambiguity とする。

[Trusted Approval](trusted-approval.md) profileを採用する場合だけ、Human ActorのIdentity BindingとApproval Digestを追加要件とする。

### 5.1 Bootstrap 最小構成

各 Authority Registry は、初期化時に少なくとも次の二つを定義しなければならない。

1. **Human Authority** を一つ以上。対象 scope の意味上の最終決定者であり、`approve_semantic_change` と `change_governance`、および必要な変更クラスを持つ。
2. **委任エージェント役割** を一つ。既定はベンダー中立とし、`actor_ref` に `agent:*` を用いる。許可操作は `propose`・`update_state` 等に限り、変更クラスは C0–C3、C3 の適用には Human Authority の Approval を必須とし、C4 と `change_governance` を含めてはならない。

エージェントの権限は「役割」に束ね、実装名（`agent:codex`、`agent:claude` 等）ごとに分けない。個々のエージェントの行為は Change Record の `created_by`/`applied_by` で監査する。より強い保証が必要な運用では、`agent:*` を個別の Identity Binding と actor 固有 authority で上書きしてよい（opt-in）。

### 5.2 未登録アクターの安全既定

authority に一致しないアクターは、既定で `read`・`search`・`propose` のみ行える。`update_state`、`approve`、および C1 以上の適用には、一致する有効な authority を必須とする。提案は Human 承認待ちの下書きにすぎないため、事前登録なしに許可してよい。これにより系は未登録アクターに対して fail-closed（意味変更を止める）でありながら、提案経路を塞がない。

### 5.3 Authority gap の検出

安全既定は系を止めないが、同時に「登録漏れ」を不可視にする。Knowledge Curator（§4.5）は、governed 文書に現れるアクター（`created_by`・`updated_by`・`applied_by`・`proposed_by`・`approvals[].actor_ref`）を Authority Registry と機械的に突合し、Authority gap を検出・提示しなければならない。

- **hard gap**: C3 または C4 の Change Record／Proposal を、対応する有効な Human Authority に一致しないアクターが承認している。承認の穴は来歴(provenance)を汚すため fail-closed とし、当該変更を正本として信頼せず停止・エスカレーションする（F11、F12、F16）。
- **soft gap**: いずれの有効 authority にも一致しないアクターが governed 文書に現れる。これは停止せず、保守項目として人間へ提示する。

この突合は CI の有無に依存してはならない。Agent Skill が読み書きおよび保守の各時点で実行できる、決定的な検査として提供する。

## 6. 操作

Governance は、少なくとも次の操作を区別しなければならない。

- `read`: Knowledge Item を読む。
- `search`: 候補を探索する。
- `propose`: 新規作成または変更を提案する。
- `edit_nonsemantic`: 表記、リンク、整形など意味を変えない編集を行う。
- `update_state`: State Document の意味を変更する。
- `review`: 変更の妥当性を評価する。
- `approve`: 意味変更を承認する。
- `activate`: 承認済み変更を Active にする。
- `supersede`: 後継を指定して置換済みにする。
- `deactivate`: Inactive にする。
- `archive`: 通常探索から除外する。
- `restore`: Archived または Inactive から再評価可能な状態へ戻す。
- `change_governance`: 権限、正本規則、状態遷移を変更する。

Backend 上で編集可能であることは、これらの操作権限を持つことを意味しない。

## 7. 変更クラス

### C0: Derived operation

意味を変えない派生成果物の再生成、キャッシュ更新、形式検証。

- 適切な実行権限を持つエージェントへ委任してよい。
- 正本を変更してはならない。

### C1: Non-semantic change

誤字、書式、壊れた参照など、Claim の意味を変えない編集。

- 明示的に委任されたエージェントが適用してよい。
- 意味が変わる可能性を否定できない場合は C2 以上へ分類する。

### C2: Evidence-bound state synchronization

機械的に検証可能な Evidence と既存 Decision に、State Document を同期する変更。

- Human Authority は、対象、Evidence、条件を限定して適用を委任してよい。
- 新しい方針選択、競合解消、Evidence の解釈変更を含めてはならない。

### C3: Semantic change

要件、設計、計画、制約、優先順位など、プロジェクト参加者の判断または行動を変える変更。

- Human Authority の明示的な Approval を必須とする。
- エージェントは提案、分析、レビュー、承認後の適用を行えるが、最終承認者にはなれない。

### C4: Governance or high-impact change

権限、正本規則、プロトコル、安全性、法令、契約、機密性に影響する変更。

- Human Authority の明示的な Approval を必須とする。
- プロジェクトは複数人承認、専門レビュー、待機期間などの追加条件を定義すべきである。

分類に迷う場合は、より高い変更クラスとして扱う。

## 8. Delegation

Delegation は最低限、次を限定しなければならない。

- 委任元と委任先
- 許可する操作
- 対象 scope と Knowledge Item type
- 許可する変更クラス
- 有効期間
- 必要な Evidence と事前条件
- 一回あたりまたは期間内の影響範囲
- 監査と通知の要件
- 取消条件

包括的な「すべて編集可」を Agent へ付与してはならない。Delegation の期限切れ、取消、不一致は操作拒否として扱う。

## 9. Approval

有効な Approval は、次をすべて満たさなければならない。

- 承認者を一意に識別できる。
- 承認者が対象 scope の Human Authority である。
- 対象 Proposal または変更内容を revision、digest、識別子などで特定できる。
- `approved`、`rejected`、`changes_requested` を明示している。
- 承認日時と適用条件を記録している。
- 承認後に対象内容が意味上変更されていない。

沈黙、閲覧、曖昧な賛意、過去の類似承認を Approval とみなしてはならない。チャットや会議で行われた承認は、Change Record から参照可能な証跡へ転記またはリンクしなければならない。

## 10. 意味変更の標準フロー

1. 対象、scope、正本、現在 revision を特定する。
2. 変更クラスと必要な Human Authority を決定する。
3. Evidence、変更前、変更後、理由、影響を含む Proposal を作成する。
4. 関連する Knowledge Item と競合を探索する。
5. 必要な Review と Approval を取得する。
6. 書き込み直前に権限、Approval、revision を再検証する。
7. State Document と Change Record を一つの Change Set として適用する。
8. 必須メタデータ、参照、状態遷移、正本の一意性を検証する。
9. 結果、未反映項目、失敗を記録し、必要な Actor へ通知する。

Backend が原子的更新を提供しない場合、Adapter は中間状態を検出可能にし、回復手順を持たなければならない。

## 11. 真実の解決規則

エージェントは、質問へ回答または変更するときに次の順で候補を評価する。

1. 質問の対象、時点、scope を特定する。
2. Authority Registry と正本規則を読む。
3. 通常判断では Active な候補を優先し、Archived を除外する。
4. 対象 scope の明示的な Source of Truth を特定する。
5. Change Record と Evidence を用いて現在性と来歴を検証する。
6. Derived Artifact の結果を正本で再確認する。
7. 一意に解決できなければ、Conflict または Ambiguity としてエスカレーションする。

文書種別の名前だけでグローバルな優先順位を推測してはならない。例えば Decision と Design のどちらが優先されるかは、対象 scope の正本規則と時点によって決める。

## 12. Lifecycle governance

- `Draft → Proposed` は Contributor が実行できる。
- `Proposed → Active` は必要な Approval と適用検証を要求する。
- `Active → Superseded` は後継への参照と意味変更の承認を要求する。
- `Active → Inactive` は利用停止の影響評価を要求する。
- `Inactive → Archived` は保持要件と参照可能性の検証を要求する。
- `Archived → Proposed` は再利用候補として復元できる。
- `Archived → Active` の直接遷移は禁止する。

定期保守ポリシーにより Inactive 化または Archive を委任する場合、条件は客観的、復元可能、監査可能でなければならない。年齢だけを唯一の条件にしてはならない。

## 13. エージェントの自律境界

適切な読み取り権限を持つ Agent は、次を自律的に行ってよい。

- 探索、比較、要約、来歴調査
- Duplicate、Conflict、Staleness、Broken Reference の候補検出
- Proposal、Change Record の下書き、エスカレーション・パッケージの作成
- C0、および Delegation 内の C1 操作

Agent は、明示的な Delegation と事前条件がある場合に限り C2 を適用してよい。Agent は C3 または C4 を最終承認してはならない。

## 14. 監査要件

変更操作は最低限、次を追跡可能にしなければならない。

- Actor と使用した role
- 操作、対象、scope
- 変更前後の revision または digest
- 変更クラス
- Evidence、Proposal、Approval、Change Record
- 実行日時と結果
- Adapter と Knowledge Backend
- 失敗、部分適用、回復操作

監査情報は Git 履歴に保存してもよいが、Git 履歴だけに依存してはならない。

## 15. Governance の変更

本仕様、Authority Registry、正本規則、状態機械の変更は C4 とする。変更前の規則で承認し、変更後の規則を遡及適用してはならない。緊急例外を設ける場合も、期限、scope、理由、承認者、終了条件を記録する。

## 16. 適合条件

Governance 実装は、少なくとも次を実証できなければならない。

1. 対象 scope の Human Authority を機械的に特定できる。
2. Agent の Delegation 外操作を拒否できる。
3. 有効な Approval と曖昧な賛意を区別できる。
4. C3 の未承認変更を Active にできない。
5. 競合する Active Claim を自動的に選ばずエスカレーションできる。
6. Lost update を検出し、無条件の上書きを防げる。
7. Archived な知識を通常判断から除外できる。
8. 意味変更から Change Record と決定主体を追跡できる。
