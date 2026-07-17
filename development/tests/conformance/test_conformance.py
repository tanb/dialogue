"""Conformance のケース検証と、Ruby 版ランナーとのパリティ検証。

- ``test_case_matches_expected`` は Python 版 evaluate が各ケースの ``expected`` を
  満たすことを確認する。
- ``test_python_ruby_parity`` は同じケース集合に対して Ruby 版と Python 版が
  同一の PASS 判定に到達することを確認し、段階移植中の並走の妥当性を保証する。
"""

from __future__ import annotations

import glob
import os
import re
import shutil
import subprocess
import sys

import pytest

SCRIPTS = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "scripts"))
sys.path.insert(0, SCRIPTS)

import check_conformance as cc  # noqa: E402

CASE_PATHS = sorted(glob.glob(cc.CASE_GLOB))
RUBY_RUNNER = os.path.join(SCRIPTS, "check-conformance.rb")
PY_RUNNER = os.path.join(SCRIPTS, "check_conformance.py")


def test_cases_exist():
    assert CASE_PATHS, "conformance ケースが見つからない"


@pytest.mark.parametrize("path", CASE_PATHS, ids=lambda p: os.path.basename(p))
def test_case_matches_expected(path):
    test_case = cc.load_case(path)
    actual = cc.evaluate(test_case)
    problems = cc.mismatches(test_case, actual)
    assert not problems, f"{test_case['id']}: {'; '.join(problems)}"


def _pass_ids(output):
    return {line.split()[1] for line in output.splitlines() if line.startswith("PASS ")}


@pytest.mark.skipif(shutil.which("ruby") is None, reason="ruby 未インストール")
def test_python_ruby_parity():
    ruby = subprocess.run(
        ["ruby", RUBY_RUNNER], capture_output=True, text=True, check=False
    )
    python = subprocess.run(
        [sys.executable, PY_RUNNER], capture_output=True, text=True, check=False
    )

    assert ruby.returncode == 0, f"ruby runner failed:\n{ruby.stderr}"
    assert python.returncode == 0, f"python runner failed:\n{python.stderr}"

    ruby_ids = _pass_ids(ruby.stdout)
    python_ids = _pass_ids(python.stdout)
    assert ruby_ids == python_ids, (
        f"PASS 集合が不一致: ruby-only={ruby_ids - python_ids}, "
        f"python-only={python_ids - ruby_ids}"
    )

    def total(output):
        match = re.search(r"(\d+) conformance cases passed", output)
        return int(match.group(1)) if match else -1

    assert total(ruby.stdout) == total(python.stdout) == len(CASE_PATHS)
