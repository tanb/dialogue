# frozen_string_literal: true

require "base64"
require "json"
require "minitest/autorun"
require_relative "support/filesystem_fixture"

class FilesystemAdapterTest < Minitest::Test
  include FilesystemFixture

  def test_resolves_single_active_state
    result = @workflow.resolve("example/authentication/auth-method")

    assert_equal "resolved", result["outcome"]
    assert_equal "STATE-AUTH-TEST", result["selected_id"]
    assert_equal 1, result["revision"]
  end

  def test_applies_human_approved_change_and_creates_change_record
    @workflow.propose(update_proposal("PROPOSAL-UPDATE-TEST"))
    approval = @workflow.approve("PROPOSAL-UPDATE-TEST")
    result = @workflow.apply(
      "PROPOSAL-UPDATE-TEST",
      actor_ref: "agent:editor"
    )

    state = @repository.find("STATE-AUTH-TEST")
    proposal = @repository.find("PROPOSAL-UPDATE-TEST")
    record = @repository.find(result["change_record_ref"])
    assert_equal "applied", approval["outcome"]
    assert_match(/\Asha256:[a-f0-9]{64}\z/, approval["subject_digest"])
    assert_equal "filesystem", approval.dig("identity_evidence", "provider")
    assert_equal "applied", result["outcome"]
    assert_equal "Authentication v2", state.metadata["title"]
    assert_equal 2, state.revision
    assert_equal 3, proposal.revision
    assert_equal record.id, proposal.metadata["extensions"]["change_record"]
    assert_equal "applied", record.status
    assert_equal "person:owner", record.metadata["approvals"].first["actor_ref"]
  end

  def test_applies_delegated_c2_without_human_approval
    payload = update_proposal("PROPOSAL-C2-TEST")
    payload["change_class"] = "C2"
    @workflow.propose(payload)

    result = @workflow.apply("PROPOSAL-C2-TEST", actor_ref: "agent:editor")

    proposal = @repository.find("PROPOSAL-C2-TEST")
    record = @repository.find(result["change_record_ref"])
    assert_equal "applied", result["outcome"]
    assert_equal "approved", proposal.status
    assert_equal "AUTH-AGENT-TEST", proposal.metadata["extensions"]["delegation_ref"]
    assert_empty record.metadata["approvals"]
    assert_equal "AUTH-AGENT-TEST", record.metadata["extensions"]["delegation_ref"]
  end

  def test_rejects_lost_update_after_another_actor_changes_revision
    @workflow.propose(update_proposal("PROPOSAL-STALE-TEST"))
    current = @repository.find("STATE-AUTH-TEST")
    concurrent = current.deep_copy
    concurrent.metadata["title"] = "Concurrent update"
    concurrent.metadata["revision"] = 2
    concurrent.metadata["updated_at"] = Dialogue::Clock.now
    concurrent.metadata["updated_by"] = "service:test"
    @repository.transaction([{ document: concurrent, expected_revision: 1 }])
    @workflow.approve("PROPOSAL-STALE-TEST")

    error = assert_raises(Dialogue::ProtocolError) do
      @workflow.apply("PROPOSAL-STALE-TEST", actor_ref: "agent:editor")
    end

    assert_equal "conflict", error.outcome
    assert_equal 2, @repository.find("STATE-AUTH-TEST").revision
    assert_equal "Concurrent update", @repository.find("STATE-AUTH-TEST").metadata["title"]
    assert_empty @repository.documents.select { |item| item.type == "change_record" }
  end

  def test_creates_new_state_from_revision_zero
    payload = create_state_proposal(
      "PROPOSAL-CREATE-TEST",
      "STATE-SESSION-TEST",
      "example/authentication/session-policy"
    )
    @workflow.propose(payload)
    @workflow.approve("PROPOSAL-CREATE-TEST")
    result = @workflow.apply("PROPOSAL-CREATE-TEST", actor_ref: "agent:editor")

    created = @repository.find("STATE-SESSION-TEST")
    assert_equal "applied", result["outcome"]
    assert_equal 1, created.revision
    assert_equal "active", created.status
    assert_equal "example/authentication/session-policy", created.metadata["canonical_for"]
  end

  def test_rolls_back_all_writes_when_create_would_duplicate_active_canonical
    payload = create_state_proposal(
      "PROPOSAL-DUPLICATE-TEST",
      "STATE-AUTH-DUPLICATE",
      "example/authentication/auth-method"
    )
    @workflow.propose(payload)
    @workflow.approve("PROPOSAL-DUPLICATE-TEST")

    error = assert_raises(Dialogue::ProtocolError) do
      @workflow.apply("PROPOSAL-DUPLICATE-TEST", actor_ref: "agent:editor")
    end

    assert_equal "conflict", error.outcome
    assert_nil @repository.find("STATE-AUTH-DUPLICATE")
    proposal = @repository.find("PROPOSAL-DUPLICATE-TEST")
    assert_equal 2, proposal.revision
    refute proposal.metadata["extensions"].key?("change_record")
    assert_empty @repository.documents.select { |item| item.type == "change_record" }
  end

  def test_recovers_prepared_transaction_from_marker
    state = @repository.find("STATE-AUTH-TEST")
    original = File.binread(state.path)
    damaged = state.deep_copy
    damaged.metadata["title"] = "Partial write"
    File.binwrite(state.path, damaged.render)
    marker = {
      "transaction_id" => "TX-RECOVERY-TEST",
      "state" => "prepared",
      "created_at" => Dialogue::Clock.now,
      "backups" => [
        {
          "path" => state.path.delete_prefix("#{@root}/"),
          "existed" => true,
          "content" => Base64.strict_encode64(original)
        }
      ]
    }
    File.write(File.join(@root, Dialogue::Repository::TRANSACTION_FILE), JSON.generate(marker))

    assert @repository.recover!
    assert_equal original, File.binread(state.path)
    refute File.exist?(File.join(@root, Dialogue::Repository::TRANSACTION_FILE))
  end

  def test_transaction_marker_is_private
    marker_path = File.join(@root, Dialogue::Repository::TRANSACTION_FILE)
    @repository.send(:atomic_write, marker_path, "{}\n", mode: 0o600)

    assert_equal 0o600, File.stat(marker_path).mode & 0o777
  ensure
    File.delete(marker_path) if marker_path && File.exist?(marker_path)
  end

  private

  def create_state_proposal(proposal_id, state_id, canonical_for)
    {
      "id" => proposal_id,
      "title" => "Create state",
      "scope" => scope("new-state"),
      "change_class" => "C3",
      "actor_ref" => "agent:editor",
      "targets" => [
        { "id" => state_id, "action" => "create", "expected_revision" => 0 }
      ],
      "requested_changes" => [
        {
          "field" => state_id,
          "before" => nil,
          "after" => {
            "metadata" => {
              "type" => "state",
              "title" => "Created state",
              "status" => "active",
              "scope" => scope("new-state"),
              "canonical_for" => canonical_for,
              "owners" => ["person:owner"]
            },
            "body" => "# Created state\n"
          }
        }
      ],
      "reason" => "Create test state",
      "evidence_refs" => ["EVIDENCE-TEST"],
      "impact" => "Test only"
    }
  end
end
