# frozen_string_literal: true

require "time"

module Clickambassador
  # Small helpers shared by the client and the models.
  module Util
    module_function

    # budget_cents -> budgetCents. Names that are already camelCase pass through.
    def camelize(name)
      name.to_s.gsub(/_([a-z0-9])/) { Regexp.last_match(1).upcase }
    end

    # budgetCents -> budget_cents
    def underscore(name)
      name.to_s.gsub(/([A-Z])/) { "_#{Regexp.last_match(1).downcase}" }
    end

    # Symbol keys are Ruby names and become the API's camelCase; String keys are data and are sent as they are.
    def wire(value)
      case value
      when Hash then value.to_h { |k, v| [k.is_a?(Symbol) ? camelize(k) : k.to_s, wire(v)] }
      when Array then value.map { |v| wire(v) }
      when Model, Envelope then value.to_h
      else value
      end
    end

    # Seconds from a Retry-After header (a number or an HTTP date), or nil.
    def retry_after(headers)
      raw = headers["retry-after"]
      return nil if raw.nil? || raw.empty?
      return raw.to_f if raw.match?(/\A\d+(\.\d+)?\z/)

      [Time.httpdate(raw) - Time.now, 0].max
    rescue ArgumentError
      nil
    end
  end
end
