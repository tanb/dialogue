# frozen_string_literal: true

require "time"
require_relative "repository"
require_relative "identity"

module Dialogue
  class Authority
    attr_reader :repository, :identity

    def initialize(repository, identity: nil)
      @repository = repository
      @identity = identity || Identity.new(repository)
    end

    def authorize!(actor_ref:, operation:, change_class:, scope:, role: nil)
      entry = matching_entries(
        actor_ref: actor_ref,
        operation: operation,
        change_class: change_class,
        scope: scope,
        role: role
      ).first
      return entry if entry

      raise ProtocolError.new(
        "#{actor_ref} is not authorized for #{operation} #{change_class}",
        outcome: "escalation_required",
        details: {
          "actor_ref" => actor_ref,
          "operation" => operation,
          "change_class" => change_class,
          "scope" => scope
        }
      )
    end

    def approval_valid?(approval, proposal)
      return false unless approval["decision"] == "approved"
      return false unless identity.binding_valid?(approval["identity_evidence"], approval["actor_ref"])

      operation = %w[C3 C4].include?(proposal.metadata["change_class"]) ?
        "approve_semantic_change" : "approve"
      !matching_entries(
        actor_ref: approval["actor_ref"],
        operation: operation,
        change_class: proposal.metadata["change_class"],
        scope: proposal.scope,
        role: "human_authority"
      ).empty?
    end

    def matching_entries(actor_ref:, operation:, change_class:, scope:, role: nil)
      active_registries.flat_map { |registry| registry.metadata.fetch("authorities") }
                       .select do |entry|
        entry["actor_ref"] == actor_ref &&
          entry["status"] == "active" &&
          (role.nil? || entry["role"] == role) &&
          entry.fetch("operations", []).include?(operation) &&
          entry.fetch("change_classes", []).include?(change_class) &&
          scope_matches?(entry.fetch("scope"), scope) &&
          valid_now?(entry)
      end
    end

    private

    def active_registries
      repository.documents.select do |document|
        document.type == "authority_registry" && document.status == "active"
      end
    end

    def scope_matches?(authority_scope, target_scope)
      %w[project domain subject].all? do |key|
        authority_scope[key] == "*" || authority_scope[key] == target_scope[key]
      end
    end

    def valid_now?(entry)
      now = Time.now
      from = Time.iso8601(entry.fetch("valid_from"))
      until_time = entry["valid_until"] && Time.iso8601(entry["valid_until"])
      from <= now && (until_time.nil? || now <= until_time)
    rescue ArgumentError
      false
    end
  end
end
