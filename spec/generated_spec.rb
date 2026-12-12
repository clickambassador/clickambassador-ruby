# frozen_string_literal: true

# Every operation of the vendored OpenAPI document, called through its generated method against an answer built
# from its own response schema.
RSpec.describe "the generated surface" do
  operations = SPEC["paths"].flat_map do |path, item|
    item.filter_map { |verb, op| [verb.upcase, path, op] if op.is_a?(Hash) && op["operationId"] }
  end

  # Reads every declared field so that a model that cannot be built from its own schema fails here.
  def touch(value)
    case value
    when Clickambassador::Model then value.class.fields.each_key { |name| touch(value.public_send(name)) }
    when Clickambassador::Envelope then touch(value.data)
    when Array then value.each { |v| touch(v) }
    end
  end

  def expected_class(returns, data)
    kind, type = returns
    return { page: Clickambassador::Page, envelope: Clickambassador::Envelope }.fetch(kind) unless kind == :data
    return data.class if type.nil? || data.nil?

    type.is_a?(Array) ? Array : Clickambassador::Models.const_get(type)
  end

  it "covers every operation of the document, and nothing else" do
    expect(Clickambassador::OPERATIONS.keys).to match_array(operations.map { |_, _, op| op["operationId"] })
    expect(Clickambassador::API_VERSION).to eq(SPEC.dig("info", "version"))
  end

  operations.each do |verb, path, op|
    id = op["operationId"]

    it "#{id} sends #{verb} #{path} and understands the answer" do
      inputs = path.scan(/\{(\w+)\}/).flatten.to_h { |name| [name, "x-1"] }
      (op["parameters"] || []).each do |param|
        inputs[param["name"]] = Sampler.sample(param["schema"]) if param["in"] == "query" && param["required"]
      end
      body_schema = op.dig("requestBody", "content", "application/json", "schema")
      required_body = body_schema ? Sampler.sample((body_schema["oneOf"] || [body_schema]).first).slice(*(body_schema["oneOf"] || [body_schema]).first.fetch("required", [])) : {}
      inputs.merge!(required_body)

      status, answer = op["responses"].find { |code, _| code.start_with?("2") }
      response_body = Sampler.sample(answer.dig("content", "application/json", "schema"))
      transport = FakeTransport.new([status.to_i, response_body])
      client = client_with(transport)

      *namespaces, method = id.split(".")
      resource = namespaces.reduce(client) { |node, name| node.public_send(name) }
      result = resource.public_send(method, **inputs.transform_keys { |k| Clickambassador::Util.underscore(k).to_sym })

      sent = transport.calls.first
      expect(sent[:method]).to eq(verb)
      expect(URI(sent[:url]).path).to eq(path.gsub(/\{\w+\}/, "x-1"))
      expect(JSON.parse(sent[:body] || "{}")).to eq(required_body)
      expect(sent[:headers].key?("Idempotency-Key")).to eq(op.dig("x-ca-flags", "mutates"))
      expect(result).to be_a(expected_class(Clickambassador::OPERATIONS.fetch(id).returns, response_body["data"]))
      touch(result)
    end
  end
end
