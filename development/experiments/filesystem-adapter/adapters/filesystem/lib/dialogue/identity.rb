# frozen_string_literal: true

require "time"
require_relative "repository"

module Dialogue
  class Identity
    PROVIDER = "filesystem"
    ASSURANCE_LEVEL = "local_account"

    attr_reader :repository

    def initialize(repository, evidence_provider: nil)
      @repository = repository
      @evidence_provider = evidence_provider || method(:system_evidence)
    end

    def current_evidence
      normalize_evidence(@evidence_provider.call)
    end

    def resolve_actor!(evidence = current_evidence)
      normalized = normalize_evidence(evidence)
      matches = matching_bindings(normalized)
      if matches.one?
        return [matches.first.fetch("actor_ref"), normalized]
      end

      reason = matches.empty? ? "identity is not bound to an Actor" : "identity has ambiguous Actor bindings"
      raise ProtocolError.new(
        reason,
        outcome: "escalation_required",
        details: {
          "identity_evidence" => normalized,
          "candidate_actors" => matches.map { |binding| binding["actor_ref"] }.uniq
        }
      )
    end

    def binding_valid?(evidence, actor_ref)
      matching_bindings(normalize_evidence(evidence)).any? do |binding|
        binding["actor_ref"] == actor_ref
      end
    rescue ProtocolError
      false
    end

    private

    def system_evidence
      {
        "provider" => PROVIDER,
        "authenticated_id" => "uid:#{Process.euid}",
        "assurance_level" => ASSURANCE_LEVEL
      }
    end

    def normalize_evidence(evidence)
      unless evidence.is_a?(Hash)
        raise ProtocolError.new("invalid identity evidence", outcome: "escalation_required")
      end

      provider = evidence["provider"]
      authenticated_id = evidence["authenticated_id"]
      if provider.to_s.empty? || authenticated_id.to_s.empty?
        raise ProtocolError.new("identity evidence is incomplete", outcome: "escalation_required")
      end

      {
        "provider" => provider,
        "authenticated_id" => authenticated_id,
        "assurance_level" => evidence.fetch("assurance_level", "unspecified")
      }
    end

    def matching_bindings(evidence)
      active_registries.flat_map do |registry|
        registry.metadata.fetch("identity_bindings", [])
      end.select do |binding|
        binding["provider"] == evidence["provider"] &&
          binding["authenticated_id"] == evidence["authenticated_id"] &&
          binding["status"] == "active" &&
          valid_now?(binding)
      end
    end

    def active_registries
      repository.documents.select do |document|
        document.type == "authority_registry" && document.status == "active"
      end
    end

    def valid_now?(entry)
      now = Time.now
      from = Time.iso8601(entry.fetch("valid_from"))
      until_time = entry["valid_until"] && Time.iso8601(entry["valid_until"])
      from <= now && (until_time.nil? || now <= until_time)
    rescue ArgumentError, KeyError
      false
    end
  end
end
