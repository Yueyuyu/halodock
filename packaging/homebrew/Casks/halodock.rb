cask "halodock" do
  version "1.3.1"
  sha256 "a5d42b6ba5db683df69c485721c1b4e8dd33e44e1216923611571d9b650989b6"

  url "https://github.com/Yueyuyu/halodock/releases/download/v#{version}/HaloDock-#{version}-macOS-universal.dmg"
  name "HaloDock"
  desc "Lightweight read-only multi-AI quota, billing, and telemetry floating rail"
  homepage "https://github.com/Yueyuyu/halodock"

  depends_on macos: ">= :ventura"

  app "HaloDock.app"

  zap trash: [
    "~/Library/Application Support/HaloDock",
    "~/Library/Preferences/io.github.yueyuyu.halodock.plist",
  ]

  caveats <<~EOS
    Because indie open-source builds of HaloDock are not yet Apple Developer notarized,
    if macOS Gatekeeper blocks the first launch, run:
      xattr -cr /Applications/HaloDock.app
  EOS
end
