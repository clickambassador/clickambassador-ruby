# frozen_string_literal: true

require "json"
require "clickambassador"

SPEC = JSON.parse(File.read(File.expand_path("../openapi/openapi.json", __dir__)))

# Stands in for the network: answers each call from a queue (or a block) and records what was sent.
class FakeTransport
  attr_reader :calls

  def initialize(*answers, &block)
    @answers = answers
    @block = block
    @calls = []
  end

  def call(**request)
    @calls << request
    answer = @block ? @block.call(request) : @answers.shift
    raise answer if answer.is_a?(Exception)

    status, body, headers = answer
    [status, { "Content-Type" => "application/json" }.merge(headers || {}), body.is_a?(String) ? body : JSON.generate(body)]
  end
end

# Builds an example value for a schema of the OpenAPI document: the offline fixture for every operation.
module Sampler
  module_function

  def sample(schema)
    return nil if schema.nil? || schema.empty?
    return sample(SPEC.dig("components", "schemas", schema["$ref"].split("/").last)) if schema["$ref"]

    variants = schema["anyOf"] || schema["oneOf"]
    return sample(variants.find { |v| v["type"] != "null" }) if variants
    return schema["const"] if schema.key?("const")
    return schema["enum"].first if schema["enum"]

    type = Array(schema["type"]).find { |t| t != "null" }
    case type
    when "object" then (schema["properties"] || {}).transform_values { |prop| sample(prop) }
    when "array" then [sample(schema["items"])]
    when "string" then string(schema["format"])
    when "integer" then [schema["minimum"] || 1, 1].max
    when "number" then 1.5
    when "boolean" then true
    end
  end

  def string(format)
    case format
    when "uuid" then "00000000-0000-4000-8000-000000000000"
    when "date-time" then "2026-01-01T00:00:00.000Z"
    when "date" then "2026-01-01"
    when "uri" then "https://example.com/x"
    when "email" then "someone@example.com"
    else "text"
    end
  end
end

def client_with(transport, **options)
  Clickambassador::Client.new(api_key: "ca_org_test", transport: transport, **options).tap do |client|
    allow(client).to receive(:sleep) # retries must not slow the suite down
  end
end

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
end
