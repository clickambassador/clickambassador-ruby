# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"

RSpec::Core::RakeTask.new(:spec)

desc "Regenerate the typed surface from openapi/openapi.json"
task(:generate) { ruby "script/generate.rb" }

task default: :spec
