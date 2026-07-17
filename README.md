# Dialogue

Dialogueは、プロジェクトリポジトリから独立した共有Knowledge Repositoryを、AI Agentが一貫した方法で発見、参照、編集するためのProtocolとAgent Skillを作るプロジェクトです。

## Initial scope

プロジェクトリポジトリのルートに`.dialogue.yml`を置く。

```yaml
version: 1
source:
  type: git
  url: git@github.com:example/project-knowledge.git
  ref: main
  path: .
```

Agentは`dialogue-knowledge` Skillを使って設定を読み、指定されたGit repositoryを共有知識の保存先として参照・編集する。

初期スコープの中心は次のとおり。

- `.dialogue.yml`によるKnowledge Repository discovery
- Git repositoryへのアクセスと同期
- 現在の計画、設計、決定、タスク、進捗の参照
- 文書の作成と編集
- Git履歴とは独立した意味上のChange Record
- 重複、競合、不明な真実のHuman Escalation

Actor Identityや署名付きApprovalは重要なセキュリティ拡張だが、MVPの必須導線ではない。

## Repository layout

- [product/](product/): 利用者へ配布する成果物
- [development/](development/): 設計知識、テスト、検証スクリプト
- [Product scope](product/README.md)
- [Development assets](development/README.md)

## Product entry points

- [.dialogue.yml Schema](product/config/knowledge.schema.json)
- [.dialogue.yml Template](product/templates/.dialogue.yml)
- [Dialogue Knowledge Skill](product/skills/dialogue-knowledge/SKILL.md)
- [Knowledge Management Protocol](product/protocol/knowledge-management-protocol.md)

## Development validation

```sh
cd development && uv run python scripts/validate_repository.py
cd development && uv run pytest
```
