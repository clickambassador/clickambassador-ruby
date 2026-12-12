# frozen_string_literal: true

module Clickambassador
  # A JSON object from the API. Generated subclasses in `Clickambassador::Models` declare a snake_case reader per
  # documented field; a field the API added after this gem was generated still answers through `[]` and as a method.
  class Model
    def self.fields
      @fields ||= {}
    end

    def self.field(name, wire, type = nil)
      fields[name] = wire
      define_method(name) do
        @cache.fetch(name) { @cache[name] = Model.cast(type, @raw[wire]) }
      end
    end

    # type: nil (leave as parsed JSON), a model name, or a one-element array of either.
    def self.cast(type, value)
      return value if type.nil? || value.nil?
      return value.is_a?(Array) ? value.map { |v| cast(type.first, v) } : value if type.is_a?(Array)

      value.is_a?(Hash) ? Models.const_get(type).new(value) : value
    end

    def initialize(raw)
      @raw = raw
      @cache = {}
    end

    # The parsed JSON, keys as the API sent them.
    def to_h
      @raw
    end

    # Field by API name ("budgetCents") or Ruby name (:budget_cents), uncast.
    def [](key)
      @raw.fetch(key.to_s) { @raw[Util.camelize(key)] }
    end

    def ==(other)
      other.class == self.class && other.to_h == @raw
    end

    def inspect
      "#<#{self.class.name} #{@raw.inspect}>"
    end

    def respond_to_missing?(name, include_private = false)
      @raw.key?(Util.camelize(name)) || super
    end

    def method_missing(name, *args)
      key = Util.camelize(name)
      return super unless args.empty? && @raw.key?(key)

      @raw[key]
    end
  end

  # Generated models live here.
  module Models; end
end
