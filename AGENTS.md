# Agent Guide

## Project purpose

このリポジトリでは、Knowledge Governance、Knowledge Management Protocol、およびそれらを実行する Agent Skills を設計・作成する。

## Read first

作業開始時は次の順で確認する。

1. `README.md`
2. `.dialogue.yml` を解決した Knowledge Repository の `AGENTS.md`
3. Knowledge Repository の `docs/project-charter.md`・`docs/glossary.md`・`docs/failure-model.md`
4. `protocol/knowledge-governance.md`
5. `protocol/knowledge-management-protocol.md`
6. 作業対象に最も近い局所ドキュメント
7. 関連する Proposal と Change Record（Knowledge Repository 内）

Trusted Approvalを変更するときだけ`protocol/trusted-approval.md`を追加で読む。

## Local skill activation

- 会話で永続的なプロジェクト上の意思決定が確定した場合、ユーザーがSkill名を指定していなくても`skills/dialogue-knowledge/SKILL.md`を完全に読み、Decision Capture手順を使用する。
- 明確な選択、承認、または特定可能な提案に対する実行指示を確定とみなす。議論中の案、関心表明、質問、曖昧な賛意は確定とみなさない。
- `.dialogue.yml`を解決し、設定されたGit refの専用checkoutとdocument rootをKnowledgeの正本として読み書きする。
- Dialogueは独立したPrivate Knowledge Repository`https://github.com/tanb/dialogue-dogfooding.git`の`main`トップレベルをKnowledge rootとして使用する（`.dialogue.yml`が指す）。製品リポジトリには内部の統治インスタンスを含めない。
- placeholder URLまたは接続不能な`.dialogue.yml`を作成してはならない。

## Working principles

- ドキュメントサービス固有の都合を、プロトコルの必須要件にしない。
- 現在状態を表す文書と、変更経緯を表す文書を分離する。
- Git コミット履歴を、知識の変更理由を記録する正本として扱わない。
- 複数の有効な記述が競合し、根拠から真実を確定できない場合は更新を停止し、人間へ意思決定を依頼する。
- アーカイブは削除ではない。通常探索の対象外だが、明示的な調査では参照可能な状態とする。
- 重複、矛盾、参照切れ、陳腐化を継続的な保守対象とする。
- RAG や検索インデックスは派生物とし、知識の正本にしない。
- Product v1の主導線を`.dialogue.yml`とGit Knowledge Repository discoveryに置く。
- Actor IdentityとTrusted Approvalを、採用宣言のないKnowledge Repositoryへ必須化しない。

## Change discipline

- 仕様またはプロトコルを変更するときは、変更前、変更後、理由、影響、決定主体を追跡可能にする。
- 人間の決定を推測または捏造しない。
- まだ承認されていない案を、現在有効な知識として記述しない。
- 新しいスキルは Skill Creator の規約に従い、初期化、検証、実利用による反復を行う。

## Validation

Protocol、Schema、Conformance Testを変更した場合は次を実行する。

```sh
cd development && uv run python scripts/validate_repository.py
cd development && uv run pytest
```

`uv run pytest`は、Conformanceランナー、`.dialogue.yml`解決、Skill起動ポリシー、Git E2Eを検証する。
