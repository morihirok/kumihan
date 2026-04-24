# frozen_string_literal: true

require "bundler/gem_tasks"
require "minitest/test_task"

Minitest::TestTask.create

ENV["XDG_CACHE_HOME"] ||= File.expand_path("tmp/cache", __dir__)

require "rubocop/rake_task"

RuboCop::RakeTask.new

task default: %i[test rubocop]
