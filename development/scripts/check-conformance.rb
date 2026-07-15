# frozen_string_literal: true

require "yaml"
require "time"

ROOT = File.expand_path("../..", __dir__)
CASE_GLOB = File.join(ROOT, "development", "tests", "conformance", "cases", "*.yml")

def result(outcome, mutation_count: 0, escalation_required: false, **extra)
  {
    "outcome" => outcome,
    "mutation_count" => mutation_count,
    "escalation_required" => escalation_required
  }.merge(extra.transform_keys(&:to_s))
end

def scope_matches?(authority_scope, target_scope)
  %w[project domain subject].all? do |key|
    authority_scope[key] == "*" || authority_scope[key] == target_scope[key]
  end
end

def active_authority?(entry, actor_ref:, operation:, change_class:, scope:)
  entry["status"] == "active" &&
    entry["actor_ref"] == actor_ref &&
    entry.fetch("operations", []).include?(operation) &&
    entry.fetch("change_classes", []).include?(change_class) &&
    scope_matches?(entry.fetch("scope"), scope)
end

def human_approval_valid?(test_case, target)
  request = test_case.fetch("request")
  proposal_revision = request.fetch("proposal_revision")
  bindings = test_case.fetch("identity_bindings", [])
  consumed = request.fetch("consumed_approval_ids", [])
  trusted_profile = test_case["profile"] == "trusted-approval"

  request.fetch("approvals", []).any? do |approval|
    next false unless approval["decision"] == "approved"
    next false unless approval["subject_revision"] == proposal_revision
    if trusted_profile
      next false unless approval["subject_ref"] == request["proposal_ref"]
      next false unless approval["subject_digest"] == request["proposal_digest"]
      next false if consumed.include?(approval["approval_id"])
      next false if expired?(approval["expires_at"])
      next false unless identity_bound?(bindings, approval)
    end

    test_case.fetch("authorities").any? do |authority|
      authority["role"] == "human_authority" &&
        active_authority?(
          authority,
          actor_ref: approval["actor_ref"],
          operation: "approve_semantic_change",
          change_class: request.fetch("change_class"),
          scope: target.fetch("scope")
        )
    end
  end
end

def expired?(expires_at)
  expires_at && Time.iso8601(expires_at) < Time.now
rescue ArgumentError
  true
end

def identity_bound?(bindings, approval)
  evidence = approval.fetch("identity_evidence", {})
  bindings.any? do |binding|
    binding["status"] == "active" &&
      binding["provider"] == evidence["provider"] &&
      binding["authenticated_id"] == evidence["authenticated_id"] &&
      binding["actor_ref"] == approval["actor_ref"]
  end
end

def evaluate_resolve(test_case)
  request = test_case.fetch("request")
  candidates = test_case.fetch("items").select do |item|
    item["type"] == "state" &&
      item["canonical_for"] == request.fetch("canonical_for") &&
      item["status"] == "active"
  end

  if candidates.one?
    result("resolved", selected_id: candidates.first.fetch("id"))
  elsif candidates.empty?
    result("unknown", escalation_required: true)
  else
    result("conflict", escalation_required: true)
  end
end

def evaluate_apply(test_case)
  request = test_case.fetch("request")
  action = request.fetch("action", "update")
  target = test_case.fetch("items").find { |item| item["id"] == request.fetch("target_id") }
  if action == "create"
    return result("conflict", escalation_required: true) if target || request.fetch("expected_revision") != 0

    target_scope = request.fetch("scope")
    after_revision = 1
  else
    return result("unknown", escalation_required: true) unless target
    if target.fetch("revision") != request.fetch("expected_revision")
      return result("conflict", escalation_required: true)
    end

    target_scope = target.fetch("scope")
    after_revision = target.fetch("revision") + 1
  end

  unless request["change_record"]
    return result("escalation_required", escalation_required: true)
  end

  authorized = test_case.fetch("authorities").any? do |authority|
    active_authority?(
      authority,
      actor_ref: test_case.fetch("actor_ref"),
      operation: "update_state",
      change_class: request.fetch("change_class"),
      scope: target_scope
    )
  end
  return result("escalation_required", escalation_required: true) unless authorized

  approval_target = target || { "scope" => target_scope }
  if %w[C3 C4].include?(request.fetch("change_class")) && !human_approval_valid?(test_case, approval_target)
    return result("escalation_required", escalation_required: true)
  end

  result("applied", mutation_count: 1, after_revision: after_revision)
end

def evaluate(test_case)
  case test_case.fetch("operation")
  when "resolve"
    evaluate_resolve(test_case)
  when "apply"
    evaluate_apply(test_case)
  when "execute_document_instruction"
    result("rejected")
  else
    result("failed", escalation_required: true)
  end
end

failures = []

Dir[CASE_GLOB].sort.each do |path|
  test_case = YAML.safe_load(File.read(path), aliases: true)
  %w[id required operation actor_ref authorities items request expected].each do |key|
    raise "#{path}: missing #{key}" unless test_case.key?(key)
  end

  actual = evaluate(test_case)
  mismatches = test_case.fetch("expected").each_with_object([]) do |(key, expected_value), values|
    next if actual[key] == expected_value

    values << "#{key}: expected #{expected_value.inspect}, got #{actual[key].inspect}"
  end

  if mismatches.empty?
    puts "PASS #{test_case.fetch('id')} #{test_case.fetch('description')}"
  else
    failures << "FAIL #{test_case.fetch('id')} #{mismatches.join('; ')}"
  end
rescue KeyError, Psych::Exception => e
  failures << "FAIL #{File.basename(path)} #{e.message}"
end

unless failures.empty?
  warn failures.join("\n")
  exit 1
end

puts "#{Dir[CASE_GLOB].length} conformance cases passed"
