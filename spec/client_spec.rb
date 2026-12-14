# frozen_string_literal: true

RSpec.describe Clickambassador::Client do
  let(:campaign) { { "id" => "c1", "name" => "Launch", "budgetCents" => 150_000 } }

  it "reads the token and base URL from the environment, and arguments win" do
    stub_const("ENV", ENV.to_h.merge("CLICKAMBASSADOR_API_KEY" => "ca_cre_env", "CLICKAMBASSADOR_BASE_URL" => "http://localhost:3000/"))
    transport = FakeTransport.new { [200, { "data" => {} }] }
    described_class.new(transport: transport).me.get
    described_class.new(api_key: "ca_org_arg", base_url: "https://staging.example", transport: transport).me.get

    expect(transport.calls.map { |c| c[:url] }).to eq(%w[http://localhost:3000/api/v1/me https://staging.example/api/v1/me])
    expect(transport.calls.map { |c| c[:headers]["Authorization"] }).to eq(["Bearer ca_cre_env", "Bearer ca_org_arg"])
    expect(transport.calls.first[:headers]["User-Agent"]).to eq("clickambassador-ruby/#{Clickambassador::VERSION}")
  end

  it "sorts flat snake_case parameters into path, query and camelCase JSON body" do
    transport = FakeTransport.new([201, { "data" => campaign }], [200, { "data" => [], "pagination" => { "limit" => 5, "offset" => 0, "total" => 0 } }])
    client = client_with(transport)

    created = client.campaigns.create(name: "Launch", type: "clipping", budget_cents: 150_000, config: { cpm_cents: 400, "Free Text" => 1 })
    client.campaigns.list(status: "draft", limit: 5)

    post, get = transport.calls
    expect(post).to include(method: "POST", url: "https://clickambassador.com/api/v1/campaigns")
    expect(JSON.parse(post[:body])).to eq("name" => "Launch", "type" => "clipping", "budgetCents" => 150_000,
                                          "config" => { "cpmCents" => 400, "Free Text" => 1 })
    expect(get).to include(method: "GET", url: "https://clickambassador.com/api/v1/campaigns?limit=5&status=draft", body: nil)
    expect(created).to be_a(Clickambassador::Models::Campaign)
    expect(created.budget_cents).to be(150_000) # integer cents, never a float
  end

  it "refuses a parameter the operation does not take, and a missing path parameter" do
    client = client_with(FakeTransport.new)
    expect { client.campaigns.create(name: "x", type: "clipping", budgte_cents: 1) }.to raise_error(ArgumentError, /budgteCents/)
    expect { client.campaigns.get }.to raise_error(ArgumentError, /needs id/)
    expect { client.request("campaigns.nope") }.to raise_error(ArgumentError, /Unknown operation/)
  end

  it "sends a generated Idempotency-Key on mutating calls only, and the caller's when given" do
    transport = FakeTransport.new { [200, { "data" => campaign }] }
    client = client_with(transport)
    client.campaigns.pause(id: "c1")
    client.campaigns.pause(id: "c1", idempotency_key: "mine")
    client.campaigns.get(id: "c1")

    keys = transport.calls.map { |c| c[:headers]["Idempotency-Key"] }
    expect(keys[0]).to match(/\A[0-9a-f-]{36}\z/)
    expect(keys[1..]).to eq(["mine", nil])
  end

  it "retries 429 and 5xx with the same Idempotency-Key, honouring Retry-After" do
    error = { "error" => { "code" => "rate_limited", "message" => "slow down" } }
    transport = FakeTransport.new([429, error, { "Retry-After" => "7" }], [503, "<html>", { "Content-Type" => "text/html" }],
                                  [200, { "data" => campaign }])
    client = client_with(transport)

    expect(client.campaigns.pause(id: "c1").name).to eq("Launch")
    expect(client).to have_received(:sleep).with(7.0).once
    expect(client).to have_received(:sleep).twice
    expect(transport.calls.map { |c| c[:headers]["Idempotency-Key"] }.uniq.size).to eq(1)
  end

  it "retries network failures, then gives up with the error" do
    transport = FakeTransport.new { raise Clickambassador::TimeoutError, "timed out" }
    client = client_with(transport, max_retries: 1)

    expect { client.campaigns.get(id: "c1") }.to raise_error(Clickambassador::TimeoutError)
    expect(transport.calls.size).to eq(2)
  end

  it "does not retry an answer that will not change" do
    transport = FakeTransport.new { [501, { "error" => { "code" => "unsupported", "message" => "no" } }] }
    expect { client_with(transport).campaigns.get(id: "c1") }.to raise_error(Clickambassador::UnsupportedError)
    expect(transport.calls.size).to eq(1)
  end

  it "maps error.code to a typed error with status, details and request id" do
    body = { "error" => { "code" => "invalid", "message" => "Invalid input", "details" => [{ "path" => "name", "message" => "Required" }] } }
    transport = FakeTransport.new([422, body, { "X-Request-Id" => "req_1" }])

    expect { client_with(transport).campaigns.create(type: "clipping") }.to raise_error(Clickambassador::InvalidError) do |e|
      expect([e.status, e.code, e.message, e.request_id]).to eq([422, "invalid", "Invalid input", "req_1"])
      expect(e.details).to eq([{ "path" => "name", "message" => "Required" }])
    end
  end

  it "has an error class for every code of the API document" do
    codes = SPEC.dig("components", "schemas", "Error", "properties", "error", "properties", "code", "enum")
    expect(Clickambassador::ERROR_CLASSES.keys).to match_array(codes)
  end

  it "sends dry_run only where the operation supports it" do
    transport = FakeTransport.new([200, { "data" => campaign }, { "X-Dry-Run" => "true" }])
    client = client_with(transport)

    expect(client.raw_request("campaigns.publish", id: "c1", dry_run: true).dry_run?).to be(true)
    expect(transport.calls.first[:url]).to end_with("/campaigns/c1/publish?dry_run=true")
    expect { client.campaigns.refund(id: "c1", dry_run: true) }.to raise_error(ArgumentError, /dry_run/)
  end

  it "walks every page of each pagination style" do
    pages = lambda do |request|
      query = URI.decode_www_form(URI(request[:url]).query.to_s).to_h
      case URI(request[:url]).path
      when "/api/v1/campaigns" # limit / offset / total
        offset = query.fetch("offset", 0).to_i
        [200, { "data" => [{ "id" => "c#{offset}" }, { "id" => "c#{offset + 1}" }].first(5 - offset),
                "pagination" => { "limit" => 2, "offset" => offset, "total" => 5 } }]
      when "/api/v1/creator/ledger" # limit / offset / hasMore
        offset = query.fetch("offset", 0).to_i
        [200, { "data" => [{ "id" => "l#{offset}" }], "pagination" => { "limit" => 1, "offset" => offset, "hasMore" => offset < 2 } }]
      when "/api/v1/disputes" # limit / offset and nothing else
        offset = query.fetch("offset", 0).to_i
        [200, { "data" => [{ "id" => "d#{offset}" }, { "id" => "d#{offset + 1}" }].first(3 - offset), "pagination" => { "limit" => 2, "offset" => offset } }]
      else # page / pageSize / hasMore
        page = query.fetch("page", 1).to_i
        [200, { "data" => [{ "id" => "p#{page}" }], "pagination" => { "page" => page, "pageSize" => 1, "hasMore" => page < 3 } }]
      end
    end
    client = client_with(FakeTransport.new(&pages))

    first = client.campaigns.list(limit: 2)
    expect([first.total, first.map(&:id), first.next_page?]).to eq([5, %w[c0 c1], true])
    expect(first.auto_paging_each.map(&:id).to_a).to eq(%w[c0 c1 c2 c3 c4])
    expect(client.creator.ledger.list.auto_paging_each.map(&:id).to_a).to eq(%w[l0 l1 l2])
    expect(client.public.campaigns.list.auto_paging_each.map(&:id).to_a).to eq(%w[p1 p2 p3])
    expect(client.disputes.list(limit: 2).auto_paging_each.map(&:id).to_a).to eq(%w[d0 d1 d2])
  end

  it "returns CSV as a string and other top-level fields through an Envelope" do
    transport = FakeTransport.new([200, "a,b\n1,2\n", { "Content-Type" => "text/csv" }],
                                  [200, { "data" => [{ "id" => "n1" }], "pagination" => { "limit" => 1, "offset" => 0, "total" => 1 }, "unread" => 4 }])
    client = client_with(transport)

    expect(client.analytics.organization.get(request_options: { accept: "text/csv" })).to eq("a,b\n1,2\n")
    expect(transport.calls.first[:headers]["Accept"]).to eq("text/csv")
    expect(client.notifications.list[:unread]).to eq(4)
  end

  it "lets one call use another token" do
    transport = FakeTransport.new([200, { "data" => {} }])
    client_with(transport).me.get(request_options: { api_key: "ca_cre_other" })
    expect(transport.calls.first[:headers]["Authorization"]).to eq("Bearer ca_cre_other")
  end
end
