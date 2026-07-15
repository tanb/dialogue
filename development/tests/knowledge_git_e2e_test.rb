# frozen_string_literal: true

require "fileutils"
require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

class KnowledgeGitE2ETest < Minitest::Test
  RESOLVER = File.expand_path(
    "../../product/skills/manage-project-knowledge/scripts/resolve-source",
    __dir__
  )

  def test_discovers_reads_edits_pushes_and_reloads_shared_knowledge
    with_fixture do |fixture|
      resolved = resolve_source(fixture.fetch(:project))
      checkout = File.join(fixture.fetch(:root), "agent-checkout")
      clone_source(resolved.fetch("source"), checkout)

      document_root = File.join(checkout, resolved.dig("source", "document_root"))
      state_path = File.join(document_root, "docs", "current-design.md")
      initial = File.read(state_path)
      assert_includes initial, "status: active"
      assert_includes initial, "revision: 1"
      assert_includes initial, "Session authentication"

      File.write(state_path, updated_state)
      change_path = File.join(document_root, "changes", "CHANGE-0001-auth-timeout.md")
      FileUtils.mkdir_p(File.dirname(change_path))
      File.write(change_path, change_record)
      commit_all(checkout, "docs: update authentication timeout")
      run_git!(checkout, "push", "origin", "HEAD:main")

      verifier = File.join(fixture.fetch(:root), "verifier-checkout")
      run!("git", "clone", "--branch", "main", "--single-branch", fixture.fetch(:remote), verifier)
      verified_root = File.join(verifier, "knowledge")
      verified_state = File.read(File.join(verified_root, "docs", "current-design.md"))
      verified_change = File.read(
        File.join(verified_root, "changes", "CHANGE-0001-auth-timeout.md")
      )

      assert_includes verified_state, "revision: 2"
      assert_includes verified_state, "30 minutes"
      assert_includes verified_change, "before: 15 minutes"
      assert_includes verified_change, "after: 30 minutes"
      assert_equal(
        "docs: update authentication timeout",
        run_git!(verifier, "log", "-1", "--pretty=%s").strip
      )
      refute File.exist?(File.join(fixture.fetch(:project), "knowledge"))
    end
  end

  def test_rejects_stale_concurrent_push
    with_fixture do |fixture|
      first = File.join(fixture.fetch(:root), "first-agent")
      second = File.join(fixture.fetch(:root), "second-agent")
      run!("git", "clone", "--branch", "main", fixture.fetch(:remote), first)
      run!("git", "clone", "--branch", "main", fixture.fetch(:remote), second)

      write_progress(second, "Second agent update")
      commit_all(second, "docs: second agent progress")
      run_git!(second, "push", "origin", "HEAD:main")

      write_progress(first, "First agent stale update")
      commit_all(first, "docs: first agent stale progress")
      _stdout, stderr, status = capture_git(first, "push", "origin", "HEAD:main")

      refute status.success?
      assert_match(/rejected|fetch first|non-fast-forward/i, stderr)
      assert_equal(
        "docs: second agent progress",
        run!(
          "git",
          "--git-dir",
          fixture.fetch(:remote),
          "log",
          "-1",
          "--pretty=%s",
          "main"
        ).strip
      )
    end
  end

  private

  def with_fixture
    Dir.mktmpdir("dialogue-git-e2e-") do |root|
      remote = File.join(root, "knowledge-remote.git")
      seed = File.join(root, "seed")
      project = File.join(root, "project")
      FileUtils.mkdir_p(project)
      run!("git", "init", "--bare", remote)
      run!("git", "init", seed)
      seed_knowledge(seed)
      commit_all(seed, "docs: seed shared knowledge")
      run_git!(seed, "branch", "-M", "main")
      run_git!(seed, "remote", "add", "origin", remote)
      run_git!(seed, "push", "-u", "origin", "main")
      run!("git", "--git-dir", remote, "symbolic-ref", "HEAD", "refs/heads/main")
      File.write(File.join(project, ".knowledge.yml"), knowledge_config(remote))
      yield(root: root, remote: remote, project: project)
    end
  end

  def seed_knowledge(seed)
    root = File.join(seed, "knowledge")
    FileUtils.mkdir_p(File.join(root, "docs"))
    File.write(File.join(root, "AGENTS.md"), "# Knowledge guide\n\nUse active state documents.\n")
    File.write(File.join(root, "docs", "current-design.md"), initial_state)
  end

  def clone_source(source, checkout)
    run!(
      "git",
      "clone",
      "--branch",
      source.fetch("ref"),
      "--single-branch",
      source.fetch("url"),
      checkout
    )
    assert_equal source.fetch("url"), run_git!(checkout, "remote", "get-url", "origin").strip
  end

  def resolve_source(project)
    output = run!(RbConfig.ruby, RESOLVER, "--project-root", project)
    result = JSON.parse(output)
    assert_equal "resolved", result["outcome"]
    result
  end

  def commit_all(repository, message)
    run_git!(repository, "add", ".")
    run_git!(
      repository,
      "-c",
      "user.name=Dialogue E2E",
      "-c",
      "user.email=dialogue-e2e@example.invalid",
      "commit",
      "-m",
      message
    )
  end

  def write_progress(repository, message)
    path = File.join(repository, "knowledge", "progress.md")
    File.write(path, "# Progress\n\n#{message}\n")
  end

  def run_git!(repository, *arguments)
    run!("git", "-C", repository, *arguments)
  end

  def capture_git(repository, *arguments)
    Open3.capture3("git", "-C", repository, *arguments)
  end

  def run!(*command)
    stdout, stderr, status = Open3.capture3(*command)
    assert status.success?, "#{command.join(' ')}\n#{stderr}"
    stdout
  end

  def knowledge_config(remote)
    <<~YAML
      version: 1
      source:
        type: git
        url: #{remote}
        ref: main
        path: knowledge
    YAML
  end

  def initial_state
    <<~MARKDOWN
      ---
      id: STATE-AUTH-001
      type: state
      status: active
      revision: 1
      canonical_for: example/authentication/session
      ---

      # Authentication design

      Session authentication expires after 15 minutes.
    MARKDOWN
  end

  def updated_state
    initial_state.sub("revision: 1", "revision: 2")
                 .sub("15 minutes", "30 minutes")
  end

  def change_record
    <<~MARKDOWN
      ---
      id: CHANGE-0001
      type: change_record
      status: applied
      target: STATE-AUTH-001
      ---

      # Authentication timeout changed

      before: 15 minutes
      after: 30 minutes
      reason: Align the shared design with the agreed session policy.
    MARKDOWN
  end
end
