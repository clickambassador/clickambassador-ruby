# frozen_string_literal: true

module Clickambassador
  # A result whose body has more than `data` (totals, counters). Read the other fields with `[]`.
  class Envelope
    attr_reader :data, :response

    def initialize(data:, response:)
      @data = data
      @response = response
    end

    # A top-level field of the body by API name ("unreadCount") or Ruby name (:unread_count), as parsed JSON.
    def [](key)
      body.fetch(key.to_s) { body[Util.camelize(key)] }
    end

    # The whole parsed body.
    def body
      @response.body
    end

    def to_h
      body
    end
  end

  # One page of a list. Enumerates its own items; `auto_paging_each` walks every following page too.
  class Page < Envelope
    include Enumerable

    def initialize(data:, response:, client:, operation_id:, params:)
      super(data: data, response: response)
      @client = client
      @operation_id = operation_id
      @params = params
    end

    # `{ "limit", "offset", "total" }`, `{ "limit", "offset", "hasMore" }`, `{ "page", "pageSize", "hasMore" }`
    # or, for disputes.list, only `{ "limit", "offset" }`.
    def pagination
      body["pagination"] || {}
    end

    # Total number of items when the API counts them, else nil.
    def total
      pagination["total"]
    end

    def each(&block)
      data.each(&block)
    end

    # Enumerable#to_h would shadow Envelope#to_h.
    def to_h
      body
    end

    def next_page?
      !next_page_params.nil?
    end

    # The following page, or nil after the last one.
    def next_page
      step = next_page_params
      step && @client.request(@operation_id, @params.merge(step))
    end

    # Every item from this page to the last, fetching pages as needed. Without a block, a lazy Enumerator.
    def auto_paging_each(&block)
      return enum_for(:auto_paging_each).lazy unless block

      page = self
      while page
        page.each(&block)
        page = page.next_page
      end
    end

    private

    def next_page_params
      p = pagination
      return nil if data.empty?
      return (p["hasMore"] ? { page: p["page"] + 1 } : nil) if p.key?("page")
      return nil unless p.key?("offset")

      following = p["offset"] + data.size
      more = if p.key?("hasMore") then p["hasMore"]
             elsif p.key?("total") then following < p["total"]
             else data.size >= p["limit"].to_i # no count at all (disputes.list): a full page may have a successor
             end
      more ? { offset: following } : nil
    end
  end
end
