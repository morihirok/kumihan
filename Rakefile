# frozen_string_literal: true

require "bundler/gem_tasks"
require "minitest/test_task"

Minitest::TestTask.create

ENV["XDG_CACHE_HOME"] ||= File.expand_path("tmp/cache", __dir__)

require "rubocop/rake_task"

RuboCop::RakeTask.new

namespace :example do
  desc "Generate the Phase 1 sample PDF"
  task :phase1 do
    ruby "examples/phase1.rb"
  end
end

task default: %i[test rubocop]
