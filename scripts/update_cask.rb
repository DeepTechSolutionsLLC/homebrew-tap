#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "open3"

PRODUCTION_APPS = {
  "deep-remote-viewer" => {
    path: "Casks/deep-remote-viewer.rb",
    token: "deep-remote-viewer",
    name: "Deep Remote Viewer",
    desc: "Peer-to-peer remote desktop host for Tailscale and local networks",
    homepage: "https://github.com/DeepTechSolutionsLLC/deep-remote-viewer",
    app_bundle: "Deep Remote Viewer.app",
    url_prefix: "https://github.com/DeepTechSolutionsLLC/deep-remote-viewer/releases/download/"
  },
  "deep-display" => {
    path: "Casks/deep-display.rb",
    token: "deep-display",
    name: "Deep Display",
    desc: "Switch display modes, range, and virtual resolutions on macOS",
    homepage: "https://github.com/DeepTechSolutionsLLC/deep-display",
    app_bundle: "Deep Display.app",
    url_prefix: "https://github.com/DeepTechSolutionsLLC/deep-display/releases/download/"
  }
}.freeze

TEST_APPS = {
  "tap-test-app" => {
    path: "Casks/tap-test-app.rb",
    token: "tap-test-app",
    name: "Tap Test App",
    desc: "Temporary cask used by update_cask.rb tests",
    homepage: "https://github.com/DeepTechSolutionsLLC/tap-test-app",
    app_bundle: "Tap Test App.app",
    url_prefix: "https://github.com/DeepTechSolutionsLLC/tap-test-app/releases/download/"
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
  abort_with("Invalid url: #{url}") unless url.start_with?(config.fetch(:url_prefix)) &&
    url.delete_prefix(config.fetch(:url_prefix)).match?(%r{\Av[0-9.]+(?:-build\.\d+)?/[A-Za-z0-9._-]+\.dmg\z})

  validate_drv!(config, version, build, sha256, url) if app == "deep-remote-viewer"
  config
end

def validate_drv!(config, version, build, sha256, url)
  abort_with("Invalid build: #{build}") unless build.match?(/\A[1-9]\d*\z/)
  expected = "#{config.fetch(:url_prefix)}v#{version}-build.#{build}/DeepRemoteViewer-#{version}-arm64.dmg"
  abort_with("Release URL does not match version and build") unless url == expected
  path = config.fetch(:path)
  return unless File.exist?(path)

  current = File.read(path)
  previous = current[/^  version "(\d+\.\d+\.\d+,\d+)"$/, 1]
  abort_with("Missing current cask version") unless previous
  order = "#{version},#{build}".split(/[.,]/).map(&:to_i) <=> previous.split(/[.,]/).map(&:to_i)
  abort_with("Refusing to downgrade Deep Remote Viewer") if order.negative?
  if order.zero? && current[/^  sha256 "(\h+)"$/, 1] != sha256
    abort_with("Refusing a different checksum for the same build")
  end
end

def cask_template(config, version, build, sha256, url)
  if config.fetch(:token) == "deep-remote-viewer"
    return <<~RUBY
      cask "deep-remote-viewer" do
        version "#{version},#{build}"
        sha256 "#{sha256}"

        url "#{url}"
        name "#{config.fetch(:name)}"
        desc "#{config.fetch(:desc)}"
        homepage "#{config.fetch(:homepage)}"

        depends_on arch: :arm64
        depends_on macos: :ventura

        app "#{config.fetch(:app_bundle)}"
        binary "\#{appdir}/Deep Remote Viewer.app/Contents/MacOS/DeepRemoteViewer", target: "drv"

        uninstall launchctl: "solutions.deeptech.remoteviewer.daemon",
                  quit:      "solutions.deeptech.remoteviewer"
      end
    RUBY
  end

  <<~RUBY
    cask "#{config.fetch(:token)}" do
      version "#{version},#{build}"
      sha256 "#{sha256}"

      url "#{url}"
      name "#{config.fetch(:name)}"
      desc "#{config.fetch(:desc)}"
      homepage "#{config.fetch(:homepage)}"

      app "#{config.fetch(:app_bundle)}"
    end
  RUBY
end

def update_existing_cask(path, version, build, sha256, url)
  content = File.read(path)
  content = content.sub(/^\s*version ".*"$/, "  version \"#{version},#{build}\"")
  content = content.sub(/^\s*sha256 ".*"$/, "  sha256 \"#{sha256}\"")
  content = content.sub(/^  url ".*"$/) { %(  url "#{url}") }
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

if File.exist?(path) && app != "deep-remote-viewer"
  update_existing_cask(path, version, build, sha256, url)
else
  File.write(path, cask_template(config, version, build, sha256, url))
end

validate_ruby_syntax!(path)

puts "Updated #{path}"
puts "Version #{version}+#{build}"
