cask "parallel" do
  version "__VERSION__"
  sha256 "__SHA256__"

  url "https://github.com/alitorbati/parallel/releases/download/v#{version}/Parallel-#{version}.zip"
  name "Parallel"
  desc "Menu bar app showing the local time for the people you care about"
  homepage "https://github.com/alitorbati/parallel"

  depends_on macos: :sonoma

  app "Parallel.app"

  zap trash: "~/Library/Preferences/com.alitorbati.parallel.plist"
end
