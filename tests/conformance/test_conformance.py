"""Conformance case validation.

- ``test_case_matches_expected`` verifies that the Python evaluate satisfies each
  case's ``expected``.
- ``test_runner_reports_all_cases_passed`` verifies that the Conformance runner
  reports all cases as PASS.
"""

from __future__ import annotations

import glob
import os
import re
import subprocess
import sys

import pytest

SCRIPTS = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "scripts"))
sys.path.insert(0, SCRIPTS)

import check_conformance as cc  # noqa: E402

CASE_PATHS = sorted(glob.glob(cc.CASE_GLOB))
PY_RUNNER = os.path.join(SCRIPTS, "check_conformance.py")


def test_cases_exist():
    assert CASE_PATHS, "no conformance cases found"


@pytest.mark.parametrize("path", CASE_PATHS, ids=lambda p: os.path.basename(p))
def test_case_matches_expected(path):
    test_case = cc.load_case(path)
    actual = cc.evaluate(test_case)
    problems = cc.mismatches(test_case, actual)
    assert not problems, f"{test_case['id']}: {'; '.join(problems)}"


def test_runner_reports_all_cases_passed():
    proc = subprocess.run(
        [sys.executable, PY_RUNNER], capture_output=True, text=True, check=False
    )
    assert proc.returncode == 0, f"runner failed:\n{proc.stderr}"

    pass_ids = {
        line.split()[1] for line in proc.stdout.splitlines() if line.startswith("PASS ")
    }
    assert len(pass_ids) == len(CASE_PATHS)

    match = re.search(r"(\d+) conformance cases passed", proc.stdout)
    assert match and int(match.group(1)) == len(CASE_PATHS)
