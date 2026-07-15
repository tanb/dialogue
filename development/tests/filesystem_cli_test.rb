# frozen_string_literal: true

require "json"
require "minitest/autorun"
require "open3"
require "rbconfig"
require_relative "support/filesystem_fixture"

class FilesystemCliTest < Minitest::Test
  include FilesystemFixture

  BIN = File.expand_path("../experiments/filesystem-adapter/bin/dialogue", __dir__)

  def test_cli_resolves_active_state
    result = run_cli("resolve", "--canonical", "example/authentication/auth-method")

    assert_equal "resolved", result["outcome"]
    assert_equal "STATE-AUTH-TEST", result["selected_id"]
  end

  def test_cli_executes_approved_change_end_to_end
    payload_path = File.join(@root, "proposal-input.json")
    File.write(payload_path, JSON.pretty_generate(update_proposal("PROPOSAL-CLI-TEST")))

    proposed = run_cli("propose", "--input", payload_path)
    approved = run_cli(
      "approve",
      "--proposal", "PROPOSAL-CLI-TEST"
    )
    applied = run_cli(
      "apply",
      "--proposal", "PROPOSAL-CLI-TEST",
      "--actor", "agent:editor"
    )
    validated = run_cli("validate")

    assert_equal "applied", proposed["outcome"]
    assert_equal "applied", approved["outcome"]
    assert_equal "person:owner", approved["actor_ref"]
    assert_match(/\Asha256:[a-f0-9]{64}\z/, approved["subject_digest"])
    assert_equal "applied", applied["outcome"]
    assert_equal "resolved", validated["outcome"]
    state = @repository.find("STATE-AUTH-TEST")
    assert_equal 2, state.revision
    assert_equal "Authentication v2", state.metadata["title"]
  end

  def test_cli_returns_structured_authorization_failure
    payload_path = File.join(@root, "proposal-input.json")
    File.write(payload_path, JSON.pretty_generate(update_proposal("PROPOSAL-DENIED-TEST")))
    run_cli("propose", "--input", payload_path)

    registry = @repository.find("AUTHORITY-REGISTRY-TEST").deep_copy
    registry.metadata["identity_bindings"].first["status"] = "inactive"
    registry.metadata["revision"] = 2
    registry.metadata["updated_at"] = Dialogue::Clock.now
    @repository.transaction([{ document: registry, expected_revision: 1 }])

    _stdout, stderr, status = capture_cli(
      "approve",
      "--proposal", "PROPOSAL-DENIED-TEST"
    )
    error = JSON.parse(stderr)

    refute status.success?
    assert_equal "escalation_required", error["outcome"]
    assert_equal [], error.dig("details", "candidate_actors")
  end

  def test_cli_rejects_caller_supplied_human_actor
    _stdout, stderr, status = capture_cli(
      "approve",
      "--proposal", "PROPOSAL-NOT-RELEVANT",
      "--actor", "person:owner"
    )

    refute status.success?
    assert_equal "rejected", JSON.parse(stderr)["outcome"]
    assert_match(/invalid option.*--actor/, stderr)
  end

  private

  def run_cli(*arguments)
    stdout, stderr, status = capture_cli(*arguments)
    assert status.success?, stderr
    JSON.parse(stdout)
  end

  def capture_cli(*arguments)
    Open3.capture3(RbConfig.ruby, BIN, "--root", @root, *arguments)
  end
end
