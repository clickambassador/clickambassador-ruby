# frozen_string_literal: true

module Clickambassador
  # The HTTP answer behind a result: status, headers (names in lower case) and the parsed body.
  Response = Struct.new(:status, :headers, :body, keyword_init: true) do
    # The request id header when the API sends one; otherwise the edge's ray id.
    def request_id
      headers["x-request-id"] || headers["request-id"] || headers["cf-ray"]
    end

    # True when the call was a dry run: validated and answered, nothing changed.
    def dry_run?
      headers["x-dry-run"] == "true"
    end

    # True when the API replayed the stored result of an earlier call with the same Idempotency-Key.
    def idempotency_replayed?
      headers["idempotency-replayed"] == "true"
    end
  end
end
