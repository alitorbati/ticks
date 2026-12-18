cask "ticks" do
  version "__VERSION__"
  sha256 "__SHA256__"

  url "https://github.com/alitorbati/ticks/releases/download/v#{version}/Ticks-#{version}.zip"
  name "Ticks"
  desc "Menu bar app showing your coworkers' local times"
  homepage "https://github.com/alitorbati/ticks"

  depends_on macos: :sonoma

  app "Ticks.app"

  zap trash: "~/Library/Preferences/com.alitorbati.ticks.plist"
end
