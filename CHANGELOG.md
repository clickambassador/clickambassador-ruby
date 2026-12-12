# Changelog

All notable changes to this gem are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and the gem follows [Semantic Versioning](https://semver.org/).

## [0.1.1] - 2026-12-12

### Fixed

- Walking every page of a list whose pagination carries neither a total nor `hasMore` (`disputes.list`) stopped
  after the first page; it now goes on while pages come back full.

## [0.1.0] - 2026-12-12

### Added

- First release, generated from version 1.0.0 of the Click Ambassador API document.
- `Clickambassador::Client` with every operation of the API (206: business, creator and public marketplace reads)
  grouped by resource, plus `client.request(operation_id, params)` for calling any operation by id.
- Models for every response, with RBS signatures for models and resource methods.
- Typed errors by `error.code`, automatic retries with backoff for safe requests, an Idempotency-Key on every
  mutating call, `dry_run: true` where the operation supports it, and pagination helpers for all three list styles.

[0.1.1]: https://github.com/clickambassador/clickambassador-ruby/releases/tag/v0.1.1
[0.1.0]: https://github.com/clickambassador/clickambassador-ruby/releases/tag/v0.1.0
