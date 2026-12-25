cask "speak2giga" do
  version "2.0.1"
  sha256 "7f08e418e3290017f6abd69f321dca467392e9dd4dd0224be061a8883b79068a"

  url "https://github.com/artemc/speak2giga/releases/download/v#{version}/Speak2Giga-v#{version}.dmg"
  name "Speak2Giga"
  desc "Local dictation with GigaAM, Whisper and Parakeet speech recognition"
  homepage "https://github.com/artemc/speak2giga"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  # The app is signed with the project's own certificate and not notarized by Apple.
  preflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{staged_path}}/Speak2Giga.app"]
  end

  app "Speak2Giga.app"

  uninstall quit: "io.github.artemc.speak2giga"

  zap trash: [
    "~/Library/Application Support/Speak2Giga",
    "~/Library/Preferences/io.github.artemc.speak2giga.plist",
  ]

  caveats <<~EOS
    Speak2Giga is not notarized by Apple. This cask removes the quarantine flag,
    so macOS does not run its Gatekeeper check when you first open the app.
  EOS
end
