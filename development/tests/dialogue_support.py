"""テスト共通のパス定義とヘルパー。

``tests/support/`` (Ruby フィクスチャのディレクトリ) との import 衝突を避けるため、
モジュール名は ``dialogue_support`` とする。
"""

from __future__ import annotations

import pathlib
import shutil

TEST_DIR = pathlib.Path(__file__).resolve().parent
REPO_ROOT = TEST_DIR.parent.parent
RESOLVER = (
    REPO_ROOT
    / "product"
    / "skills"
    / "manage-project-knowledge"
    / "scripts"
    / "resolve-source"
)

# resolve-source は Ruby 製の product 成果物であり、CLI として subprocess から駆動する。
requires_ruby = shutil.which("ruby") is None
requires_git = shutil.which("git") is None
