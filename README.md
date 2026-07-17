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

## Install

Claude Code プラグインとして導入する（管理された bundle を購読）:

```sh
/plugin marketplace add tanb/dialogue
/plugin install dialogue@dialogue
```

または skills.sh でコピー導入する:

```sh
npx skills add tanb/dialogue
```

## Repository layout

- [skills/](skills/): 配布する Agent Skill（`dialogue-knowledge`）
- [protocol/](protocol/): Knowledge Governance と Knowledge Management Protocol の仕様
- [schemas/](schemas/): `.dialogue.yml` と管理文書の JSON Schema
- [templates/](templates/): 導入用 `.dialogue.yml` テンプレート
- [dogfooding/](dogfooding/): Dialogue 自身の自己ホスティング Knowledge root（設計知識・Proposal・Change Record）
- [scripts/](scripts/) / [tests/](tests/): 検証スクリプトと pytest

配布境界は `.claude-plugin/`（plugin manifest）が宣言する。`skills/` `protocol/` `schemas/` `templates/` が配布物、`dogfooding/` `scripts/` `tests/` は内部資産。

## Product entry points

- [.dialogue.yml Schema](schemas/knowledge.schema.json)
- [.dialogue.yml Template](templates/.dialogue.yml)
- [Dialogue Knowledge Skill](skills/dialogue-knowledge/SKILL.md)
- [Knowledge Management Protocol](protocol/knowledge-management-protocol.md)

## Development validation

```sh
uv run python scripts/validate_repository.py
uv run pytest
```
