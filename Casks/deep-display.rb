cask "deep-display" do
  version "0.2.12,11"
  sha256 "812e256a23de9fe958155ad2d07dbbbe89f8d05c30b243d143ba62a79f964a2e"

  url "https://github.com/DTLLC/deep-display/releases/download/v0.2.12-build.11/Deep-Display-latest.dmg",
      verified: "github.com/DTLLC/deep-display/"
  name "Deep Display"
  desc "Switch display modes, range, and virtual resolutions on macOS"
  homepage "https://github.com/DTLLC/deep-display"

  app "Deep Display.app"
end
