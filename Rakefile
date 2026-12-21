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

namespace :compatibility do
  desc "Install isolated comparison tools and build the wkhtmltopdf image"
  task :setup do
    sh ENV.fetch("PYTHON", "python3"), "-m", "venv", "tmp/compat-env"
    sh "tmp/compat-env/bin/pip", "install", "-r", "benchmark/requirements.txt"
    sh "docker", "build", "-t", "kumihan-wkhtml:bookworm", "benchmark/wkhtml"
  end

  %w[reference run status diff report quality].each do |action|
    desc "Compatibility: #{action}"
    task action do
      sh "tmp/compat-env/bin/python", "-B", "benchmark/suite.py", action
    end
  end
end
