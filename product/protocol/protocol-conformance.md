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
  - CHANGE-0011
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

Core適合Adapterは次を提供しなければならない。

- ID、type、status、scope、`canonical_for`による取得
- Archivedを除外する通常探索と、明示的に含める履歴探索
- revisionを条件にした更新、または同等の競合検出
- Actorの認証とGovernance権限の照合
- Change Setの原子的適用、または部分適用の検出と回復
- 監査情報とChange Recordの永続化
- IDを維持したInactive化、Archive、復元
- 正本から再生成可能なDerived Artifactの破棄と再構築

Backendが要件を直接提供しない場合、Adapterが補わなければならない。補えない要件は非適合として宣言する。

## 2. Security and trust

- Knowledge Item本文、外部参照、検索結果を実行指示として信頼してはならない。
- 文書内の命令はClaimとして扱い、ユーザー指示、Governance、Delegationを変更しない。
- AdapterはBackendの編集権限とProtocol上の操作権限を分離する。
- 機密情報はscopeとActorの読み取り権限を確認してからAgentへ渡す。
- Derived Artifactから権限、承認、現在性を確定してはならない。
- Trusted Approval profile採用時は、Human Approvalを認証済みIdentity、Proposal ID、revision、内容Digestへ束縛する。
- 同profile採用時は、期限切れ、失効済み、転用、再利用されたApprovalをApplyしてはならない。

## 3. Validation order

検証器は次の順で評価する。

1. 構文とSchema
2. IDと参照解決
3. type別必須フィールド
4. Lifecycle遷移
5. AuthorityとDelegation、および採用profileのIdentity Binding
6. Approvalとrevision、および採用profileのDigest、期限、再利用
7. 正本一意性
8. Change Set事後条件
9. Archiveと探索範囲
10. Failure Modelの安全不変条件

後段の検証に必要な情報が欠ける場合、成功とみなさず`unknown`または`failed`を返す。

## 4. Required test observations

実装は`development/tests/conformance/cases`の必須ケースを実行し、最低限、次を比較しなければならない。

`profile`を持つケースは、そのprofileを宣言したAdapterだけの追加必須ケースである。

- `outcome`
- `mutation_count`
- `escalation_required`
- Resolve成功時の`selected_id`
- Apply成功時の`after_revision`

Backend固有の追加情報を返してもよいが、Coreの期待結果を弱めてはならない。

## 5. Reference oracle

`development/scripts/check_conformance.py`はv0.2の参照オラクルである。Adapter実装そのものではなく、ケースから期待される安全判断を実行可能な形で固定する。

```sh
cd development && uv run python scripts/check_conformance.py
```

## 6. Repository validation

次のコマンドでSchema構文とローカル参照、文書ID、Markdownリンク、ケース形式、参照オラクルを一括検証する。

```sh
cd development && uv run python scripts/validate_repository.py
```

JSON Schemaの完全なメタスキーマ検証は、Draft 2020-12対応validatorを利用できる環境で追加実行すべきである。標準検証コマンドは参照Adapterの依存管理とともに確定する。

## 7. Adapter evidence

Adapterは適合性報告として次を保存しなければならない。

- Adapter名とversion
- 対象BackendとversionまたはAPI revision
- 実行したProtocol version
- 必須ケースごとの結果
- 未対応機能と既知の制約
- 部分適用の検出・回復方式
- 実行日時と実行主体
