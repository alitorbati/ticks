import SwiftUI
import MapKit
import Combine
import Sparkle
import ServiceManagement

struct Person: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var timeZoneID: String
    var place: String? = nil
    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

/// View state kept outside the view (the CLT toolchain lacks the @State macro plugin).
@MainActor
final class UIState: ObservableObject {
    @Published var adding = false
    @Published var newName = ""
    @Published var editing = false
    @Published var confirmingQuit = false
    @Published var previewOffset: TimeInterval = 0
    @Published var dragging = false
    @Published var picked: PickedPlace? = nil
    let search = CitySearch()

    private var forward: AnyCancellable?

    init() {
        search.onUserEdit = { [weak self] in self?.picked = nil }
        search.onPick = { [weak self] p in
            self?.picked = p
            self?.search.show(p.label)
        }
        // Views watching UIState also redraw when the search text or suggestions change.
        forward = search.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    func reset() { adding = false; newName = ""; picked = nil; search.query = "" }
}

struct PickedPlace: Equatable {
    var label: String
    var timeZoneID: String
}

/// City autocomplete via MapKit, plus offline matching on time zone identifiers.
final class CitySearch: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    struct Suggestion: Identifiable, Hashable {
        let id = UUID()
        let title: String
        let subtitle: String
        let completion: MKLocalSearchCompletion?
        let timeZoneID: String?
    }

    @Published var query = "" {
        didSet {
            // Text fields write their value back when they lose focus; that isn't an edit.
            guard query != oldValue else { return }
            if showingPick {
                error = nil
                dismiss()
            } else {
                active = true
                onUserEdit?()
                update()
            }
        }
    }
    /// Called when the user types in the field (not when a pick fills it in).
    var onUserEdit: (() -> Void)?
    /// Called with the place the user picked, by click or Return.
    var onPick: ((PickedPlace) -> Void)?
    /// The suggestion highlighted with the arrow keys.
    @Published var selected: Int? = nil
    /// Whether the city field has keyboard focus.
    var editing = false
    private var showingPick = false
    /// False after a pick or dismissal, so late search results don't reopen the list.
    private var active = false
    private var keyMonitor: Any?
    @Published var suggestions: [Suggestion] = []
    @Published var resolving = false
    @Published var error: String? = nil
    private let completer = MKLocalSearchCompleter()
    private var remote: [Suggestion] = []

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
        // Arrow keys move through suggestions, Return picks, Escape closes the list.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.editing, !self.suggestions.isEmpty else { return e }
            switch e.keyCode {
            case 125: self.move(1); return nil          // down
            case 126: self.move(-1); return nil         // up
            case 36, 76: self.pickSelected(); return nil // return, enter
            case 53: self.dismiss(); return nil         // escape
            default: return e
            }
        }
    }

    private func move(_ d: Int) {
        let n = suggestions.count
        selected = selected.map { min(n - 1, max(0, $0 + d)) } ?? (d > 0 ? 0 : n - 1)
    }

    func pickSelected() { pick(suggestions[selected ?? 0]) }

    func pick(_ s: Suggestion) {
        resolve(s) { [weak self] p in if let p { self?.onPick?(p) } }
    }

    /// Closes the suggestion list without changing the text.
    func dismiss() {
        active = false
        remote = []; suggestions = []; selected = nil
        completer.cancel()
    }

    private func update() {
        error = nil
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty {
            dismiss()
            return
        }
        completer.queryFragment = q
        publish()
    }

    /// Fills the field with a picked place without searching again.
    func show(_ text: String) {
        showingPick = true
        query = text
        showingPick = false
    }

    private var local: [Suggestion] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count >= 2 else { return [] }
        let q2 = q.replacingOccurrences(of: " ", with: "_")
        var ids = TimeZone.knownTimeZoneIdentifiers.filter { $0.lowercased().contains(q2) }
        if ["utc", "gmt"].contains(q) { ids.insert("UTC", at: 0) }
        return ids.prefix(3).map {
            Suggestion(title: $0.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? $0,
                       subtitle: "Time zone · \($0)", completion: nil, timeZoneID: $0)
        }
    }

    private func publish() {
        guard active else { return }
        suggestions = Array(remote.prefix(6)) + local.filter { l in !remote.contains { $0.title == l.title } }
        selected = nil
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        remote = completer.results.map {
            Suggestion(title: $0.title, subtitle: $0.subtitle, completion: $0, timeZoneID: nil)
        }
        publish()
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        remote = []
        publish()
    }

    /// Looks up the time zone for a suggestion.
    func resolve(_ s: Suggestion, done: @escaping (PickedPlace?) -> Void) {
        let label = s.subtitle.isEmpty || s.timeZoneID != nil ? s.title : "\(s.title), \(s.subtitle)"
        if let id = s.timeZoneID { return done(PickedPlace(label: s.title, timeZoneID: id)) }
        guard let c = s.completion else { return done(nil) }
        resolving = true
        MKLocalSearch(request: MKLocalSearch.Request(completion: c)).start { [weak self] resp, _ in
            DispatchQueue.main.async {
                self?.resolving = false
                if let tz = resp?.mapItems.first(where: { $0.timeZone != nil })?.timeZone {
                    done(PickedPlace(label: label, timeZoneID: tz.identifier))
                } else {
                    self?.error = "Couldn't find a time zone for that place."
                    done(nil)
                }
            }
        }
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var people: [Person] = [] { didSet { save() } }
    @Published var mode: StripMode = Store.loadMode() {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "stripMode") }
    }
    @Published var now = Date()
    /// Whether Parallel opens at login (a macOS login item). Refreshed when the panel
    /// opens, since it can also be changed in System Settings.
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled
    /// Asked once, the first time the panel opens.
    @Published var askOpenAtLogin = !UserDefaults.standard.bool(forKey: "askedOpenAtLogin") {
        didSet { UserDefaults.standard.set(!askOpenAtLogin, forKey: "askedOpenAtLogin") }
    }
    private let key = "people"
    private var timer: Timer?

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([Person].self, from: data) {
            people = list
        }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.now = Date() }
        }
    }

    private static func loadMode() -> StripMode {
        let d = UserDefaults.standard
        if let raw = d.string(forKey: "stripMode"), let m = StripMode(rawValue: raw) { return m }
        // Older versions stored a single on/off "fullDay" flag.
        let m: StripMode = d.bool(forKey: "fullDay") ? .myDay : .centered
        d.set(m.rawValue, forKey: "stripMode")
        d.removeObject(forKey: "fullDay")
        return m
    }

    private func save() {
        if let data = try? JSONEncoder().encode(people) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Parallel: couldn't change login item: \(error)")
        }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// People grouped by time zone, sorted by UTC offset.
    var sorted: [Person] {
        people.sorted {
            let a = $0.timeZone.secondsFromGMT(for: now), b = $1.timeZone.secondsFromGMT(for: now)
            return a == b ? $0.name < $1.name : a < b
        }
    }
}

func timeString(_ date: Date, _ tz: TimeZone) -> String {
    let f = DateFormatter()
    f.timeZone = tz
    f.dateFormat = "h:mm a"
    return f.string(from: date)
}

func offsetString(_ date: Date, _ tz: TimeZone) -> String {
    let diff = tz.secondsFromGMT(for: date) - TimeZone.current.secondsFromGMT(for: date)
    if diff == 0 { return "+0" }
    let h = Double(diff) / 3600
    let s = h == h.rounded() ? String(Int(h)) : String(format: "%.1f", h)
    return (diff > 0 ? "+" : "") + s + "h"
}

/// "Tomorrow"/"Yesterday" (or "+2d"/"-2d" further out) when the date in `tz` at `date` differs from
/// my date at `reference` (now). With `showToday`, the same date is labeled "Today" instead of nothing.
func dayLabel(_ date: Date, _ tz: TimeZone, relativeTo reference: Date, showToday: Bool = false) -> String? {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz
    var local = Calendar(identifier: .gregorian)
    local.timeZone = .current
    let theirs = cal.dateComponents([.year, .month, .day], from: date)
    let mine = local.dateComponents([.year, .month, .day], from: reference)
    guard let t = cal.date(from: theirs), let m = cal.date(from: mine) else { return nil }
    let d = cal.dateComponents([.day], from: m, to: t).day ?? 0
    switch d {
    case 0: return showToday ? "Today" : nil
    case 1: return "Tomorrow"
    case -1: return "Yesterday"
    default: return d > 0 ? "+\(d)d" : "-\(-d)d"   // e.g. dragging far enough to reach two days away
    }
}

// MARK: - Hour grid

/// How each row's line is laid out. Chosen from the layout menu in the footer.
enum StripMode: String, CaseIterable {
    /// Everyone's line covers the same 24 hours, with now in the middle.
    case centered
    /// Everyone's line covers my day, midnight to midnight; the handle moves across.
    case myDay
    /// Each line covers that person's own day, midnight to midnight, so the handles don't line up.
    case localDay

    var name: String {
        switch self {
        case .centered: return "My now"
        case .myDay: return "My day"
        case .localDay: return "All days"
        }
    }
}

/// Each slot is half an hour. Centered mode shows 49 slots, so the current one sits exactly
/// in the middle (`nowIndex`) with 12 hours on each side; the day modes show 48 (midnight to midnight).
let centeredSlotCount = 49
let fullDaySlotCount = 48
let slotSeconds: TimeInterval = 1800
let nowIndex = 24
let barWidth: CGFloat = 4
let barGap: CGFloat = 2
/// The strip's canvas extends this far past each end so the handle isn't clipped at the edges.
let handleInset: CGFloat = 5
/// The bars set the panel's width; everything else fits inside it.
let stripWidth = CGFloat(centeredSlotCount) * (barWidth + barGap) - barGap

enum HourKind { case work, shoulder, weekend, night }

func hourInfo(_ date: Date, _ tz: TimeZone) -> (hour: Int, kind: HourKind) {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz
    let hour = cal.component(.hour, from: date)
    let weekday = cal.component(.weekday, from: date)
    let weekend = weekday == 1 || weekday == 7
    switch hour {
    case 9..<18: return (hour, weekend ? .weekend : .work)
    case 7..<9, 18..<22: return (hour, weekend ? .night : .shoulder)
    default: return (hour, .night)
    }
}

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var ui: UIState
    var adding: Bool { get { ui.adding } nonmutating set { ui.adding = newValue } }
    var newName: String { get { ui.newName } nonmutating set { ui.newName = newValue } }
    var editing: Bool { get { ui.editing } nonmutating set { ui.editing = newValue } }

    /// Start of the current half hour: bar `nowIndex` begins here.
    var baseSlot: Date {
        Date(timeIntervalSinceReferenceDate:
            (store.now.timeIntervalSinceReferenceDate / slotSeconds).rounded(.down) * slotSeconds)
    }
    /// When the line for `tz` starts.
    func windowStart(_ tz: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        switch store.mode {
        case .centered:
            return baseSlot.addingTimeInterval(Double(-nowIndex) * slotSeconds)
        case .myDay:
            cal.timeZone = .current
            return cal.startOfDay(for: store.now)
        case .localDay:
            cal.timeZone = tz
            return cal.startOfDay(for: store.now)
        }
    }
    var slotCount: Int { store.mode == .centered ? centeredSlotCount : fullDaySlotCount }
    /// Width of one slot (mark plus gap); the strip width stays fixed in every mode.
    var colWidth: CGFloat { (stripWidth + barGap) / CGFloat(slotCount) }
    /// The slot holding time `t` on the line for `tz`. In the each-person's-day layout a line is
    /// one repeating day, so times past either end wrap around to the other side; otherwise they stop at the end.
    func index(of t: Date, _ tz: TimeZone) -> Int {
        let raw = Int(floor(t.timeIntervalSince(windowStart(tz)) / slotSeconds))
        if store.mode == .localDay { return ((raw % slotCount) + slotCount) % slotCount }
        return min(slotCount - 1, max(0, raw))
    }
    /// The time being shown: now, or the dragged-to time.
    var shownTime: Date { store.now.addingTimeInterval(ui.previewOffset) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 18) {
                // Viewing: city and offset (zone for Me). Dragging: every row shows its day and time.
                row(name: "Me",
                    place: nil,
                    tz: .current,
                    detail: previewing ? detail(for: .current) : (TimeZone.current.abbreviation(for: shownTime) ?? ""),
                    onDelete: nil)

                ForEach(store.sorted) { c in
                    row(name: c.name,
                        place: shortPlace(c.place, c.timeZoneID),
                        tz: c.timeZone,
                        detail: detail(for: c.timeZone),
                        onDelete: { store.people.removeAll { $0.id == c.id } })
                        .help(c.place ?? c.timeZoneID)
                }
            }
            .padding(.vertical, 4)

            if store.askOpenAtLogin {
                HStack {
                    Text("Open Parallel at login?").foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Group {
                        Button("Not Now") { store.askOpenAtLogin = false }
                        Button("Yes") {
                            store.setOpenAtLogin(true)
                            store.askOpenAtLogin = false
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if store.people.isEmpty && !adding {
                Text("No one here yet. Add someone from the \(Image(systemName: "gearshape")) menu.")
                    .foregroundStyle(.secondary)
            }

            if adding {
                Divider()
                TextField("Name", text: $ui.newName, onEditingChanged: { if $0 { ui.search.dismiss() } })
                CityPicker(search: ui.search)
                // A live preview of the new row, shown once either field has a value.
                let name = newName.trimmingCharacters(in: .whitespaces)
                let typedCity = ui.search.query.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty || ui.picked != nil || !typedCity.isEmpty {
                    let tz = ui.picked.flatMap { TimeZone(identifier: $0.timeZoneID) }
                    row(name: name.isEmpty ? "Name" : name,
                        place: ui.picked.map { shortPlace($0.label, $0.timeZoneID) } ?? (typedCity.isEmpty ? "City" : typedCity),
                        tz: tz ?? .current,
                        detail: tz.map { detail(for: $0) } ?? "",
                        onDelete: nil,
                        namePlaceholder: name.isEmpty,
                        noCity: tz == nil)
                        .padding(.vertical, 6)
                }
            }

            Divider()
            // Footer: settings menu on the left, the app name centered, and on the right
            // the action for the current mode: Cancel/Quit while confirming a quit, Cancel/Add
            // while adding, Done while editing, otherwise the quit button.
            ZStack {
                Text("Parallel").bold()
                HStack {
                    Menu {
                        Section("People") {
                            Button("Add") { ui.reset(); adding = true; editing = false }
                                .disabled(adding)
                            Toggle("Edit", isOn: $ui.editing)
                                .disabled(store.people.isEmpty)
                        }
                        // Checkmark items rather than an inline Picker, which would add its
                        // own divider under the section title.
                        Section("Layout") {
                            ForEach(StripMode.allCases, id: \.self) { m in
                                Toggle(m.name, isOn: Binding(
                                    get: { store.mode == m },
                                    set: { if $0 { store.mode = m } }))
                            }
                        }
                        Section("Parallel") {
                            Toggle("Open at Login", isOn: Binding(
                                get: { store.openAtLogin },
                                set: { store.setOpenAtLogin($0) }))
                            Button("Check for Updates…") { Updates.controller.checkForUpdates(nil) }
                            Button("About Parallel") { showAbout() }
                        }
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Settings")
                    // Menus draw their icon in the main text color whatever style they're
                    // given; fading it matches the gray of the borderless quit button.
                    .opacity(0.6)
                    Spacer()
                    if ui.confirmingQuit {
                        Group {
                            Button("Cancel") { ui.confirmingQuit = false }
                                .keyboardShortcut(.cancelAction)
                            Button("Quit") { NSApp.terminate(nil) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if adding {
                        Group {
                            Button("Cancel") { ui.reset(); clearFocus() }
                                .keyboardShortcut(.cancelAction)
                            Button("Add") { addPerson() }
                                .keyboardShortcut(.defaultAction)
                                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || ui.picked == nil)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if editing {
                        Button("Done") { editing = false }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    } else {
                        Button { ui.confirmingQuit = true } label: { Image(systemName: "power") }
                            .help("Quit Parallel")
                    }
                }
            }
            .frame(height: 22)   // both footer states are the same height, so the panel doesn't jump
            .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: stripWidth + 28)
        .font(.system(size: 12))
        .onDisappear { ui.confirmingQuit = false }
        .onAppear { store.openAtLogin = SMAppService.mainApp.status == .enabled }
        // Clicking empty space (or plain text) clears keyboard focus and its ring.
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { clearFocus() })
    }

    /// Viewing: day (if different from mine) and offset from me.
    /// Dragging: just the day (Yesterday / Today / Tomorrow), relative to my today.
    func detail(for tz: TimeZone) -> String {
        if previewing { return dayLabel(shownTime, tz, relativeTo: store.now, showToday: true) ?? "" }
        return [dayLabel(shownTime, tz, relativeTo: store.now), offsetString(shownTime, tz)].compactMap { $0 }.joined(separator: " · ")
    }

    var previewing: Bool { ui.dragging || ui.previewOffset != 0 }

    func addPerson() {
        guard let p = ui.picked else { return }
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        store.people.append(Person(name: name, timeZoneID: p.timeZoneID, place: p.label))
        ui.reset()
        clearFocus()
    }

    /// The standard Mac About window (icon, name, version), plus a link to the website.
    func showAbout() {
        let site = "https://alitorbati.github.io/parallel"
        let credits = NSMutableAttributedString(string: "alitorbati.github.io/parallel", attributes: [
            .link: URL(string: site)!,
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
        ])
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        credits.addAttribute(.paragraphStyle, value: center, range: NSRange(location: 0, length: credits.length))
        NSApp.activate(ignoringOtherApps: true)   // a menu bar app isn't frontmost on its own
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    func clearFocus() {
        NSApp.keyWindow?.makeFirstResponder(nil)
        ui.search.editing = false
    }


    /// The city alone, e.g. "Bengaluru" from "Bengaluru, India".
    func shortPlace(_ place: String?, _ timeZoneID: String) -> String {
        if let p = place, let city = p.split(separator: ",").first { return String(city) }
        return timeZoneID.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? timeZoneID
    }
}

extension ContentView {
    @ViewBuilder
    /// `namePlaceholder` / `noCity` dim the parts of the add-form preview that aren't filled in yet.
    func row(name: String, place: String?, tz: TimeZone, detail: String,
             onDelete: (() -> Void)?, namePlaceholder: Bool = false, noCity: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // One font size throughout; hierarchy comes from color and grouping.
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(name).lineLimit(1)
                    .foregroundStyle(namePlaceholder ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                if let place {
                    Text(place).foregroundStyle(noCity ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))
                        .lineLimit(1).truncationMode(.tail)
                        .layoutPriority(-1)
                }
                Spacer(minLength: 10)
                Text(detail)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                // Digits roll up or down like a dial as the time changes.
                Text(noCity ? "–:–" : timeString(shownTime, tz))
                    .foregroundStyle(noCity ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                    .monospacedDigit()
                    .lineLimit(1)
                    .contentTransition(.numericText(value: shownTime.timeIntervalSinceReferenceDate))
                    .animation(.snappy(duration: 0.25), value: shownTime)
                if editing {
                    Button { onDelete?() } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .opacity(onDelete == nil ? 0 : 1)
                    .disabled(onDelete == nil)
                }
            }
            hourStrip(tz)
                .opacity(noCity ? 0.25 : 1)
                .allowsHitTesting(!noCity)
        }
    }

    /// The day/night kind of each half-hour bar, and whether it starts on the hour, in `tz`.
    func slots(_ tz: TimeZone) -> [(kind: HourKind, onHour: Bool)] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let start = windowStart(tz)
        return (0..<slotCount).map { i in
            let t = start.addingTimeInterval(Double(i) * slotSeconds)
            return (hourInfo(t, tz).kind, cal.component(.minute, from: t) == 0)
        }
    }

    /// Dragging along the line for `tz` previews the time under the pointer, for everyone.
    func dragGesture(_ tz: TimeZone) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                ui.dragging = true
                // Show the start of the bar under the pointer (:00 or :30);
                // the current bar shows the actual time.
                // The gesture view starts at the line itself (the canvas margin is outside it).
                let slot = Int(floor((g.location.x + barGap / 2) / colWidth))
                let i = min(slotCount - 1, max(0, slot))
                ui.previewOffset = i == index(of: store.now, tz) ? 0
                    : windowStart(tz).addingTimeInterval(Double(i) * slotSeconds).timeIntervalSince(store.now)
            }
            .onEnded { _ in
                ui.dragging = false
                ui.previewOffset = 0
            }
    }

    func hourStrip(_ tz: TimeZone) -> some View {
        StripView(slots: slots(tz), highlight: index(of: shownTime, tz), cw: colWidth)
            .frame(width: stripWidth + 2 * handleInset, height: 16)
            .padding(.horizontal, -handleInset)
            .contentShape(Rectangle())
            .gesture(dragGesture(tz))
    }
}


/// A thin line in the text color whose pattern shows the time of day:
/// solid for working hours, dashes for mornings/evenings (and weekend daytime), dots for night.
struct StripView: View {
    let slots: [(kind: HourKind, onHour: Bool)]
    let highlight: Int
    /// Width of one slot, mark plus gap.
    let cw: CGFloat

    var body: some View {
        Canvas { ctx, size in
            var ctx = ctx
            ctx.translateBy(x: handleInset, y: 0)
            let h = size.height, w = size.width - 2 * handleInset, barWidth = cw - barGap
            let lineH: CGFloat = 2, y = (h - lineH) / 2
            func x(_ i: Int) -> CGFloat { CGFloat(i) * cw }
            // Slot i covers [left(i), left(i + 1)), clamped to the strip.
            func left(_ i: Int) -> CGFloat { min(w, max(0, x(i) - barGap / 2)) }

            var i = 0
            while i < slots.count {
                let kind = slots[i].kind
                switch kind {
                case .work:
                    // Solid: one continuous rounded segment per run of working slots.
                    var j = i
                    while j < slots.count && slots[j].kind == .work { j += 1 }
                    ctx.fill(Path(roundedRect: CGRect(x: left(i) + 0.5, y: y, width: left(j) - left(i) - 1, height: lineH),
                                  cornerRadius: lineH / 2), with: .foreground)
                    i = j
                    continue
                case .shoulder, .weekend:
                    // Dash: one per slot.
                    ctx.fill(Path(roundedRect: CGRect(x: x(i), y: y, width: barWidth, height: lineH),
                                  cornerRadius: 0.5), with: .foreground)
                case .night:
                    // Dot: one per slot.
                    ctx.fill(Path(ellipseIn: CGRect(x: x(i) + (barWidth - lineH) / 2, y: y, width: lineH, height: lineH)),
                             with: .foreground)
                }
                i += 1
            }

            // Handle: a dot in the same color as the line.
            let cx = x(highlight) + barWidth / 2, d: CGFloat = 9
            ctx.fill(Path(ellipseIn: CGRect(x: cx - d / 2, y: (h - d) / 2, width: d, height: d)), with: .foreground)
        }
    }
}

struct CityPicker: View {
    @ObservedObject var search: CitySearch

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search any city", text: $search.query, onEditingChanged: { search.editing = $0 })
                    .textFieldStyle(.plain)
                if search.resolving { ProgressView().controlSize(.small) }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))

            ForEach(Array(search.suggestions.enumerated()), id: \.element.id) { i, s in
                Button { search.pick(s) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.title).lineLimit(1)
                        if !s.subtitle.isEmpty {
                            Text(s.subtitle).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5)
                    .fill(search.selected == i ? Color.primary.opacity(0.1) : .clear))
                .onHover { if $0 { search.selected = i } }
            }
            if let e = search.error {
                Text(e).foregroundStyle(.red)
            }
        }
    }
}

/// Auto-updates via Sparkle. Settings are in Info.plist (see build.sh): it checks the
/// feed about once a day, asks before installing, and its update window offers to
/// install future updates automatically.
@MainActor
enum Updates {
    static let delegate = UpdatesDelegate()
    static let controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: delegate)
}

final class UpdatesDelegate: NSObject, SPUStandardUserDriverDelegate {
    // Parallel lives in the menu bar and is rarely the active app, so bring Sparkle's
    // update window to the front when it appears.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                   forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        if handleShowingUpdate { NSApp.activate(ignoringOtherApps: true) }
    }
}

@main
struct ParallelApp: App {
    @StateObject private var store = Store()
    @StateObject private var ui = UIState()
    init() { _ = Updates.controller }   // start the updater at launch
    var body: some Scene {
        MenuBarExtra {
            ContentView().environmentObject(store).environmentObject(ui)
        } label: {
            Image(systemName: "globe")
        }
        .menuBarExtraStyle(.window)
    }
}
