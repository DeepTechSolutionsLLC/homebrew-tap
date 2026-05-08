#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "open3"

PRODUCTION_APPS = {
  "deep-display" => {
    path: "Casks/deep-display.rb",
    token: "deep-display",
    name: "Deep Display",
    desc: "Switch display modes, range, and virtual resolutions on macOS",
    homepage: "https://github.com/DTLLC/deep-display",
    verified: "github.com/DTLLC/deep-display/",
    app_bundle: "Deep Display.app",
    url_prefix: "https://github.com/DTLLC/deep-display/releases/download/"
  }
}.freeze

TEST_APPS = {
  "tap-test-app" => {
    path: "Casks/tap-test-app.rb",
    token: "tap-test-app",
    name: "Tap Test App",
    desc: "Temporary cask used by update_cask.rb tests",
    homepage: "https://github.com/DTLLC/tap-test-app",
    verified: "github.com/DTLLC/tap-test-app/",
    app_bundle: "Tap Test App.app",
    url_prefix: "https://github.com/DTLLC/tap-test-app/releases/download/"
  }
}.freeze

def apps
  return PRODUCTION_APPS.merge(TEST_APPS) if ENV["UPDATE_CASK_TEST_APP"] == "1"

  PRODUCTION_APPS
end

def usage
  "Usage: scripts/update_cask.rb <app> <version> <build> <sha256> <url>"
end

def abort_with(message)
  warn message
  warn usage
  exit 1
end

def validate!(app, version, build, sha256, url)
  config = apps[app]
  abort_with("Unsupported app: #{app}") unless config
  abort_with("Invalid version: #{version}") unless version.match?(/\A\d+\.\d+\.\d+\z/)
  abort_with("Invalid build: #{build}") unless build.match?(/\A\d+\z/)
  abort_with("Invalid sha256: #{sha256}") unless sha256.match?(/\A[0-9a-f]{64}\z/)
  abort_with("Invalid url: #{url}") unless url.start_with?(config.fetch(:url_prefix))

  config
end

def cask_template(config, version, build, sha256, url)
  <<~RUBY
    cask "#{config.fetch(:token)}" do
      version "#{version},#{build}"
      sha256 "#{sha256}"

      url "#{url}",
          verified: "#{config.fetch(:verified)}"
      name "#{config.fetch(:name)}"
      desc "#{config.fetch(:desc)}"
      homepage "#{config.fetch(:homepage)}"

      app "#{config.fetch(:app_bundle)}"
    end
  RUBY
end

def update_existing_cask(path, config, version, build, sha256, url)
  content = File.read(path)
  content = content.sub(/^\s*version ".*"$/, "  version \"#{version},#{build}\"")
  content = content.sub(/^\s*sha256 ".*"$/, "  sha256 \"#{sha256}\"")
  content = content.sub(
    /^\s*url ".*",\n\s*verified: ".*"$/,
    "  url \"#{url}\",\n      verified: \"#{config.fetch(:verified)}\""
  )
  File.write(path, content)
end

def validate_ruby_syntax!(path)
  output, status = Open3.capture2e("ruby", "-c", path)
  return if status.success?

  warn output
  exit 1
end

app, version, build, sha256, url = ARGV
abort_with("Expected 5 arguments, got #{ARGV.length}") unless ARGV.length == 5

config = validate!(app, version, build, sha256, url)
path = config.fetch(:path)

FileUtils.mkdir_p(File.dirname(path))

if File.exist?(path)
  update_existing_cask(path, config, version, build, sha256, url)
else
  File.write(path, cask_template(config, version, build, sha256, url))
end

validate_ruby_syntax!(path)

puts "Updated #{path}"
puts "Version #{version}+#{build}"
