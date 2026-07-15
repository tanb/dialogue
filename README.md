# Dialogue

Dialogueは、プロジェクトリポジトリから独立した共有Knowledge Repositoryを、AI Agentが一貫した方法で発見、参照、編集するためのProtocolとAgent Skillを作るプロジェクトです。

## Initial scope

プロジェクトリポジトリのルートに`.knowledge.yml`を置く。

```yaml
version: 1
source:
  type: git
  url: git@github.com:example/project-knowledge.git
  ref: main
  path: .
```

Agentは`manage-project-knowledge` Skillを使って設定を読み、指定されたGit repositoryを共有知識の保存先として参照・編集する。

初期スコープの中心は次のとおり。

- `.knowledge.yml`によるKnowledge Repository discovery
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

- [.knowledge.yml Schema](product/config/knowledge.schema.json)
- [.knowledge.yml Template](product/templates/.knowledge.yml)
- [Manage Project Knowledge Skill](product/skills/manage-project-knowledge/SKILL.md)
- [Knowledge Management Protocol](product/protocol/knowledge-management-protocol.md)

## Development validation

```sh
ruby development/scripts/validate-repository.rb
ruby development/tests/knowledge_source_test.rb
ruby development/tests/knowledge_git_e2e_test.rb
ruby development/tests/filesystem_adapter_test.rb
ruby development/tests/filesystem_cli_test.rb
ruby development/tests/trusted_approval_test.rb
```
