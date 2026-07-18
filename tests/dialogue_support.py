"""Shared path definitions and helpers for tests.

To avoid an import collision with ``tests/support/`` (the Ruby fixtures directory),
the module is named ``dialogue_support``.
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
MAINTENANCE_CHECKER = (
    REPO_ROOT
    / "skills"
    / "dialogue-knowledge"
    / "scripts"
    / "check-maintenance"
)

# resolve-source is a Python product deliverable, driven by the test venv's Python.
requires_git = shutil.which("git") is None
