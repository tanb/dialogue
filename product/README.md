# Dialogue Product

このディレクトリは、利用者へ配布する成果物だけを収録する。

## Initial product scope

プロジェクトリポジトリのルートに`.knowledge.yml`を置き、Agent Skillが設定されたGit repositoryを共有Knowledge Repositoryとして発見する。Agentはそこから現在の知識を参照し、依頼された変更を編集し、変更理由を知識側へ残す。

```text
Project Repository
  └── .knowledge.yml
          ↓
Manage Project Knowledge Skill
          ↓
Knowledge Git Repository
  ├── current state
  ├── proposals
  └── change records
```

v1の必須範囲は次のとおり。

- `.knowledge.yml`の探索と検証
- Git remote、ref、document rootの解決
- Knowledge Repositoryの取得と更新
- Activeな知識の参照
- 文書の作成・編集と意味上の変更履歴
- 競合または不明な真実のHuman Escalation

Actor Identity、署名付きApproval、RAG、Git以外のBackendは必須範囲外であり、Protocol profileまたは将来のAdapterとして扱う。

## Deliverables

- `config/knowledge.schema.json`: `.knowledge.yml` v1契約
- `templates/.knowledge.yml`: 導入用テンプレート
- `skills/manage-project-knowledge/`: Agent Skill
- `protocol/`: Governance、Management Protocol、任意profile、Schema

開発用テスト、設計履歴、検証スクリプトは`../development/`に置く。
Filesystem AdapterとCLIはv1の配布対象ではなく、`../development/experiments/`に実験資産として保存する。
