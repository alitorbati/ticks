// Renders product screenshots of the real Parallel views, in light and dark mode,
// into website/images. Run tools/make-screenshots.sh (it compiles this with Parallel.swift).
import SwiftUI

@main
struct Screenshots {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        // Fixed time and zone so screenshots are the same on any machine:
        // Wednesday 16 Dec 2026, 10:30 AM in Los Angeles.
        let la = TimeZone(identifier: "America/Los_Angeles")!
        NSTimeZone.default = la
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = la
        let fixed = cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 10, minute: 30))!

        let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
        let store = Store()
        let ui = UIState()
        store.askOpenAtLogin = false   // the one-time login question isn't part of the product shots
        store.people = [
            Person(name: "Maya", timeZoneID: "America/New_York", place: "New York, NY, United States"),
            Person(name: "Tom", timeZoneID: "Europe/London", place: "London, England"),
            Person(name: "Priya", timeZoneID: "Asia/Kolkata", place: "Bengaluru, India"),
            Person(name: "Kenji", timeZoneID: "Asia/Tokyo", place: "Tokyo, Japan"),
        ]

        func shot(_ name: String) {
            for dark in [false, true] {
                store.now = fixed
                let view = ContentView()
                    .environmentObject(store)
                    .environmentObject(ui)
                    .background(dark ? Color(white: 0.17) : Color(white: 0.94))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                let host = NSHostingView(rootView: view)
                let size = host.fittingSize
                let win = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                   styleMask: .borderless, backing: .buffered, defer: false)
                win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                win.isOpaque = false
                win.backgroundColor = .clear
                win.contentView = host
                host.frame = NSRect(origin: .zero, size: size)
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.4))
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                let file = "\(out)/\(name)-\(dark ? "dark" : "light").png"
                try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
                print("wrote", file, "\(rep.pixelsWide)x\(rep.pixelsHigh)")
            }
        }

        store.mode = .centered
        shot("panel")

        // Fewer rows here so the add screenshot isn't too tall.
        store.people.removeAll { ["Tom", "Priya"].contains($0.name) }
        ui.adding = true
        ui.newName = "Sam"
        ui.search.onPick?(PickedPlace(label: "Lisbon, Portugal", timeZoneID: "Europe/Lisbon"))
        shot("add")

        // This tool's own settings domain; never the app's.
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName)
    }
}
