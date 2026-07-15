# frozen_string_literal: true

require "minitest/autorun"
require "yaml"

class SkillActivationTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)
  SKILL_PATH = File.join(ROOT, "product", "skills", "manage-project-knowledge", "SKILL.md")
  OPENAI_PATH = File.join(File.dirname(SKILL_PATH), "agents", "openai.yaml")
  AGENTS_PATH = File.join(ROOT, "AGENTS.md")

  def test_skill_allows_implicit_invocation
    metadata = YAML.safe_load(File.read(OPENAI_PATH), aliases: false)

    assert_equal true, metadata.dig("policy", "allow_implicit_invocation")
  end

  def test_skill_declares_conversation_decision_trigger
    metadata, body = parse_skill

    assert_includes metadata.fetch("description"), "even if the user does not name this Skill"
    assert_includes body, "## Capture durable decisions from conversation"
    assert_includes body, "Do not treat brainstorming"
  end

  def test_project_agent_policy_activates_local_skill
    guide = File.read(AGENTS_PATH)

    assert_includes guide, "product/skills/manage-project-knowledge/SKILL.md"
    assert_includes guide, "ユーザーがSkill名を指定していなくても"
    assert_includes guide, "placeholder URL"
  end

  private

  def parse_skill
    text = File.read(SKILL_PATH)
    match = text.match(/\A---\s*\n(.*?)\n---\s*\n(.*)\z/m)
    refute_nil match

    [YAML.safe_load(match[1], aliases: false), match[2]]
  end
end
