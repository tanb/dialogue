"""Validate the Skill's implicit activation policy and project conventions (ported from skill_activation_test.rb)."""

from __future__ import annotations

import re

import yaml

from dialogue_support import REPO_ROOT

SKILL_PATH = REPO_ROOT / "skills" / "dialogue-knowledge" / "SKILL.md"
OPENAI_PATH = SKILL_PATH.parent / "agents" / "openai.yaml"
AGENTS_PATH = REPO_ROOT / "AGENTS.md"


def _parse_skill():
    text = SKILL_PATH.read_text(encoding="utf-8")
    match = re.match(r"\A---\s*\n(.*?)\n---\s*\n(.*)\Z", text, re.DOTALL)
    assert match is not None
    return yaml.safe_load(match.group(1)), match.group(2)


def test_skill_allows_implicit_invocation():
    metadata = yaml.safe_load(OPENAI_PATH.read_text(encoding="utf-8"))

    assert metadata["policy"]["allow_implicit_invocation"] is True


def test_skill_declares_conversation_decision_trigger():
    metadata, body = _parse_skill()

    assert "even if the user does not name this Skill" in metadata["description"]
    assert "## Capture durable decisions from conversation" in body
    assert "Do not treat brainstorming" in body


def test_project_agent_policy_activates_local_skill():
    guide = AGENTS_PATH.read_text(encoding="utf-8")

    assert "skills/dialogue-knowledge/SKILL.md" in guide
    assert "even if the user has not named the Skill" in guide
    assert "placeholder URL" in guide
