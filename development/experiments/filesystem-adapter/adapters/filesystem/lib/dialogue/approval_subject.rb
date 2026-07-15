# frozen_string_literal: true

require "digest"
require "json"

module Dialogue
  module ApprovalSubject
    module_function

    METADATA_FIELDS = %w[
      id type title scope change_class proposed_by targets requested_changes
      reason evidence_refs impact
    ].freeze

    def digest(document)
      "sha256:#{Digest::SHA256.hexdigest(canonical_json(document))}"
    end

    def canonical_json(document)
      subject = METADATA_FIELDS.each_with_object({}) do |field, values|
        values[field] = document.metadata[field]
      end
      subject["body"] = document.body
      JSON.generate(canonicalize(subject))
    end

    def canonicalize(value)
      case value
      when Hash
        value.keys.sort.each_with_object({}) do |key, result|
          result[key] = canonicalize(value[key])
        end
      when Array
        value.map { |item| canonicalize(item) }
      else
        value
      end
    end
  end
end
