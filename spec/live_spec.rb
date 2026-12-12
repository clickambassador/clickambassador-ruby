# frozen_string_literal: true

require "open3"
require "rbconfig"
require "socket"

# Runs examples/public.rb against the live API: public reads only, no token. Skipped when offline.
RSpec.describe "the live public API" do
  online = begin
    Socket.tcp("clickambassador.com", 443, connect_timeout: 5, &:close)
    true
  rescue StandardError
    false
  end

  it "answers the public example", skip: (online ? false : "offline") do
    root = File.expand_path("..", __dir__)
    env = { "CLICKAMBASSADOR_API_KEY" => nil, "CLICKAMBASSADOR_BASE_URL" => nil }
    output, status = Open3.capture2e(env, RbConfig.ruby, "-I#{root}/lib", "#{root}/examples/public.rb")

    expect(status).to be_success, output
    expect(output).to include("Creator categories:", "Creator levels:")
  end

  it "maps a missing token to UnauthorizedError", skip: (online ? false : "offline") do
    client = Clickambassador::Client.new(api_key: nil, base_url: "https://clickambassador.com")
    expect { client.me.get }.to raise_error(Clickambassador::UnauthorizedError) { |e| expect(e.status).to eq(401) }
  end
end
