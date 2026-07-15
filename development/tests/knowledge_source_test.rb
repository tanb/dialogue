# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

class KnowledgeSourceTest < Minitest::Test
  PROJECT_ROOT = File.expand_path("../..", __dir__)
  SCRIPT = File.expand_path(
    "../../product/skills/manage-project-knowledge/scripts/resolve-source",
    __dir__
  )

  def test_resolves_git_source_with_defaults
    with_project(<<~YAML) do |root|
      version: 1
      source:
        type: git
        url: git@example.com:team/knowledge.git
    YAML
      result = run_resolver(root)

      assert_equal "resolved", result["outcome"]
      assert_equal "git@example.com:team/knowledge.git", result.dig("source", "url")
      assert_equal "main", result.dig("source", "ref")
      assert_equal ".", result.dig("source", "document_root")
    end
  end

  def test_resolves_explicit_ref_and_document_root
    with_project(<<~YAML) do |root|
      version: 1
      source:
        type: git
        url: https://example.com/team/knowledge.git
        ref: shared
        path: projects/example
    YAML
      result = run_resolver(root)

      assert_equal "shared", result.dig("source", "ref")
      assert_equal "projects/example", result.dig("source", "document_root")
    end
  end

  def test_rejects_missing_url
    with_project(<<~YAML) do |root|
      version: 1
      source:
        type: git
    YAML
      error = run_rejected(root)

      assert_match(/source.url is required/, error["error"])
    end
  end

  def test_rejects_path_outside_repository
    with_project(<<~YAML) do |root|
      version: 1
      source:
        type: git
        url: git@example.com:team/knowledge.git
        path: ../private
    YAML
      error = run_rejected(root)

      assert_match(/must stay inside/, error["error"])
    end
  end

  def test_rejects_unknown_source_field
    with_project(<<~YAML) do |root|
      version: 1
      source:
        type: git
        url: git@example.com:team/knowledge.git
        token: secret
    YAML
      error = run_rejected(root)

      assert_match(/unknown source fields/, error["error"])
    end
  end

  def test_resolves_dialogue_colocated_knowledge_source
    result = run_resolver(PROJECT_ROOT)

    assert_equal "https://github.com/tanb/dialogue.git", result.dig("source", "url")
    assert_equal "main", result.dig("source", "ref")
    assert_equal "development/knowledge", result.dig("source", "document_root")
    assert Dir.exist?(File.join(PROJECT_ROOT, result.dig("source", "document_root")))
  end

  private

  def with_project(config)
    Dir.mktmpdir("dialogue-project-") do |root|
      File.write(File.join(root, ".knowledge.yml"), config)
      yield root
    end
  end

  def run_resolver(root)
    stdout, stderr, status = capture(root)
    assert status.success?, stderr
    JSON.parse(stdout)
  end

  def run_rejected(root)
    _stdout, stderr, status = capture(root)
    refute status.success?
    result = JSON.parse(stderr)
    assert_equal "rejected", result["outcome"]
    result
  end

  def capture(root)
    Open3.capture3(RbConfig.ruby, SCRIPT, "--project-root", root)
  end
end
