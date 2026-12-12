# frozen_string_literal: true

module Clickambassador
  # One API operation, as the OpenAPI document describes it. `Clickambassador::OPERATIONS` holds them by id.
  #
  # `query` and `body` are the wire names of the parameters each part takes (`body` is nil when the operation
  # has no request body). `returns` is `[kind, type]`: kind is :data, :envelope or :page; type names a model.
  Operation = Struct.new(
    :id, :http_method, :path, :path_params, :query, :body, :audience, :scopes, :mutates, :idempotent,
    :destructive, :money_movement, :dry_run, :public, :csv, :returns, :summary,
    keyword_init: true
  )
end
