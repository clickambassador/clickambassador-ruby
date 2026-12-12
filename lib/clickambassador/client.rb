# frozen_string_literal: true

require "erb"
require "json"
require "securerandom"

module Clickambassador
  # The API client. One instance acts as whoever its token is: an organization token (`ca_org_...`) for the
  # business operations, a personal creator token (`ca_cre_...`) for the creator operations, or no token at all
  # for the public marketplace reads under `client.public`.
  #
  #   client = Clickambassador::Client.new                    # token from CLICKAMBASSADOR_API_KEY
  #   client.campaigns.list(status: "active").auto_paging_each { |c| puts c.name }
  class Client
    include Resources::Root

    DEFAULT_BASE_URL = "https://clickambassador.com"
    DEFAULT_TIMEOUT = 30
    DEFAULT_MAX_RETRIES = 2
    RETRY_STATUSES = [429, 500, 502, 503, 504].freeze
    MAX_RETRY_DELAY = 8.0
    MAX_RETRY_AFTER = 60.0
    # Keys of `params` that steer the call and are never sent as API parameters.
    CONTROL_KEYS = %i[idempotency_key dry_run request_options].freeze

    attr_reader :base_url, :timeout, :max_retries

    # api_key:     the token; defaults to ENV["CLICKAMBASSADOR_API_KEY"]. May be nil for public operations.
    # base_url:    defaults to ENV["CLICKAMBASSADOR_BASE_URL"], then https://clickambassador.com.
    # timeout:     seconds, for connecting and for each read.
    # max_retries: how many times a safe request is sent again after a 429, a 5xx or a network failure.
    def initialize(api_key: nil, base_url: nil, timeout: DEFAULT_TIMEOUT, max_retries: DEFAULT_MAX_RETRIES,
                   transport: Transport.new)
      @api_key = api_key || ENV.fetch("CLICKAMBASSADOR_API_KEY", nil)
      @base_url = (base_url || ENV["CLICKAMBASSADOR_BASE_URL"] || DEFAULT_BASE_URL).chomp("/")
      @timeout = timeout
      @max_retries = max_retries
      @transport = transport
    end

    # Runs any operation by its id ("campaigns.create") and returns what the resource method would: the `data`
    # as a model (or an array of them), a Page for paginated lists, an Envelope when the body has more fields.
    #
    # `params` is one flat hash of path, query and body parameters, with Symbol keys in snake_case, plus:
    #   idempotency_key: String   sent as Idempotency-Key (generated for every mutating call when absent)
    #   dry_run: true             only where the operation supports it
    #   request_options: { api_key:, timeout:, max_retries:, headers:, accept: }
    def request(operation_id, params = {})
      op = operation(operation_id)
      response = raw_request(operation_id, params)
      body = response.body
      return body unless body.is_a?(Hash) && body.key?("data")

      kind, type = op.returns
      data = Model.cast(type, body["data"])
      case kind
      when :page
        Page.new(data: data, response: response, client: self, operation_id: op.id, params: params)
      when :envelope then Envelope.new(data: data, response: response)
      else data
      end
    end

    # Like `request`, but returns the Response (status, headers, parsed body) without building models.
    def raw_request(operation_id, params = {})
      op = operation(operation_id)
      params = params.transform_keys { |k| k.is_a?(String) ? k.to_sym : k }
      options = params[:request_options] || {}
      raise ArgumentError, "#{op.id} does not support dry_run" if params[:dry_run] && !op.dry_run

      path, query, body = split(op, params.except(*CONTROL_KEYS))
      query["dry_run"] = true if params[:dry_run]
      url = "#{@base_url}#{path}"
      url += "?#{URI.encode_www_form(query)}" unless query.empty?

      headers = headers_for(op, options, params[:idempotency_key], !body.nil?)
      # Sending again is safe only when the operation is idempotent or the API can recognise the repeat by its key.
      retryable = op.idempotent || headers.key?("Idempotency-Key")
      send_with_retries(op, url, headers, body && JSON.generate(body), options, retryable)
    end

    def inspect
      "#<#{self.class.name} base_url=#{@base_url.inspect} api_key=#{@api_key ? '[set]' : 'nil'}>"
    end

    private

    def operation(id)
      OPERATIONS.fetch(id.to_s) { raise ArgumentError, "Unknown operation #{id.inspect}; see Clickambassador::OPERATIONS" }
    end

    # Sorts the flat parameters into the path, the query string and the JSON body, by their API names.
    def split(op, params)
      rest = Util.wire(params)
      path = op.path.gsub(/\{(\w+)\}/) do
        name = Regexp.last_match(1)
        value = rest.delete(name)
        if value.nil? || value.to_s.empty?
          raise ArgumentError, "#{op.id} needs #{Util.underscore(name)}: (the {#{name}} in #{op.path})"
        end

        ERB::Util.url_encode(value.to_s)
      end
      query = op.query.filter_map { |name| [name, rest.delete(name)] if rest.key?(name) && !rest[name].nil? }.to_h
      unknown = op.body ? rest.keys - op.body : rest.keys
      unless unknown.empty?
        allowed = (op.path_params + op.query + op.body.to_a).map { |n| Util.underscore(n) }
        raise ArgumentError, "#{op.id} does not take #{unknown.join(', ')}; it takes: #{allowed.join(', ')}"
      end
      [path, query, op.body ? rest : nil]
    end

    def headers_for(op, options, idempotency_key, has_body)
      headers = {
        "Accept" => options[:accept] || "application/json",
        "User-Agent" => "clickambassador-ruby/#{VERSION}"
      }
      api_key = options.fetch(:api_key, @api_key)
      headers["Authorization"] = "Bearer #{api_key}" if api_key
      headers["Content-Type"] = "application/json" if has_body
      headers["Idempotency-Key"] = idempotency_key || SecureRandom.uuid if op.mutates
      headers.merge((options[:headers] || {}).transform_keys(&:to_s))
    end

    def send_with_retries(op, url, headers, body, options, retryable)
      retries = retryable ? options.fetch(:max_retries, @max_retries) : 0
      timeout = options.fetch(:timeout, @timeout)
      attempt = 0
      loop do
        delay = begin
          response = send_once(op, url, headers, body, timeout)
          return response if response.status < 400
          raise error_for(response) unless RETRY_STATUSES.include?(response.status) && attempt < retries

          [Util.retry_after(response.headers) || backoff(attempt), MAX_RETRY_AFTER].min
        rescue ConnectionError
          raise unless attempt < retries

          backoff(attempt)
        end
        attempt += 1
        sleep(delay)
      end
    end

    def send_once(op, url, headers, body, timeout)
      status, response_headers, raw = @transport.call(
        method: op.http_method, url: url, headers: headers, body: body, timeout: timeout
      )
      response_headers = response_headers.transform_keys(&:downcase)
      Response.new(status: status, headers: response_headers, body: parse(raw, response_headers))
    end

    # Exponential backoff with jitter: 0.25-0.5s, 0.5-1s, 1-2s ... capped.
    def backoff(attempt)
      [0.5 * (2**attempt), MAX_RETRY_DELAY].min * (0.5 + (rand * 0.5))
    end

    def parse(raw, headers)
      return raw unless headers["content-type"].to_s.include?("json")

      JSON.parse(raw)
    rescue JSON::ParserError
      raw
    end

    def error_for(response)
      error = response.body.is_a?(Hash) && response.body["error"].is_a?(Hash) ? response.body["error"] : {}
      code = error["code"] || STATUS_CODES.fetch(response.status, "internal")
      message = error["message"] || "HTTP #{response.status}"
      ERROR_CLASSES.fetch(code, APIError).new(
        message, status: response.status, code: code, details: error["details"],
                 request_id: response.request_id, headers: response.headers, body: response.body
      )
    end
  end
end
