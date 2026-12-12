# frozen_string_literal: true

module Clickambassador
  # Base class of everything this gem raises.
  class Error < StandardError; end

  # The request never got an HTTP answer (DNS, refused connection, TLS, reset).
  class ConnectionError < Error; end

  # The request ran out of time.
  class TimeoutError < ConnectionError; end

  # The API answered with an error. `code` is the API's `error.code`.
  class APIError < Error
    attr_reader :status, :code, :details, :request_id, :headers, :body

    def initialize(message, status:, code:, details: nil, request_id: nil, headers: {}, body: nil)
      super(message)
      @status = status
      @code = code
      @details = details
      @request_id = request_id
      @headers = headers
      @body = body
    end
  end

  # 401: no token, or one that is unknown, revoked or expired.
  class UnauthorizedError < APIError; end

  # 403: missing scope, wrong audience, role too low, or the daily spending cap is reached.
  class ForbiddenError < APIError; end

  # 404: no such thing, or it belongs to another organization or creator.
  class NotFoundError < APIError; end

  # 422: the input fails its schema or the domain rejects it. `details` is `[{ "path" =>, "message" => }]`.
  class InvalidError < APIError; end

  # 409: the state machine refuses, or an Idempotency-Key was reused for another request.
  class ConflictError < APIError; end

  # 429: too many requests this minute.
  class RateLimitedError < APIError
    # Seconds the API asked to wait, when it said.
    def retry_after
      Util.retry_after(headers)
    end
  end

  # 501: the platform cannot do it.
  class UnsupportedError < APIError; end

  # 500 and other server failures.
  class InternalError < APIError; end

  ERROR_CLASSES = {
    "unauthorized" => UnauthorizedError, "forbidden" => ForbiddenError, "not_found" => NotFoundError,
    "invalid" => InvalidError, "conflict" => ConflictError, "rate_limited" => RateLimitedError,
    "unsupported" => UnsupportedError, "internal" => InternalError
  }.freeze

  # For answers that are not the API's error envelope (a proxy's HTML page, for example).
  STATUS_CODES = {
    401 => "unauthorized", 403 => "forbidden", 404 => "not_found", 409 => "conflict", 422 => "invalid",
    429 => "rate_limited", 501 => "unsupported"
  }.freeze
end
