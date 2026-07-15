# frozen_string_literal: true

require "base64"
require "fileutils"
require "json"
require "securerandom"
require_relative "document"

module Dialogue
  class Repository
    LOCK_FILE = ".dialogue.lock"
    TRANSACTION_FILE = ".dialogue-transaction.json"

    attr_reader :root

    def initialize(root)
      @root = File.expand_path(root)
      FileUtils.mkdir_p(@root)
    end

    def documents
      index = {}
      paths = Dir[File.join(root, "**", "*.md")].sort
      documents = paths.each_with_object([]) do |path, values|
        document = Document.load(path)
        next unless document

        Validator.validate!(document)
        if index.key?(document.id)
          raise ProtocolError.new(
            "duplicate knowledge item id #{document.id}",
            outcome: "conflict",
            details: { "paths" => [index[document.id].path, document.path] }
          )
        end
        index[document.id] = document
        values << document
      end
      documents
    end

    def find(id)
      documents.find { |document| document.id == id }
    end

    def path_for(type, id)
      Validator.validate_id!(id)
      directory = {
        "state" => "knowledge",
        "proposal" => "proposals",
        "change_record" => "changes",
        "authority_registry" => "governance"
      }.fetch(type) { raise ProtocolError, "unsupported type #{type}" }
      File.join(root, directory, "#{id}.md")
    end

    def validate_invariants!
      items = documents
      active_states = items.select { |item| item.type == "state" && item.status == "active" }
      conflicts = active_states.group_by { |item| item.metadata["canonical_for"] }
                               .select { |_key, values| values.length > 1 }
      unless conflicts.empty?
        details = conflicts.transform_values { |values| values.map(&:id) }
        raise ProtocolError.new(
          "multiple active states for canonical key",
          outcome: "conflict",
          details: details
        )
      end
      true
    end

    def transaction(writes)
      raise ProtocolError, "transaction must include at least one write" if writes.empty?

      with_lock do
        recover_locked!
        verified = verify_preconditions!(writes)
        marker = prepare_marker(verified)
        atomic_write(marker_path, JSON.pretty_generate(marker) + "\n", mode: 0o600)

        begin
          verified.each { |entry| atomic_write(entry[:document].path, entry[:document].render) }
          validate_invariants!
          marker["state"] = "committed"
          atomic_write(marker_path, JSON.pretty_generate(marker) + "\n", mode: 0o600)
          File.delete(marker_path) if File.exist?(marker_path)
        rescue StandardError
          restore_backups!(marker)
          File.delete(marker_path) if File.exist?(marker_path)
          raise
        end
      end
      true
    end

    def recover!
      with_lock { recover_locked! }
    end

    private

    def marker_path
      File.join(root, TRANSACTION_FILE)
    end

    def lock_path
      File.join(root, LOCK_FILE)
    end

    def with_lock
      File.open(lock_path, File::RDWR | File::CREAT, 0o644) do |lock|
        lock.flock(File::LOCK_EX)
        yield
      ensure
        lock.flock(File::LOCK_UN) rescue nil
      end
    end

    def verify_preconditions!(writes)
      writes.map do |write|
        document = write.fetch(:document)
        expected = write.fetch(:expected_revision)
        current = find(document.id)

        if expected.zero?
          if current
            raise ProtocolError.new(
              "create conflict for #{document.id}",
              outcome: "conflict",
              details: { "current_revision" => current.revision }
            )
          end
        elsif current.nil?
          raise ProtocolError.new(
            "knowledge item #{document.id} not found",
            outcome: "unknown"
          )
        elsif current.revision != expected
          raise ProtocolError.new(
            "revision conflict for #{document.id}",
            outcome: "conflict",
            details: {
              "expected_revision" => expected,
              "current_revision" => current.revision
            }
          )
        end

        Validator.validate!(document)
        { document: document, expected_revision: expected }
      end
    end

    def prepare_marker(writes)
      {
        "transaction_id" => "TX-#{SecureRandom.hex(8).upcase}",
        "state" => "prepared",
        "created_at" => Clock.now,
        "backups" => writes.map do |entry|
          path = entry[:document].path
          ensure_inside_root!(path)
          existed = File.file?(path)
          {
            "path" => relative_path(path),
            "existed" => existed,
            "content" => existed ? Base64.strict_encode64(File.binread(path)) : nil
          }
        end
      }
    end

    def recover_locked!
      return false unless File.file?(marker_path)

      marker = JSON.parse(File.read(marker_path))
      restore_backups!(marker) if marker["state"] == "prepared"
      File.delete(marker_path) if File.exist?(marker_path)
      true
    rescue JSON::ParserError => e
      raise ProtocolError, "invalid transaction marker: #{e.message}"
    end

    def restore_backups!(marker)
      marker.fetch("backups", []).each do |backup|
        path = absolute_path(backup.fetch("path"))
        if backup["existed"]
          atomic_write(path, Base64.strict_decode64(backup.fetch("content")))
        elsif File.exist?(path)
          File.delete(path)
        end
      end
    end

    def atomic_write(path, content, mode: nil)
      ensure_inside_root!(path)
      FileUtils.mkdir_p(File.dirname(path))
      temporary = "#{path}.tmp-#{SecureRandom.hex(6)}"
      target_mode = mode || (File.stat(path).mode & 0o777 if File.exist?(path)) || 0o644
      File.open(temporary, File::WRONLY | File::CREAT | File::TRUNC, target_mode) do |file|
        file.write(content)
        file.flush
        file.fsync
      end
      File.rename(temporary, path)
    ensure
      File.delete(temporary) if defined?(temporary) && File.exist?(temporary)
    end

    def relative_path(path)
      ensure_inside_root!(path)
      path.delete_prefix("#{root}/")
    end

    def absolute_path(relative)
      path = File.expand_path(relative, root)
      ensure_inside_root!(path)
      path
    end

    def ensure_inside_root!(path)
      expanded = File.expand_path(path)
      return if expanded == root || expanded.start_with?("#{root}/")

      raise ProtocolError, "path escapes repository root: #{path}"
    end
  end
end
