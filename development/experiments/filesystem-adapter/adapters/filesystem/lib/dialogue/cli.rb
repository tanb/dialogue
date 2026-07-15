# frozen_string_literal: true

require "json"
require "optparse"
require_relative "workflow"

module Dialogue
  module CLI
    module_function

    def run(arguments)
      args = arguments.dup
      root = ENV.fetch("DIALOGUE_ROOT", Dir.pwd)
      global = OptionParser.new do |parser|
        parser.banner = "Usage: dialogue [--root PATH] COMMAND [options]"
        parser.on("--root PATH", "Knowledge repository root") { |value| root = value }
      end
      global.order!(args)
      command = args.shift
      raise ProtocolError.new(global.to_s, outcome: "rejected") unless command

      repository = Repository.new(root)
      repository.recover!
      workflow = Workflow.new(repository)
      result = dispatch(command, args, repository, workflow)
      puts JSON.pretty_generate(result)
      0
    rescue ProtocolError => e
      warn JSON.pretty_generate(
        "outcome" => e.outcome,
        "error" => e.message,
        "details" => e.details
      )
      2
    rescue OptionParser::ParseError, JSON::ParserError, KeyError => e
      warn JSON.pretty_generate("outcome" => "rejected", "error" => e.message)
      2
    end

    def dispatch(command, args, repository, workflow)
      case command
      when "resolve"
        resolve_command(args, workflow)
      when "list"
        list_command(args, workflow)
      when "propose"
        propose_command(args, workflow)
      when "approve"
        approve_command(args, workflow)
      when "apply"
        apply_command(args, workflow)
      when "validate"
        raise OptionParser::InvalidArgument, args.join(" ") unless args.empty?

        repository.validate_invariants!
        {
          "outcome" => "resolved",
          "operation" => "validate",
          "document_count" => repository.documents.length
        }
      else
        raise ProtocolError.new("unknown command #{command}", outcome: "rejected")
      end
    end

    def resolve_command(args, workflow)
      options = { include_archived: false }
      parser = OptionParser.new do |value|
        value.on("--canonical KEY") { |item| options[:canonical] = item }
        value.on("--include-archived") { options[:include_archived] = true }
      end
      parser.parse!(args)
      raise OptionParser::MissingArgument, "--canonical" unless options[:canonical]

      workflow.resolve(options[:canonical], include_archived: options[:include_archived])
    end

    def list_command(args, workflow)
      options = {}
      parser = OptionParser.new do |value|
        value.on("--type TYPE") { |item| options[:type] = item }
        value.on("--status STATUS") { |item| options[:status] = item }
      end
      parser.parse!(args)
      workflow.list(type: options[:type], status: options[:status])
    end

    def propose_command(args, workflow)
      options = {}
      parser = OptionParser.new do |value|
        value.on("--input PATH", "JSON payload or - for stdin") { |item| options[:input] = item }
      end
      parser.parse!(args)
      raise OptionParser::MissingArgument, "--input" unless options[:input]

      source = options[:input] == "-" ? $stdin.read : File.read(options[:input])
      workflow.propose(JSON.parse(source))
    end

    def approve_command(args, workflow)
      options = { decision: "approved" }
      parser = OptionParser.new do |value|
        value.on("--proposal ID") { |item| options[:proposal] = item }
        value.on("--decision DECISION") { |item| options[:decision] = item }
        value.on("--expires-at TIMESTAMP") { |item| options[:expires_at] = item }
      end
      parser.parse!(args)
      require_options!(options, :proposal)
      workflow.approve(
        options[:proposal],
        decision: options[:decision],
        expires_at: options[:expires_at]
      )
    end

    def apply_command(args, workflow)
      options = {}
      parser = OptionParser.new do |value|
        value.on("--proposal ID") { |item| options[:proposal] = item }
        value.on("--actor ACTOR") { |item| options[:actor] = item }
      end
      parser.parse!(args)
      require_options!(options, :proposal, :actor)
      workflow.apply(options[:proposal], actor_ref: options[:actor])
    end

    def require_options!(options, *keys)
      missing = keys.reject { |key| options[key] }
      raise OptionParser::MissingArgument, missing.map { |key| "--#{key}" }.join(", ") unless missing.empty?
    end
  end
end
