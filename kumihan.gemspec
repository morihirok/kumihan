# frozen_string_literal: true

require_relative "lib/kumihan/version"

Gem::Specification.new do |spec|
  spec.name = "kumihan"
  spec.version = Kumihan::VERSION
  spec.authors = ["morihirok"]
  spec.email = []

  spec.summary = "Pure Ruby Japanese report PDF engine."
  spec.description = "Kumihan generates Japanese report PDFs from a small HTML/CSS-oriented layout engine."
  spec.homepage = "https://github.com/morihirok/kumihan"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0.0"
  spec.metadata["allowed_push_host"] = "https://rubygems.org"
  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    Dir[
      "CHANGELOG.md",
      "LICENSE.txt",
      "README.md",
      "examples/**/*.rb",
      "exe/*",
      "lib/**/*.rb",
      "sig/**/*.rbs"
    ]
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  # Uncomment to register a new dependency of your gem
  # spec.add_dependency "example-gem", "~> 1.0"

  # For more information and examples about making a new gem, check out our
  # guide at: https://bundler.io/guides/creating_gem.html
end
