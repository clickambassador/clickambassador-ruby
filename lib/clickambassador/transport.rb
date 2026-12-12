# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"

module Clickambassador
  # Sends one HTTP request with Net::HTTP. Anything that answers `call` the same way can replace it
  # (`Client.new(transport: ...)`), which is how the tests run offline.
  class Transport
    NETWORK_ERRORS = [
      SocketError, IOError, SystemCallError, OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse
    ].freeze

    # Returns [status, headers (names in lower case), body string].
    # shortcut: one connection per request, no keep-alive pool; add one if latency under load matters.
    def call(method:, url:, headers:, body:, timeout:)
      uri = URI(url)
      request = Net::HTTP.const_get(method.capitalize).new(uri, headers)
      request.body = body if body
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                                     open_timeout: timeout, read_timeout: timeout,
                                                     write_timeout: timeout) { |http| http.request(request) }
      [response.code.to_i, response.each_header.to_h, response.body.to_s]
    rescue Timeout::Error => e
      raise TimeoutError, "#{method} #{uri.path} timed out after #{timeout}s (#{e.class})"
    rescue *NETWORK_ERRORS => e
      raise ConnectionError, "#{method} #{uri.path} failed: #{e.class}: #{e.message}"
    end
  end
end
