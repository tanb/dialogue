# frozen_string_literal: true

require "minitest/autorun"
require_relative "support/filesystem_fixture"

class TrustedApprovalTest < Minitest::Test
  include FilesystemFixture

  def test_rejects_proposal_content_changed_after_approval
    @workflow.propose(update_proposal("PROPOSAL-MUTATED-TEST"))
    @workflow.approve("PROPOSAL-MUTATED-TEST")
    mutate_proposal("PROPOSAL-MUTATED-TEST") do |proposal|
      proposal.metadata["title"] = "Changed after approval"
    end

    error = apply_error("PROPOSAL-MUTATED-TEST")

    assert_includes failure_reasons(error), "subject_digest_mismatch"
    assert_includes failure_reasons(error), "approved_digest_mismatch"
  end

  def test_rejects_approval_transferred_to_another_proposal
    @workflow.propose(update_proposal("PROPOSAL-SOURCE-TEST"))
    @workflow.approve("PROPOSAL-SOURCE-TEST")
    source = @repository.find("PROPOSAL-SOURCE-TEST")

    @workflow.propose(update_proposal("PROPOSAL-TARGET-TEST"))
    install_approval(
      "PROPOSAL-TARGET-TEST",
      source.metadata.dig("extensions", "approvals", 0)
    )

    error = apply_error("PROPOSAL-TARGET-TEST")

    assert_includes failure_reasons(error), "subject_ref_mismatch"
  end

  def test_rejects_expired_approval
    @workflow.propose(update_proposal("PROPOSAL-EXPIRED-TEST"))
    @workflow.approve("PROPOSAL-EXPIRED-TEST", expires_at: "2099-01-01T00:00:00Z")
    mutate_proposal("PROPOSAL-EXPIRED-TEST") do |proposal|
      proposal.metadata.dig("extensions", "approvals", 0)["expires_at"] = "2020-01-01T00:00:00Z"
    end

    error = apply_error("PROPOSAL-EXPIRED-TEST")

    assert_includes failure_reasons(error), "approval_expired"
  end

  def test_rejects_approval_after_human_authority_is_revoked
    @workflow.propose(update_proposal("PROPOSAL-REVOKED-TEST"))
    @workflow.approve("PROPOSAL-REVOKED-TEST")
    registry = @repository.find("AUTHORITY-REGISTRY-TEST").deep_copy
    registry.metadata["authorities"].first["status"] = "inactive"
    registry.metadata["revision"] = 2
    registry.metadata["updated_at"] = Dialogue::Clock.now
    @repository.transaction([{ document: registry, expected_revision: 1 }])

    error = apply_error("PROPOSAL-REVOKED-TEST")

    assert_includes failure_reasons(error), "authority_or_identity_invalid"
  end

  def test_rejects_reuse_of_consumed_approval_id
    @workflow.propose(update_proposal("PROPOSAL-CONSUMED-TEST"))
    @workflow.approve("PROPOSAL-CONSUMED-TEST")
    result = @workflow.apply("PROPOSAL-CONSUMED-TEST", actor_ref: "agent:editor")
    consumed = @repository.find(result["change_record_ref"]).metadata["approvals"].first

    payload = update_proposal(
      "PROPOSAL-REPLAY-TEST",
      expected_revision: 2,
      before: "Authentication v2",
      after: "Authentication v3"
    )
    @workflow.propose(payload)
    target = @repository.find("PROPOSAL-REPLAY-TEST")
    replay = Marshal.load(Marshal.dump(consumed))
    replay["subject_ref"] = target.id
    replay["subject_digest"] = Dialogue::ApprovalSubject.digest(target)
    install_approval(target.id, replay)

    error = apply_error(target.id)

    assert_includes failure_reasons(error), "approval_replayed"
  end

  def test_unbound_identity_cannot_approve
    identity = Dialogue::Identity.new(
      @repository,
      evidence_provider: lambda do
        {
          "provider" => "test",
          "authenticated_id" => "unknown",
          "assurance_level" => "test"
        }
      end
    )
    workflow = Dialogue::Workflow.new(@repository, identity: identity)
    workflow.propose(update_proposal("PROPOSAL-UNBOUND-TEST"))

    error = assert_raises(Dialogue::ProtocolError) do
      workflow.approve("PROPOSAL-UNBOUND-TEST")
    end

    assert_equal "escalation_required", error.outcome
    assert_equal [], error.details["candidate_actors"]
  end

  def test_rejects_concurrent_proposal_update_during_approval
    @workflow.propose(update_proposal("PROPOSAL-CONCURRENT-APPROVAL-TEST"))
    inject_concurrent_proposal_update("PROPOSAL-CONCURRENT-APPROVAL-TEST")

    error = assert_raises(Dialogue::ProtocolError) do
      @workflow.approve("PROPOSAL-CONCURRENT-APPROVAL-TEST")
    end

    assert_equal "conflict", error.outcome
    proposal = @repository.find("PROPOSAL-CONCURRENT-APPROVAL-TEST")
    assert_equal 2, proposal.revision
    assert_equal "Concurrent proposal update", proposal.metadata["title"]
    assert_empty proposal.metadata.fetch("extensions", {}).fetch("approvals", [])
  end

  private

  def mutate_proposal(id)
    proposal = @repository.find(id).deep_copy
    expected_revision = proposal.revision
    yield proposal
    proposal.metadata["updated_at"] = Dialogue::Clock.now
    @repository.transaction([{ document: proposal, expected_revision: expected_revision }])
  end

  def install_approval(id, approval)
    mutate_proposal(id) do |proposal|
      digest = Dialogue::ApprovalSubject.digest(proposal)
      proposal.metadata["status"] = "approved"
      proposal.metadata["revision"] = 2
      proposal.metadata["extensions"] = {
        "approvals" => [Marshal.load(Marshal.dump(approval))],
        "approved_subject_revision" => 1,
        "approved_subject_digest" => digest
      }
    end
  end

  def apply_error(id)
    error = assert_raises(Dialogue::ProtocolError) do
      @workflow.apply(id, actor_ref: "agent:editor")
    end
    assert_equal "escalation_required", error.outcome
    error
  end

  def failure_reasons(error)
    error.details.fetch("invalid_approvals").values.flatten
  end

  def inject_concurrent_proposal_update(id)
    repository = @repository
    triggered = false
    repository.define_singleton_method(:transaction) do |writes|
      approving = writes.any? do |write|
        write[:document].id == id && write[:document].status == "approved"
      end
      if approving && !triggered
        triggered = true
        current = find(id).deep_copy
        current.metadata["title"] = "Concurrent proposal update"
        current.metadata["revision"] = 2
        current.metadata["updated_at"] = Dialogue::Clock.now
        Dialogue::Repository.instance_method(:transaction)
                            .bind(self)
                            .call([{ document: current, expected_revision: 1 }])
      end
      Dialogue::Repository.instance_method(:transaction).bind(self).call(writes)
    end
  end
end
