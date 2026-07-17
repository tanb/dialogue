"""テスト共通のパス定義とヘルパー。

``tests/support/`` (Ruby フィクスチャのディレクトリ) との import 衝突を避けるため、
モジュール名は ``dialogue_support`` とする。
"""

from __future__ import annotations

import pathlib
import shutil

TEST_DIR = pathlib.Path(__file__).resolve().parent
REPO_ROOT = TEST_DIR.parent
RESOLVER = (
    REPO_ROOT
    / "skills"
    / "dialogue-knowledge"
    / "scripts"
    / "resolve-source"
)
CHECKER = (
    REPO_ROOT
    / "skills"
    / "dialogue-knowledge"
    / "scripts"
    / "check-authority"
)

# resolve-source は Python 製の product 成果物であり、テスト用 venv の Python で駆動する。
requires_git = shutil.which("git") is None
