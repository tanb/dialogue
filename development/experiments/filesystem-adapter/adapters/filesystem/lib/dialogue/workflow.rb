# frozen_string_literal: true

require "securerandom"
require_relative "authority"
require_relative "approval_subject"
require_relative "identity"

module Dialogue
  class Workflow
    attr_reader :repository, :authority, :identity

    def initialize(repository, identity: nil)
      @repository = repository
      @identity = identity || Identity.new(repository)
      @authority = Authority.new(repository, identity: @identity)
    end

    def resolve(canonical_for, include_archived: false)
      states = repository.documents.select do |document|
        document.type == "state" && document.metadata["canonical_for"] == canonical_for
      end
      active = states.select { |document| document.status == "active" }

      if active.one?
        operation_result(
          "resolved",
          "operation" => "resolve",
          "selected_id" => active.first.id,
          "revision" => active.first.revision,
          "path" => relative_path(active.first.path),
          "historical_candidates" => include_archived ? historical_ids(states) : []
        )
      elsif active.length > 1
        operation_result(
          "conflict",
          "operation" => "resolve",
          "candidates" => active.map(&:id),
          "escalation" => escalation("Multiple active states exist", active.map(&:id))
        )
      else
        operation_result(
          "unknown",
          "operation" => "resolve",
          "historical_candidates" => include_archived ? historical_ids(states) : [],
          "escalation" => escalation("No active state exists", states.map(&:id))
        )
      end
    end

    def list(type: nil, status: nil)
      items = repository.documents
      items = items.select { |document| document.type == type } if type
      items = items.select { |document| document.status == status } if status
      operation_result(
        "resolved",
        "operation" => "list",
        "items" => items.map do |document|
          {
            "id" => document.id,
            "type" => document.type,
            "status" => document.status,
            "revision" => document.revision,
            "path" => relative_path(document.path)
          }
        end
      )
    end

    def propose(payload)
      actor_ref = payload.fetch("actor_ref")
      Validator.validate_actor!(actor_ref)
      id = payload["id"] || generated_id("PROPOSAL")
      validate_proposal_targets!(payload.fetch("targets"))
      timestamp = Clock.now
      related = payload.fetch("related", []) | payload.fetch("targets").map { |target| target["id"] }
      metadata = {
        "id" => id,
        "type" => "proposal",
        "title" => payload.fetch("title"),
        "status" => "proposed",
        "scope" => payload.fetch("scope"),
        "revision" => 1,
        "created_at" => timestamp,
        "updated_at" => timestamp,
        "created_by" => actor_ref,
        "updated_by" => actor_ref,
        "related" => related,
        "extensions" => payload.fetch("extensions", {}),
        "change_class" => payload.fetch("change_class"),
        "proposed_by" => actor_ref,
        "targets" => payload.fetch("targets"),
        "requested_changes" => payload.fetch("requested_changes"),
        "reason" => payload.fetch("reason"),
        "evidence_refs" => payload.fetch("evidence_refs"),
        "impact" => payload.fetch("impact")
      }
      body = payload["body"] || "# #{metadata['title']}\n\n#{metadata['reason']}\n"
      document = Document.new(repository.path_for("proposal", id), metadata, body)
      repository.transaction([{ document: document, expected_revision: 0 }])
      operation_result(
        "applied",
        "operation" => "propose",
        "proposal_ref" => id,
        "after_revision" => 1,
        "mutation_count" => 1
      )
    rescue KeyError => e
      raise ProtocolError, "proposal input missing #{e.key}"
    end

    def approve(proposal_id, decision: "approved", expires_at: nil)
      unless %w[approved rejected].include?(decision)
        raise ProtocolError.new("unsupported approval decision #{decision}", outcome: "rejected")
      end
      validate_expiry!(expires_at)

      current = repository.find(proposal_id)
      raise ProtocolError.new("proposal #{proposal_id} not found", outcome: "unknown") unless current
      raise ProtocolError, "#{proposal_id} is not a proposal" unless current.type == "proposal"
      unless current.status == "proposed"
        raise ProtocolError.new("proposal is #{current.status}", outcome: "rejected")
      end

      actor_ref, identity_evidence = identity.resolve_actor!
      operation = %w[C3 C4].include?(current.metadata["change_class"]) ?
        "approve_semantic_change" : "approve"
      authority.authorize!(
        actor_ref: actor_ref,
        operation: operation,
        change_class: current.metadata["change_class"],
        scope: current.scope,
        role: "human_authority"
      )

      reviewed_revision = current.revision
      subject_digest = ApprovalSubject.digest(current)
      updated = current.deep_copy
      timestamp = Clock.now
      approval = {
        "approval_id" => generated_id("APPROVAL"),
        "actor_ref" => actor_ref,
        "decision" => decision,
        "subject_ref" => current.id,
        "subject_revision" => reviewed_revision,
        "subject_digest" => subject_digest,
        "decided_at" => timestamp,
        "expires_at" => expires_at,
        "identity_evidence" => identity_evidence,
        "conditions" => []
      }
      extensions = updated.metadata["extensions"] ||= {}
      extensions["approvals"] = extensions.fetch("approvals", []) + [approval]
      extensions["approved_subject_revision"] = reviewed_revision if decision == "approved"
      extensions["approved_subject_digest"] = subject_digest if decision == "approved"
      updated.metadata["status"] = decision
      updated.metadata["revision"] = reviewed_revision + 1
      updated.metadata["updated_at"] = timestamp
      updated.metadata["updated_by"] = actor_ref
      Validator.validate_transition!("proposal", current.status, updated.status)
      repository.transaction([{ document: updated, expected_revision: reviewed_revision }])

      operation_result(
        "applied",
        "operation" => "approve",
        "proposal_ref" => proposal_id,
        "decision" => decision,
        "approval_id" => approval["approval_id"],
        "actor_ref" => actor_ref,
        "subject_revision" => reviewed_revision,
        "subject_digest" => subject_digest,
        "identity_evidence" => identity_evidence,
        "after_revision" => updated.revision,
        "mutation_count" => 1
      )
    end

    def apply(proposal_id, actor_ref:)
      require_relative "apply_operation"
      ApplyOperation.new(repository, authority).run(proposal_id, actor_ref: actor_ref)
    end

    private

    def validate_expiry!(expires_at)
      return unless expires_at

      parsed = Time.iso8601(expires_at)
      return if parsed > Time.now

      raise ProtocolError.new("approval expiry must be in the future", outcome: "rejected")
    rescue ArgumentError
      raise ProtocolError.new("invalid approval expiry", outcome: "rejected")
    end

    def validate_proposal_targets!(targets)
      targets.each do |target|
        action = target.fetch("action")
        expected = target.fetch("expected_revision")
        current = repository.find(target.fetch("id"))
        if action == "create"
          raise ProtocolError.new("create target already exists", outcome: "conflict") if current
          raise ProtocolError, "create requires expected_revision 0" unless expected.zero?
        elsif current.nil?
          raise ProtocolError.new("target not found", outcome: "unknown")
        elsif current.revision != expected
          raise ProtocolError.new("target revision changed", outcome: "conflict")
        end
      end
    end

    def historical_ids(states)
      states.reject { |document| document.status == "active" }.map(&:id)
    end

    def escalation(question, candidates)
      { "question" => question, "candidates" => candidates, "decision_required" => true }
    end

    def generated_id(prefix)
      "#{prefix}-#{Time.now.utc.strftime('%Y%m%d%H%M%S')}-#{SecureRandom.hex(2).upcase}"
    end

    def relative_path(path)
      path.delete_prefix("#{repository.root}/")
    end

    def operation_result(outcome, values = {})
      { "outcome" => outcome }.merge(values)
    end
  end
end
