# frozen_string_literal: true

require "date"
require "json"
require "rbconfig"
require "yaml"

ROOT = File.expand_path("../..", __dir__)
SCHEMA_DIALECT = "https://json-schema.org/draft/2020-12/schema"

def walk_refs(value, &block)
  case value
  when Hash
    value.each do |key, child|
      block.call(child) if key == "$ref"
      walk_refs(child, &block)
    end
  when Array
    value.each { |child| walk_refs(child, &block) }
  end
end

def validate_schemas
  paths = Dir[File.join(ROOT, "product", "{config,protocol/schemas}", "*.json")].sort
  raise "no schemas found" if paths.empty?

  paths.each do |path|
    schema = JSON.parse(File.read(path))
    raise "#{path}: unexpected schema dialect" unless schema["$schema"] == SCHEMA_DIALECT

    walk_refs(schema) do |ref|
      next if ref.start_with?("#", "https://")

      relative_path = ref.split("#", 2).first
      target = File.expand_path(relative_path, File.dirname(path))
      raise "#{path}: broken schema ref #{ref}" unless File.file?(target)
    end
  rescue JSON::ParserError => e
    raise "#{path}: invalid JSON: #{e.message}"
  end

  puts "#{paths.length} JSON schemas parsed; local refs resolved"
end

def front_matter(path)
  text = File.read(path)
  match = text.match(/\A---\s*\n(.*?)\n---\s*\n/m)
  return nil unless match

  YAML.safe_load(match[1], permitted_classes: [Date, Time], aliases: true)
rescue Psych::Exception => e
  raise "#{path}: invalid front matter: #{e.message}"
end

def validate_documents
  ids = {}
  paths = (
    Dir[File.join(ROOT, "product", "protocol", "*.md")] +
    Dir[File.join(ROOT, "development", "knowledge", "{docs,proposals,changes,governance}", "*.md")]
  ).sort

  paths.each do |path|
    metadata = front_matter(path)
    raise "#{path}: missing front matter" unless metadata

    %w[id type title status created_at updated_at].each do |key|
      raise "#{path}: missing #{key}" unless metadata.key?(key)
    end

    id = metadata.fetch("id")
    raise "duplicate document id #{id}" if ids.key?(id)

    ids[id] = path
  end

  paths.each do |path|
    metadata = front_matter(path)
    metadata.fetch("related", []).each do |related_id|
      raise "#{path}: unresolved related id #{related_id}" unless ids.key?(related_id)
    end
  end

  puts "#{paths.length} documents validated; ids and related refs resolved"
end

def validate_markdown_links
  paths = Dir[File.join(ROOT, "**", "*.md")].sort

  paths.each do |path|
    File.read(path).scan(/\[[^\]]+\]\(([^)]+)\)/).flatten.each do |link|
      next if link.match?(%r{\A(?:https?://|#)})

      target_path = link.split("#", 2).first
      target = File.expand_path(target_path, File.dirname(path))
      raise "#{path}: broken markdown link #{link}" unless File.exist?(target)
    end
  end

  puts "#{paths.length} Markdown files checked; local links resolved"
end

def validate_cases
  paths = Dir[File.join(ROOT, "development", "tests", "conformance", "cases", "*.yml")].sort
  raise "no conformance cases found" if paths.empty?

  ids = {}
  paths.each do |path|
    test_case = YAML.safe_load(File.read(path), aliases: true)
    %w[id required operation actor_ref authorities items request expected].each do |key|
      raise "#{path}: missing #{key}" unless test_case.key?(key)
    end
    %w[outcome mutation_count escalation_required].each do |key|
      raise "#{path}: missing expected.#{key}" unless test_case.fetch("expected").key?(key)
    end
    id = test_case.fetch("id")
    raise "duplicate conformance case id #{id}" if ids.key?(id)

    ids[id] = path
  rescue Psych::Exception => e
    raise "#{path}: invalid YAML: #{e.message}"
  end

  puts "#{paths.length} conformance case files validated"
end

def validate_skills
  paths = Dir[File.join(ROOT, "product", "skills", "*", "SKILL.md")].sort
  allowed = %w[name description license allowed-tools metadata]

  paths.each do |path|
    metadata = front_matter(path)
    raise "#{path}: missing skill front matter" unless metadata

    unexpected = metadata.keys - allowed
    raise "#{path}: unexpected keys #{unexpected.join(', ')}" unless unexpected.empty?
    name = metadata["name"]
    description = metadata["description"]
    unless name.is_a?(String) && name.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/) && name.length <= 64
      raise "#{path}: invalid skill name"
    end
    unless description.is_a?(String) && description.length <= 1024 && !description.match?(/[<>]/)
      raise "#{path}: invalid skill description"
    end

    openai_path = File.join(File.dirname(path), "agents", "openai.yaml")
    raise "#{path}: missing agents/openai.yaml" unless File.file?(openai_path)
    openai = YAML.safe_load(File.read(openai_path), aliases: false)
    interface = openai.fetch("interface")
    short_description = interface.fetch("short_description")
    unless short_description.is_a?(String) && (25..64).cover?(short_description.length)
      raise "#{openai_path}: short_description must be 25-64 characters"
    end
    unless interface.fetch("default_prompt").include?("$#{name}")
      raise "#{openai_path}: default_prompt must mention $#{name}"
    end
  rescue Psych::Exception => e
    raise "#{path}: invalid skill YAML: #{e.message}"
  end

  puts "#{paths.length} skills validated"
end

validate_schemas
validate_documents
validate_markdown_links
validate_cases
validate_skills

runner = File.join(ROOT, "development", "scripts", "check-conformance.rb")
exit 1 unless system(RbConfig.ruby, runner)

puts "repository validation passed"
