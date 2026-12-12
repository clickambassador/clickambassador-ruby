# frozen_string_literal: true

module Clickambassador
  # Base of the generated resource namespaces (`client.campaigns`, `client.creator.publications`, ...).
  class Resource
    def initialize(client)
      @client = client
    end
  end

  # Generated resources live here.
  module Resources; end
end
