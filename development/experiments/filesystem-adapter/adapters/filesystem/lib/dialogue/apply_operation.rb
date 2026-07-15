# frozen_string_literal: true

require "securerandom"
require_relative "authority"
require_relative "approval_subject"

module Dialogue
  class ApplyOperation
    PROTECTED_FIELDS = %w[id type revision created_at created_by].freeze
    ACTION_STATUS = {
      "supersede" => "superseded",
      "deactivate" => "inactive",
      "archive" => "archived",
      "restore" => "proposed"
    }.freeze

    attr_reader :repository, :authority

    def initialize(repository, authority)
      @repository = repository
      @authority = authority
    end

    def run(proposal_id, actor_ref:)
      proposal = repository.find(proposal_id)
      raise ProtocolError.new("proposal #{proposal_id} not found", outcome: "unknown") unless proposal
      raise ProtocolError, "#{proposal_id} is not a proposal" unless proposal.type == "proposal"
      human_approval_required = %w[C3 C4].include?(proposal.metadata["change_class"])
      if human_approval_required && proposal.status != "approved"
        raise ProtocolError.new("proposal is not approved", outcome: "escalation_required")
      end
      unless human_approval_required || %w[proposed approved].include?(proposal.status)
        raise ProtocolError.new("proposal is #{proposal.status}", outcome: "rejected")
      end
      if proposal.metadata.fetch("extensions", {})["change_record"]
        raise ProtocolError.new("proposal was already applied", outcome: "rejected")
      end

      operation = proposal.metadata["change_class"] == "C4" ? "change_governance" : "update_state"
      delegation = authority.authorize!(
        actor_ref: actor_ref,
        operation: operation,
        change_class: proposal.metadata["change_class"],
        scope: proposal.scope
      )
      approvals = valid_approvals!(proposal)
      timestamp = Clock.now
      writes, target_results = build_target_writes(proposal, actor_ref, timestamp)
      change_id = generated_id("CHANGE")
      change_set_id = generated_id("CHANGESET")

      updated_proposal = proposal.deep_copy
      updated_proposal.metadata["revision"] = proposal.revision + 1
      updated_proposal.metadata["updated_at"] = timestamp
      updated_proposal.metadata["updated_by"] = actor_ref
      updated_proposal.metadata["status"] = "approved"
      updated_proposal.metadata["related"] = updated_proposal.metadata.fetch("related", []) | [change_id]
      updated_proposal.metadata["extensions"] ||= {}
      updated_proposal.metadata["extensions"]["change_record"] = change_id
      if approvals.empty?
        updated_proposal.metadata["extensions"]["delegation_ref"] = delegation["authority_id"]
      end
      Validator.validate_transition!("proposal", proposal.status, updated_proposal.status)

      proposal_result = {
        "id" => proposal.id,
        "action" => "update",
        "before_revision" => proposal.revision,
        "after_revision" => updated_proposal.revision,
        "result" => "applied",
        "error" => nil
      }
      record = build_change_record(
        proposal,
        approvals,
        actor_ref,
        timestamp,
        change_id,
        change_set_id,
        [proposal_result] + target_results,
        delegation
      )

      writes << { document: updated_proposal, expected_revision: proposal.revision }
      writes << { document: record, expected_revision: 0 }
      repository.transaction(writes)

      {
        "outcome" => "applied",
        "operation" => "apply",
        "actor_ref" => actor_ref,
        "proposal_ref" => proposal.id,
        "change_record_ref" => change_id,
        "targets" => target_results,
        "mutation_count" => target_results.length,
        "escalation" => nil
      }
    end

    private

    def valid_approvals!(proposal)
      return [] unless %w[C3 C4].include?(proposal.metadata["change_class"])

      extensions = proposal.metadata.fetch("extensions", {})
      approvals = extensions.fetch("approvals", [])
      subject_revision = extensions["approved_subject_revision"]
      subject_digest = ApprovalSubject.digest(proposal)
      failures = {}
      valid = approvals.select do |approval|
        reasons = invalid_approval_reasons(
          approval,
          proposal,
          subject_revision,
          subject_digest,
          extensions["approved_subject_digest"]
        )
        failures[approval.fetch("approval_id", "unknown")] = reasons unless reasons.empty?
        reasons.empty?
      end
      if valid.empty?
        raise ProtocolError.new(
          "proposal has no valid Human Approval",
          outcome: "escalation_required",
          details: {
            "proposal_ref" => proposal.id,
            "subject_digest" => subject_digest,
            "invalid_approvals" => failures
          }
        )
      end
      valid
    end

    def invalid_approval_reasons(approval, proposal, subject_revision, subject_digest, approved_digest)
      reasons = []
      reasons << "decision_not_approved" unless approval["decision"] == "approved"
      reasons << "subject_ref_mismatch" unless approval["subject_ref"] == proposal.id
      reasons << "subject_revision_mismatch" unless approval["subject_revision"] == subject_revision
      reasons << "subject_digest_mismatch" unless approval["subject_digest"] == subject_digest
      reasons << "approved_digest_mismatch" unless approved_digest == subject_digest
      reasons << "approval_expired" if approval_expired?(approval)
      reasons << "approval_replayed" if approval_replayed?(approval, proposal)
      reasons << "authority_or_identity_invalid" unless authority.approval_valid?(approval, proposal)
      reasons
    end

    def approval_expired?(approval)
      expires_at = approval["expires_at"]
      expires_at && Time.iso8601(expires_at) < Time.now
    rescue ArgumentError
      true
    end

    def approval_replayed?(approval, proposal)
      approval_id = approval["approval_id"]
      repository.documents.any? do |document|
        next false unless document.type == "change_record"
        next false if document.metadata["proposal_ref"] == proposal.id

        document.metadata.fetch("approvals", []).any? do |recorded|
          recorded["approval_id"] == approval_id
        end
      end
    end

    def build_target_writes(proposal, actor_ref, timestamp)
      writes = []
      results = []
      proposal.metadata.fetch("targets").each do |target|
        if target.fetch("action") == "create"
          document = build_created_document(proposal, target, actor_ref, timestamp)
          before_revision = 0
        else
          document = build_updated_document(proposal, target, actor_ref, timestamp)
          before_revision = target.fetch("expected_revision")
        end
        writes << { document: document, expected_revision: before_revision }
        results << {
          "id" => document.id,
          "action" => target.fetch("action"),
          "before_revision" => before_revision,
          "after_revision" => document.revision,
          "result" => "applied",
          "error" => nil
        }
      end
      [writes, results]
    end

    def build_created_document(proposal, target, actor_ref, timestamp)
      unless target.fetch("expected_revision").zero?
        raise ProtocolError, "create requires expected_revision 0"
      end
      change = proposal.metadata.fetch("requested_changes").find do |candidate|
        candidate["field"] == target.fetch("id")
      end
      payload = change && change["after"]
      unless payload.is_a?(Hash) && payload["metadata"].is_a?(Hash)
        raise ProtocolError, "create requires an object at requested_changes.#{target.fetch('id')}"
      end

      metadata = Marshal.load(Marshal.dump(payload.fetch("metadata")))
      metadata["id"] = target.fetch("id")
      metadata["revision"] = 1
      metadata["created_at"] = timestamp
      metadata["updated_at"] = timestamp
      metadata["created_by"] = actor_ref
      metadata["updated_by"] = actor_ref
      metadata["related"] = metadata.fetch("related", []) | [proposal.id]
      metadata["extensions"] ||= {}
      path = repository.path_for(metadata.fetch("type"), metadata.fetch("id"))
      Document.new(path, metadata, payload.fetch("body", ""))
    end

    def build_updated_document(proposal, target, actor_ref, timestamp)
      current = repository.find(target.fetch("id"))
      raise ProtocolError.new("target not found", outcome: "unknown") unless current
      unless current.revision == target.fetch("expected_revision")
        raise ProtocolError.new(
          "revision conflict for #{current.id}",
          outcome: "conflict",
          details: {
            "expected_revision" => target.fetch("expected_revision"),
            "current_revision" => current.revision
          }
        )
      end

      changes = proposal.metadata.fetch("requested_changes").select do |candidate|
        candidate["field"].start_with?("#{current.id}.")
      end
      raise ProtocolError, "no requested changes for #{current.id}" if changes.empty?

      updated = current.deep_copy
      changes.each { |change| apply_metadata_change!(updated, change) }
      expected_status = ACTION_STATUS[target.fetch("action")]
      if expected_status && updated.status != expected_status
        raise ProtocolError, "#{target.fetch('action')} must set status to #{expected_status}"
      end
      Validator.validate_transition!(current.type, current.status, updated.status)
      updated.metadata["revision"] = current.revision + 1
      updated.metadata["updated_at"] = timestamp
      updated.metadata["updated_by"] = actor_ref
      updated.metadata["related"] = updated.metadata.fetch("related", []) | [proposal.id]
      updated
    end

    def apply_metadata_change!(document, change)
      field = change.fetch("field").delete_prefix("#{document.id}.")
      if field.empty? || field.include?(".") || PROTECTED_FIELDS.include?(field)
        raise ProtocolError.new("unsupported metadata field #{field}", outcome: "rejected")
      end
      before = document.metadata[field]
      unless before == change["before"]
        raise ProtocolError.new(
          "before value changed for #{document.id}.#{field}",
          outcome: "conflict",
          details: { "expected" => change["before"], "current" => before }
        )
      end
      document.metadata[field] = change["after"]
    end

    def build_change_record(proposal, approvals, actor_ref, timestamp, change_id, change_set_id, targets, delegation)
      extensions = { "adapter" => "filesystem-reference" }
      extensions["delegation_ref"] = delegation["authority_id"] if approvals.empty?
      metadata = {
        "id" => change_id,
        "type" => "change_record",
        "title" => proposal.metadata["title"],
        "status" => "applied",
        "scope" => proposal.scope,
        "revision" => 1,
        "created_at" => timestamp,
        "updated_at" => timestamp,
        "created_by" => actor_ref,
        "updated_by" => actor_ref,
        "related" => [proposal.id] | targets.map { |target| target["id"] },
        "extensions" => extensions,
        "change_set_id" => change_set_id,
        "proposal_ref" => proposal.id,
        "change_class" => proposal.metadata["change_class"],
        "decision" => "approved",
        "approvals" => approvals,
        "targets" => targets,
        "reason" => proposal.metadata["reason"],
        "applied_at" => timestamp,
        "applied_by" => actor_ref
      }
      body = "# #{proposal.metadata['title']}\n\n#{proposal.metadata['reason']}\n"
      Document.new(repository.path_for("change_record", change_id), metadata, body)
    end

    def generated_id(prefix)
      "#{prefix}-#{Time.now.utc.strftime('%Y%m%d%H%M%S')}-#{SecureRandom.hex(3).upcase}"
    end
  end
end
