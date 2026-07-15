# Filesystem Adapter experiment

このディレクトリは、Knowledge Management Protocolの初期検証で作成したFilesystem AdapterとCLIを保存する。
Product v1の配布物ではなく、v1開発中は原則として機能追加を行わない。

## Contents

- `adapters/filesystem/`: Protocol操作のRuby参照実装
- `bin/dialogue`: JSON CLI
- `scripts/dialogue`: CLI wrapper

## Resume criteria

次のいずれかが実利用で必要になった場合に、Product化を再検討する。

- 複数文書更新の原子性または回復処理が必要になる
- Git以外のBackendへ共通操作を移植する
- 複数のAgent runtimeから同じ決定的操作APIを利用する

回帰確認は次で行う。

```sh
ruby development/tests/filesystem_adapter_test.rb
ruby development/tests/filesystem_cli_test.rb
ruby development/tests/trusted_approval_test.rb
```
