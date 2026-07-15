# Development assets

このディレクトリはDialogueを設計、検証、改善するための資産を収録し、配布成果物と分離する。

- `knowledge/`: Dialogue自身のProject Knowledge、Proposal、Change Record
- `tests/`: Unit、CLI、Protocol Conformance tests
- `scripts/`: RepositoryとConformanceの開発用検証
- `experiments/`: Product v1に含めない試作実装と、その回帰検証対象

Trusted Approvalの検証はここで継続するが、Product v1の主要導線を妨げない任意profileとして扱う。

DialogueはSelf-hosting方針を採用し、自身の意思決定を`manage-project-knowledge`のDecision Capture手順で管理する。`.knowledge.yml`はPrivate GitHub Repositoryの`main`にある`knowledge/`をco-located Knowledge rootとして指定する。
