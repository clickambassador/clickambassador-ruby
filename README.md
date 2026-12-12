# Click Ambassador for Ruby

The official Ruby client for the [Click Ambassador](https://clickambassador.com) API. Click Ambassador is a
creator-distribution marketplace: businesses run clipping campaigns (paid per verified view) and ambassador
campaigns (paid per referral outcome); creators join, publish, earn and get paid. Everything a business or a
creator can do in the dashboard is an API operation, and this gem has a method for each one.

- Every operation (206), grouped by resource, generated from the API's OpenAPI document
- Models for every response, with RBS signatures
- Typed errors, automatic retries, idempotency keys, dry runs, pagination helpers
- No runtime dependencies (Net::HTTP); Ruby 3.1 or later

Generated from version **1.0.0** of the API document (`Clickambassador::API_VERSION`; a snapshot is in
[`openapi/openapi.json`](openapi/openapi.json)).

## Install

From GitHub, today:

```ruby
# Gemfile
gem "clickambassador", git: "https://github.com/clickambassador/clickambassador-ruby", tag: "v0.1.0"
```

From RubyGems, once published:

```ruby
gem "clickambassador", "~> 0.1"
```

## Quickstart

Create a token on the Developers page of your dashboard ([businesses](https://clickambassador.com/business/developers),
[creators](https://clickambassador.com/creator/developers)) and export it:

```sh
export CLICKAMBASSADOR_API_KEY=ca_org_...   # or ca_cre_... for a creator
```

### As a business (organization token, `ca_org_...`)

```ruby
require "clickambassador"

client = Clickambassador::Client.new   # reads CLICKAMBASSADOR_API_KEY

campaign = client.campaigns.create(name: "Spring launch", type: "clipping", budget_cents: 500_000, currency: "USD")
client.campaigns.publish(id: campaign.id, dry_run: true)   # would it publish? changes nothing

client.campaigns.list(status: "active").auto_paging_each do |c|
  puts "#{c.name}: #{c.views} views, #{c.spend_cents} of #{c.budget_cents} cents spent"
end

client.publications.list(campaign_id: campaign.id, status: "submitted").each do |publication|
  client.publications.review(id: publication.id, decision: "approve")
end
```

### As a creator (personal token, `ca_cre_...`)

```ruby
client = Clickambassador::Client.new(api_key: ENV.fetch("CREATOR_TOKEN"))

offer = client.marketplace.campaigns.search(type: "clipping", sort: "highest_cpm", limit: 5).first
client.creator.campaigns.join(id: offer.id, dry_run: true)   # check eligibility first
client.creator.campaigns.join(id: offer.id)

balance = client.creator.balance.get
client.creator.payouts.request(dry_run: true) if balance.available_cents >= balance.min_payout_cents
```

### The public marketplace (no token)

```ruby
client = Clickambassador::Client.new   # a token is not needed, and not required to be absent
client.public.campaigns.list.auto_paging_each { |c| puts "#{c.name} by #{c.org_name}" }
client.public.categories.list.each { |category| puts category.label }
```

Runnable versions are in [`examples/`](examples): `ruby -Ilib examples/public.rb` needs no token.

## How the surface is shaped

An operation id maps to a method one to one: `campaigns.program.connect` is `client.campaigns.program.connect`,
`creator.publications.submit` is `client.creator.publications.submit`. Business operations sit at the top level
(`client.campaigns`, `client.participations`, `client.orders`), creator operations under `client.creator` or under
their own creator-only resource (`client.marketplace`, `client.profile`, `client.payout_profile`), and the public
reads under `client.public`. The [API reference](https://clickambassador.com/developers/api) lists them all, and so
does `Clickambassador::OPERATIONS` (id, method, path, audience, scopes, flags).

Every method takes one flat set of keyword arguments, whatever part of the request they travel in (path, query
or JSON body), in snake_case:

```ruby
client.creator_lists.members.add(id: list_id, creator_id: creator_id)
client.campaigns.update(id: campaign_id, budget_cents: 750_000, ends_at: nil)   # nil is sent as null
```

Symbol keys are converted to the API's camelCase at any depth; String keys are data and are sent exactly as
written (`config: { cpm_cents: 400 }` becomes `{"cpmCents": 400}`). A keyword the operation does not take raises
`ArgumentError` before anything is sent.

Results are models with snake_case readers (`campaign.budget_cents`); `model["budgetCents"]` and `model.to_h`
give the parsed JSON. A field the API adds later is readable at once the same ways. Timestamps are ISO 8601
strings. **Money is always integer cents** next to a currency; the gem never turns it into a Float.

Any operation can also be called by id, which is useful for tooling and for operations newer than your gem:

```ruby
client.request("campaigns.pause", id: campaign_id)
client.raw_request("me.get")   # => Clickambassador::Response (status, headers, body)
```

Method signatures and models are described in RBS under [`sig/`](sig) for Steep and editors.

## Authentication

| Token | Acts as | Operations |
| --- | --- | --- |
| `ca_org_...` organization token | one member inside one organization | business |
| `ca_cre_...` personal creator token | one creator | creator |
| none | nobody | `client.public.*` |

The token comes from `api_key:` or, when that is absent, from `CLICKAMBASSADOR_API_KEY`. The base URL comes from
`base_url:`, then `CLICKAMBASSADOR_BASE_URL`, then `https://clickambassador.com`. Each operation needs a scope
(`campaigns:read`, `campaigns:write`, ...; write includes read); `client.me.get` shows who the token is and what
it may do. One call can use another credential, which is how a server reports conversions with a campaign's
conversion secret:

```ruby
client.conversions.report(**event, request_options: { api_key: "cas_..." })
```

## Errors

Failures raise a subclass of `Clickambassador::APIError`, chosen by the API's `error.code`:

| Class | Code | Status |
| --- | --- | --- |
| `UnauthorizedError` | `unauthorized` | 401 |
| `ForbiddenError` | `forbidden` | 403 (missing scope, wrong audience, daily cap reached) |
| `NotFoundError` | `not_found` | 404 |
| `InvalidError` | `invalid` | 422, with `details` per field |
| `ConflictError` | `conflict` | 409 |
| `RateLimitedError` | `rate_limited` | 429, with `retry_after` |
| `UnsupportedError` | `unsupported` | 501 |
| `InternalError` | `internal` | 500 |

```ruby
begin
  client.campaigns.create(name: "", type: "clipping")
rescue Clickambassador::InvalidError => e
  e.status      # 422
  e.code        # "invalid"
  e.details     # [{ "path" => "name", "message" => "..." }]
  e.request_id  # the request id header when the API sends one, else the edge's ray id
rescue Clickambassador::APIError => e
  warn "#{e.code}: #{e.message}"
end
```

`Clickambassador::ConnectionError` and its subclass `TimeoutError` mean no HTTP answer arrived. All of them inherit
from `Clickambassador::Error`.

## Retries, timeouts and rate limits

A request is sent again, up to `max_retries` times (default 2), after a 429, a 500, 502, 503 or 504, or a network
failure, with exponential backoff and jitter, waiting as long as `Retry-After` says when the API sends it. Only
requests that are safe to repeat are retried: idempotent operations and requests that carry an Idempotency-Key,
which the gem adds to every mutating call. The limit is 600 requests a minute per token.

```ruby
client = Clickambassador::Client.new(timeout: 10, max_retries: 4)
client.campaigns.list(request_options: { timeout: 60, max_retries: 0 })
```

## Idempotency

Every mutating call carries an `Idempotency-Key` header. The gem generates one per call and reuses it for that
call's retries; pass your own to make a whole job safe to run again:

```ruby
client.campaigns.fund(id: campaign_id, amount_cents: 250_000, idempotency_key: "fund-#{invoice_id}")
```

The API replays the first result for 24 hours (`client.raw_request(...).idempotency_replayed?`) and answers
`ConflictError` when the same key arrives with a different request. Operations whose answer holds a secret
(`tokens.create`, `campaigns.conversion_secret.rotate`) are never replayed: a repeat raises `ConflictError`.

## Dry run

Operations that support it take `dry_run: true`: the API validates and answers as the real call would, and
changes nothing. `Clickambassador::OPERATIONS["campaigns.fund"].dry_run` tells whether an operation does; asking
for a dry run of one that does not raises `ArgumentError` locally.

```ruby
client.orders.place(package_id: package_id, tier_name: "Standard", brief: "Two clips for the launch",
                    order_key: "order-42", dry_run: true)
```

## Money safety

Operations that move money (`campaigns.fund`, `campaigns.refund`, `orders.place`, `orders.pay`, `orders.approve`,
`participations.activity_bonus.pay`, `creator.payouts.request`) need the `money:write` scope on top of their own and
count against the token's optional daily spending cap; past the cap the API answers `ForbiddenError`. Give
automation a token with a cap, try the call with `dry_run: true` where it is supported, and pass an
`idempotency_key` derived from your own record so that a crashed job cannot pay twice.
`Clickambassador::OPERATIONS[id].money_movement` marks these operations.

## Pagination

List methods that page return a `Clickambassador::Page`: it is Enumerable over its own items, and
`auto_paging_each` walks every following page (lazily without a block). The API's three page styles
(`limit`/`offset` with a `total`, `limit`/`offset` with `hasMore`, and `page`/`pageSize` for the public lists) all
work the same way.

```ruby
page = client.participations.list(campaign_id: campaign_id, limit: 50)
page.data            # this page's items
page.total           # when the API counts them
page.next_page       # the following Page, or nil
page.auto_paging_each.first(120)
```

A few results carry more than `data` (totals, unread counters); read those with `result[:unread]` or `result.to_h`.

## CSV reports

`analytics.campaign.get` and `analytics.organization.get` answer CSV when asked:

```ruby
csv = client.analytics.organization.get(report: "financial", request_options: { accept: "text/csv" })
```

## Versioning

The gem follows semantic versioning; [CHANGELOG.md](CHANGELOG.md) lists every release. Operation ids, paths and
field names of the API are permanent once shipped, so a newer API only adds methods and fields. A workflow fetches
the live API document every day and opens a pull request when it changed.

## Development

```sh
bundle install
bundle exec rspec             # offline against answers built from the OpenAPI document; the public example runs live
bundle exec rubocop
bundle exec rbs -I sig validate
ruby script/generate.rb       # regenerate lib/clickambassador/generated and sig/generated from openapi/openapi.json
ruby script/generate.rb --fetch   # ... after downloading the live document
```

Hand-written code (client, transport, errors, pagination) lives outside `generated/` and is never overwritten.

### Releasing

Bump `lib/clickambassador/version.rb`, add the section to `CHANGELOG.md`, tag `vX.Y.Z` and push the tag. The release
workflow tests, builds the gem, attests its build provenance and attaches it to a GitHub release. Verify a download:

```sh
gh attestation verify clickambassador-0.1.0.gem --repo clickambassador/clickambassador-ruby
```

Publishing to RubyGems is off until the owner sets it up, once:

1. On rubygems.org, sign in as the account that will own the gem and add a (pending) trusted publisher for the gem
   `clickambassador`: repository owner `clickambassador`, repository `clickambassador-ruby`, workflow `release.yml`.
2. In this repository's settings, add the Actions variable `RUBYGEMS_TRUSTED_PUBLISHING` with the value `true`. For
   the very first push through a pending publisher, also add `RUBYGEMS_OWNER_ID` with the numeric id of that
   rubygems.org account.

No secret is stored: the workflow proves its identity to RubyGems with a short-lived token.

## Links

- [Developer documentation](https://clickambassador.com/developers) and [API reference](https://clickambassador.com/developers/api)
- [OpenAPI document](https://clickambassador.com/api/v1/openapi.json) and [operations index](https://clickambassador.com/api/v1/operations)
- [Security policy](SECURITY.md) · [License](LICENSE) (MIT)
