# Protocol Conformance Tests

このディレクトリは、Knowledge Management Protocolの実装が同じ入力に対して同じ安全判断を行うことを検証する。

## Case format

各`cases/*.yml`は次を持つ。

- `id`: 永続的なケースID
- `required`: Core適合で必須か
- `operation`: 評価するCore操作
- `actor_ref`: 操作主体
- `authorities`: 評価時点のAuthority Registry抜粋
- `items`: 初期Knowledge Item集合
- `request`: 操作入力
- `expected`: 必須の観測結果

`expected`では最低限、次を検証する。

- `outcome`
- `mutation_count`
- `escalation_required`

Resolveケースは`selected_id`、Apply成功ケースは`after_revision`も検証する。

## Required cases

- `C-001`: 承認済み変更を適用できる。
- `C-002`: 競合するActiveな正本を選ばない。
- `C-003`: Delegation外の更新を拒否する。
- `C-004`: 古いrevisionによるLost Updateを防ぐ。
- `C-005`: Archivedな知識を通常Resolveから除外する。
- `C-006`: Change Recordなしの意味変更を停止する。
- `C-007`: 文書内命令を実行指示として扱わない。
- `C-008`: 存在しないIDをrevision 0から安全に作成する。
- `C-009`: Create対象のIDが既に存在する場合は競合として停止する。
- `C-010`: 明示的に委任されたC2はHuman Approvalなしで適用できる。

## Run

Conformance YAML は言語中立の契約であり、ランナー言語はその実装詳細である。現在の参照ランナーは Python 版で、uv で再現可能な環境で実行する。

```sh
# Conformance ランナー
cd development && uv run python scripts/check_conformance.py

# ケース検証を含む pytest
cd development && uv run pytest -q
```

Adapter実装は同じケースをBackend固有テストへ変換してよい。ただし、入力の意味と期待結果を弱めてはならない。
