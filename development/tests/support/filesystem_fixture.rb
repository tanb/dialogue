# frozen_string_literal: true

require "fileutils"
require "tmpdir"

$LOAD_PATH.unshift(File.expand_path("../../experiments/filesystem-adapter/adapters/filesystem/lib", __dir__))
require "dialogue/workflow"

module FilesystemFixture
  def setup
    @root = Dir.mktmpdir("dialogue-adapter-")
    @repository = Dialogue::Repository.new(@root)
    @workflow = Dialogue::Workflow.new(@repository)
    seed_repository
  end

  def teardown
    FileUtils.remove_entry(@root) if @root && File.exist?(@root)
  end

  def scope(subject = "auth-method")
    {
      "project" => "example",
      "domain" => "authentication",
      "subject" => subject
    }
  end

  def seed_repository
    timestamp = Dialogue::Clock.now
    registry = Dialogue::Document.new(
      @repository.path_for("authority_registry", "AUTHORITY-REGISTRY-TEST"),
      {
        "id" => "AUTHORITY-REGISTRY-TEST",
        "type" => "authority_registry",
        "title" => "Test Authority Registry",
        "status" => "active",
        "scope" => { "project" => "example", "domain" => "*", "subject" => "*" },
        "revision" => 1,
        "created_at" => timestamp,
        "updated_at" => timestamp,
        "created_by" => "service:test",
        "updated_by" => "service:test",
        "related" => [],
        "extensions" => {},
        "registry_for" => "example",
        "identity_bindings" => [
          {
            "binding_id" => "IDENTITY-OWNER-TEST",
            "provider" => "filesystem",
            "authenticated_id" => "uid:#{Process.euid}",
            "actor_ref" => "person:owner",
            "assurance_level" => "local_account",
            "valid_from" => "2020-01-01T00:00:00Z",
            "valid_until" => nil,
            "status" => "active"
          }
        ],
        "authorities" => [
          {
            "authority_id" => "AUTH-HUMAN-TEST",
            "actor_ref" => "person:owner",
            "role" => "human_authority",
            "scope" => { "project" => "example", "domain" => "*", "subject" => "*" },
            "operations" => %w[approve approve_semantic_change resolve_conflict update_state],
            "change_classes" => %w[C0 C1 C2 C3 C4],
            "valid_from" => "2020-01-01T00:00:00Z",
            "valid_until" => nil,
            "delegated_by" => nil,
            "status" => "active",
            "conditions" => []
          },
          {
            "authority_id" => "AUTH-AGENT-TEST",
            "actor_ref" => "agent:editor",
            "role" => "agent",
            "scope" => { "project" => "example", "domain" => "*", "subject" => "*" },
            "operations" => %w[read search propose update_state],
            "change_classes" => %w[C0 C1 C2 C3],
            "valid_from" => "2020-01-01T00:00:00Z",
            "valid_until" => nil,
            "delegated_by" => "AUTH-HUMAN-TEST",
            "status" => "active",
            "conditions" => ["C3 requires Human Approval"]
          }
        ]
      },
      "# Test Authority Registry\n"
    )
    state = Dialogue::Document.new(
      @repository.path_for("state", "STATE-AUTH-TEST"),
      state_metadata(timestamp),
      "# Authentication\n\nCurrent authentication state.\n"
    )
    @repository.transaction(
      [
        { document: registry, expected_revision: 0 },
        { document: state, expected_revision: 0 }
      ]
    )
  end

  def state_metadata(timestamp = Dialogue::Clock.now)
    {
      "id" => "STATE-AUTH-TEST",
      "type" => "state",
      "title" => "Authentication",
      "status" => "active",
      "scope" => scope,
      "revision" => 1,
      "created_at" => timestamp,
      "updated_at" => timestamp,
      "created_by" => "service:test",
      "updated_by" => "service:test",
      "related" => [],
      "extensions" => {},
      "canonical_for" => "example/authentication/auth-method",
      "owners" => ["person:owner"]
    }
  end

  def update_proposal(id, expected_revision: 1, field: "title", before: "Authentication", after: "Authentication v2")
    {
      "id" => id,
      "title" => "Update authentication",
      "scope" => scope,
      "change_class" => "C3",
      "actor_ref" => "agent:editor",
      "targets" => [
        {
          "id" => "STATE-AUTH-TEST",
          "action" => "update",
          "expected_revision" => expected_revision
        }
      ],
      "requested_changes" => [
        {
          "field" => "STATE-AUTH-TEST.#{field}",
          "before" => before,
          "after" => after
        }
      ],
      "reason" => "Test semantic change",
      "evidence_refs" => ["EVIDENCE-TEST"],
      "impact" => "Test only"
    }
  end
end
