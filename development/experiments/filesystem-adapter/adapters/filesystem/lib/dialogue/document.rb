# frozen_string_literal: true

require "date"
require "time"
require "yaml"

module Dialogue
  class ProtocolError < StandardError
    attr_reader :outcome, :details

    def initialize(message, outcome: "failed", details: {})
      super(message)
      @outcome = outcome
      @details = details
    end
  end

  module Clock
    module_function

    def now
      Time.now.iso8601
    end
  end

  class Document
    FRONT_MATTER = /\A---\s*\n(.*?)\n---\s*\n/m.freeze

    attr_accessor :path, :metadata, :body

    def self.load(path)
      text = File.read(path)
      match = text.match(FRONT_MATTER)
      return nil unless match

      metadata = YAML.safe_load(
        match[1],
        permitted_classes: [Date, Time],
        aliases: true
      )
      return nil unless metadata.is_a?(Hash) && metadata["id"]

      new(path, metadata, text[match.end(0)..-1].to_s)
    rescue Psych::Exception => e
      raise ProtocolError, "#{path}: invalid YAML front matter: #{e.message}"
    end

    def initialize(path, metadata, body = "")
      @path = File.expand_path(path)
      @metadata = metadata
      @body = body
    end

    def id
      metadata["id"]
    end

    def type
      metadata["type"]
    end

    def status
      metadata["status"]
    end

    def revision
      metadata["revision"]
    end

    def scope
      metadata["scope"]
    end

    def deep_copy
      self.class.new(path, Marshal.load(Marshal.dump(metadata)), body.dup)
    end

    def render
      yaml = YAML.dump(metadata).sub(/\A---\s*\n/, "").sub(/\.\.\.\s*\n\z/, "")
      rendered_body = body.empty? ? "" : body.sub(/\A\n+/, "")
      "---\n#{yaml}---\n#{rendered_body}"
    end
  end

  module Validator
    module_function

    COMMON = %w[
      id type title status scope revision created_at updated_at created_by updated_by
    ].freeze
    TYPE_REQUIRED = {
      "state" => %w[canonical_for owners],
      "proposal" => %w[
        change_class proposed_by targets requested_changes reason evidence_refs impact
      ],
      "change_record" => %w[
        change_set_id proposal_ref change_class decision approvals targets reason
      ],
      "authority_registry" => %w[registry_for authorities]
    }.freeze
    LIFECYCLE = {
      "state" => {
        "draft" => %w[proposed],
        "proposed" => %w[active],
        "active" => %w[superseded inactive],
        "superseded" => %w[archived],
        "inactive" => %w[archived],
        "archived" => %w[proposed]
      },
      "proposal" => {
        "draft" => %w[proposed],
        "proposed" => %w[approved rejected withdrawn],
        "approved" => %w[archived],
        "rejected" => %w[archived],
        "withdrawn" => %w[archived]
      },
      "change_record" => {
        "draft" => %w[proposed],
        "proposed" => %w[approved rejected failed],
        "approved" => %w[applied failed],
        "applied" => %w[archived],
        "rejected" => %w[archived],
        "failed" => %w[proposed archived]
      },
      "authority_registry" => {
        "draft" => %w[proposed],
        "proposed" => %w[active],
        "active" => %w[superseded],
        "superseded" => %w[archived]
      }
    }.freeze

    def validate!(document)
      metadata = document.metadata
      missing = COMMON.reject { |key| metadata.key?(key) }
      raise ProtocolError, "#{document.path}: missing #{missing.join(', ')}" unless missing.empty?

      required = TYPE_REQUIRED[document.type]
      raise ProtocolError, "#{document.path}: unsupported type #{document.type}" unless required

      missing = required.reject { |key| metadata.key?(key) }
      raise ProtocolError, "#{document.path}: missing #{missing.join(', ')}" unless missing.empty?

      validate_id!(document.id)
      validate_scope!(document.scope)
      validate_actor!(metadata["created_by"])
      validate_actor!(metadata["updated_by"])
      unless document.revision.is_a?(Integer) && document.revision >= 1
        raise ProtocolError, "#{document.path}: revision must be an integer >= 1"
      end

      validate_type_fields!(document)
      true
    end

    def validate_transition!(type, before_status, after_status)
      return true if before_status == after_status

      allowed = LIFECYCLE.fetch(type, {}).fetch(before_status, [])
      return true if allowed.include?(after_status)

      raise ProtocolError.new(
        "invalid #{type} lifecycle transition: #{before_status} -> #{after_status}",
        outcome: "rejected"
      )
    end

    def validate_id!(id)
      return if id.is_a?(String) && id.match?(/\A[A-Z][A-Z0-9_-]{2,127}\z/)

      raise ProtocolError, "invalid knowledge item id: #{id.inspect}"
    end

    def validate_actor!(actor)
      return if actor.is_a?(String) && actor.match?(/\A(person|agent|service):\S+\z/)

      raise ProtocolError, "invalid actor reference: #{actor.inspect}"
    end

    def validate_scope!(scope)
      unless scope.is_a?(Hash) && %w[project domain subject].all? { |key| scope[key].to_s != "" }
        raise ProtocolError, "invalid scope: #{scope.inspect}"
      end
    end

    def validate_type_fields!(document)
      case document.type
      when "state"
        unless document.metadata["owners"].is_a?(Array) && !document.metadata["owners"].empty?
          raise ProtocolError, "#{document.path}: state owners must not be empty"
        end
        document.metadata["owners"].each { |actor| validate_actor!(actor) }
      when "proposal"
        unless %w[C0 C1 C2 C3 C4].include?(document.metadata["change_class"])
          raise ProtocolError, "#{document.path}: invalid change_class"
        end
      when "authority_registry"
        unless document.metadata["authorities"].is_a?(Array) && !document.metadata["authorities"].empty?
          raise ProtocolError, "#{document.path}: authorities must not be empty"
        end
        bindings = document.metadata["identity_bindings"]
        unless bindings.nil? || bindings.is_a?(Array)
          raise ProtocolError, "#{document.path}: identity_bindings must be an array"
        end
        bindings.to_a.each do |binding|
          validate_actor!(binding["actor_ref"])
          if binding["provider"].to_s.empty? || binding["authenticated_id"].to_s.empty?
            raise ProtocolError, "#{document.path}: invalid identity binding"
          end
        end
      end
    end
  end
end
