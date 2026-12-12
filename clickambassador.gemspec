# frozen_string_literal: true

require_relative "lib/clickambassador/version"

Gem::Specification.new do |spec|
  spec.name = "clickambassador"
  spec.version = Clickambassador::VERSION
  spec.authors = ["Click Ambassador"]
  spec.email = ["support@clickambassador.com"]
  spec.summary = "Official Ruby client for the Click Ambassador API"
  spec.description = "Run clipping and ambassador campaigns as a business, or join, publish, earn and get paid " \
                     "as a creator: every operation of the Click Ambassador dashboard, typed and generated from " \
                     "the API's OpenAPI document."
  spec.homepage = "https://clickambassador.com/developers"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"
  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "https://github.com/clickambassador/clickambassador-ruby",
    "changelog_uri" => "https://github.com/clickambassador/clickambassador-ruby/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "https://github.com/clickambassador/clickambassador-ruby/issues",
    "documentation_uri" => "https://clickambassador.com/developers/api",
    "rubygems_mfa_required" => "true"
  }
  spec.files = Dir["lib/**/*.rb", "sig/**/*.rbs", "README.md", "LICENSE", "CHANGELOG.md"]
  spec.require_paths = ["lib"]
end
