# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"
require "minitest/autorun"

class UpdateCaskTest < Minitest::Test
  TEST_APP = "tap-test-app"
  SAMPLE_SHA = "a" * 64
  UPDATED_SHA = "b" * 64
  SAMPLE_URL = "https://github.com/DeepTechSolutionsLLC/tap-test-app/releases/download/v1.2.3/Tap-Test-App-latest.dmg"
  UPDATED_URL = "https://github.com/DeepTechSolutionsLLC/tap-test-app/releases/download/v1.2.4/Tap-Test-App-latest.dmg"

  def setup
    @repo_root = File.expand_path("..", __dir__)
    @tmpdir = Dir.mktmpdir("homebrew-tap-test")
    FileUtils.mkdir_p(File.join(@tmpdir, "scripts"))
    FileUtils.cp(File.expand_path("../scripts/update_cask.rb", __dir__), File.join(@tmpdir, "scripts/update_cask.rb"))
  end

  def teardown
    FileUtils.remove_entry(@tmpdir)
    refute File.exist?(File.join(@repo_root, "Casks/tap-test-app.rb")), "Test cask leaked into the project Casks directory"
  end

  def test_creates_and_updates_test_cask_in_temp_repo
    run_update(TEST_APP, "1.2.3", "45", SAMPLE_SHA, SAMPLE_URL)

    cask_path = File.join(@tmpdir, "Casks/tap-test-app.rb")
    assert File.exist?(cask_path), "Expected #{cask_path} to exist"

    content = File.read(cask_path)
    assert_includes content, 'version "1.2.3,45"'
    assert_includes content, "sha256 \"#{SAMPLE_SHA}\""
    assert_includes content, SAMPLE_URL
    assert_includes content, 'homepage "https://github.com/DeepTechSolutionsLLC/tap-test-app"'
    assert_includes content, 'app "Tap Test App.app"'

    run_update(TEST_APP, "1.2.4", "46", UPDATED_SHA, UPDATED_URL)

    updated = File.read(cask_path)
    assert_equal 1, updated.scan(/^cask "tap-test-app" do$/).length
    assert_includes updated, 'version "1.2.4,46"'
    assert_includes updated, "sha256 \"#{UPDATED_SHA}\""
    assert_includes updated, UPDATED_URL
    refute_includes updated, 'version "1.2.3,45"'
    refute_includes updated, SAMPLE_URL
  end

  def test_rejects_invalid_app
    assert_update_fails("other-app", "1.2.3", "45", SAMPLE_SHA, SAMPLE_URL, "Unsupported app")
  end

  def test_drv_release_and_replays
    app = "deep-remote-viewer"
    url = "https://github.com/DeepTechSolutionsLLC/deep-remote-viewer/releases/download/v2.2.0-build.9/DeepRemoteViewer-2.2.0-arm64.dmg"
    path = File.join(@tmpdir, "Casks/deep-remote-viewer.rb")
    assert_update_fails(app, "2.2.0", "0", SAMPLE_SHA, url.sub("build.9", "build.0"), "Invalid build")
    assert_update_fails(app, "2.2.0", "9", SAMPLE_SHA, url.sub("DeepRemoteViewer-", "OtherApp-"), "Release URL does not match")
    assert_update_fails(app, "2.2.0", "10", SAMPLE_SHA, url, "Release URL does not match")
    assert_update_fails(app, "2.2.0", "9", SAMPLE_SHA, url.sub("arm64", "intel"), "Release URL does not match")
    run_update(app, "2.2.0", "9", SAMPLE_SHA, url)
    content = File.read(path)
    assert_includes content, 'cask "deep-remote-viewer"'
    assert_includes content, 'name "Deep Remote Viewer"'
    assert_includes content, 'app "Deep Remote Viewer.app"'
    assert_includes content, 'depends_on arch: :arm64'
    assert_includes content, 'binary "#{appdir}/Deep Remote Viewer.app/Contents/MacOS/DeepRemoteViewer", target: "drv"'
    assert_includes content, 'launchctl: "solutions.deeptech.remoteviewer.daemon"'
    assert_includes content, '"solutions.deeptech.remoteviewer"'

    next_url = url.sub("build.9", "build.10")
    run_update(app, "2.2.0", "10", UPDATED_SHA, next_url)
    updated = File.read(path)
    assert_includes updated, 'version "2.2.0,10"'
    assert_includes updated, next_url
    assert_includes updated, UPDATED_SHA
    run_update(app, "2.2.0", "10", UPDATED_SHA, next_url)
    assert_update_fails(app, "2.2.0", "9", SAMPLE_SHA, url, "Refusing to downgrade")
    assert_update_fails(app, "2.2.0", "0", SAMPLE_SHA, url.sub("build.9", "build.0"), "Invalid build")
    assert_update_fails(app, "2.2.0", "9", SAMPLE_SHA, url.sub("DeepRemoteViewer-", "OtherApp-"), "Release URL does not match")
    assert_update_fails(app, "2.2.0", "10", SAMPLE_SHA, next_url, "different checksum")
    assert_equal updated, File.read(path)
  end

  def test_rejects_test_app_without_test_environment
    output, status = Open3.capture2e("ruby", "scripts/update_cask.rb", TEST_APP, "1.2.3", "45", SAMPLE_SHA, SAMPLE_URL, chdir: @tmpdir)
    refute status.success?, output
    assert_includes output, "Unsupported app"
  end

  def test_rejects_invalid_version
    assert_update_fails(TEST_APP, "1.2", "45", SAMPLE_SHA, SAMPLE_URL, "Invalid version")
  end

  def test_rejects_invalid_build
    assert_update_fails(TEST_APP, "1.2.3", "abc", SAMPLE_SHA, SAMPLE_URL, "Invalid build")
  end

  def test_rejects_invalid_sha256
    assert_update_fails(TEST_APP, "1.2.3", "45", "A" * 64, SAMPLE_URL, "Invalid sha256")
  end

  def test_rejects_invalid_url
    url = "https://github.com/DeepTechSolutionsLLC/other/releases/download/v1.2.3/Tap-Test-App-latest.dmg"
    assert_update_fails(TEST_APP, "1.2.3", "45", SAMPLE_SHA, url, "Invalid url")
  end

  def test_generated_cask_passes_ruby_syntax_check
    run_update(TEST_APP, "1.2.3", "45", SAMPLE_SHA, SAMPLE_URL)

    output, status = Open3.capture2e("ruby", "-c", File.join(@tmpdir, "Casks/tap-test-app.rb"))
    assert status.success?, output
    assert_includes output, "Syntax OK"
  end

  private

  def run_update(*args)
    output, status = Open3.capture2e(test_env, "ruby", "scripts/update_cask.rb", *args, chdir: @tmpdir)
    assert status.success?, output
    output
  end

  def assert_update_fails(*args, expected_error)
    output, status = Open3.capture2e(test_env, "ruby", "scripts/update_cask.rb", *args, chdir: @tmpdir)
    refute status.success?, output
    assert_includes output, expected_error
  end

  def test_env
    { "UPDATE_CASK_TEST_APP" => "1" }
  end
end
