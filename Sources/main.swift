// Mental Menubar: a panel that lists every menu bar item, including the ones hidden
// under the notch or pushed off screen, and opens one when you click it.
//
// It finds the items through Accessibility (each app's AXExtrasMenuBar) and
// opens them with AXPress. Neither needs the menu bar to be on screen, so it
// works with "Automatically hide and show the menu bar" turned on.
//
//   --list        print the items and where they sit, then exit
//   --press N     open item N from --list, then exit
//   --reveal N    have Hidden Bar, Ice or Thaw show item N, then hide it again
//
// MENTAL_MENUBAR_DEV_BACKGROUND=1 runs it with no Dock icon, no menu bar item and
// no hotkey, and shows the panel off screen at x = -20000 so it can be
// captured by window id without getting in the way.

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

// MARK: - Accessibility helpers

enum AX {
    static func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &value) == .success ? value : nil
    }

    static func string(_ el: AXUIElement, _ name: String) -> String? {
        guard let s = attr(el, name) as? String, !s.isEmpty else { return nil }
        return s
    }

    static func children(_ el: AXUIElement, _ name: String = kAXChildrenAttribute) -> [AXUIElement] {
        attr(el, name) as? [AXUIElement] ?? []
    }

    /// Frame in global CoreGraphics coordinates (origin top-left of the main screen).
    static func frame(_ el: AXUIElement) -> CGRect? {
        guard let p = attr(el, kAXPositionAttribute), let s = attr(el, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &point)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }

    static func setPosition(_ el: AXUIElement, _ point: CGPoint) {
        var point = point
        if let value = AXValueCreate(.cgPoint, &point) {
            AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, value)
        }
    }
}

// MARK: - Log

/// Appends to ~/Library/Logs/Mental Menubar.log, to see why a press did nothing.
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Mental Menubar.log")
    static let queue = DispatchQueue(label: "log")
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func write(_ message: String) {
        let line = "\(formatter.string(from: Date())) \(message)\n"
        queue.async {
            if let h = try? FileHandle(forWritingTo: url) {
                h.seekToEndOfFile()
                h.write(Data(line.utf8))
                try? h.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
        if CommandLine.arguments.contains("--press") { print(line, terminator: "") }
    }
}

// MARK: - Menu bar auto-hide

/// Turns "Automatically hide and show the menu bar" off while an item is open.
///
/// With the menu bar hidden, items sit just above the screen, so a window an
/// item positions under itself lands at the very top, behind the notch. With
/// the menu bar shown it lands below it. This is the same setting System
/// Settings changes, and the notification makes the menu bar follow it within
/// about 0.3 s.
enum MenuBarHiding {
    private static let key = "_HIHideMenuBar" as CFString
    private static let lock = NSLock()
    private static var holds = 0
    /// Set while Mental Menubar has auto-hide turned off, so a crash or quit can't
    /// leave it off.
    private static let restoreKey = "restoreAutoHide"

    static var isHidden: Bool {
        CFPreferencesCopyValue(key, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Bool ?? false
    }

    private static func set(_ hidden: Bool) {
        CFPreferencesSetValue(key, hidden as CFBoolean, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        DistributedNotificationCenter.default().postNotificationName(
            .init("AppleInterfaceMenuBarHidingChangedNotification"), object: nil, userInfo: nil, deliverImmediately: true)
    }

    /// Shows the menu bar if auto-hide is on. Returns true if the caller now
    /// holds it shown and must call `release()`.
    static func hold() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if holds > 0 { holds += 1; return true }
        guard isHidden else { return false }
        UserDefaults.standard.set(true, forKey: restoreKey)
        set(false)
        holds = 1
        Log.write("  auto-hide off")
        return true
    }

    static func release() {
        lock.lock(); defer { lock.unlock() }
        guard holds > 0 else { return }
        holds -= 1
        if holds == 0 { restore() }
    }

    /// Puts auto-hide back if Mental Menubar turned it off and didn't get to undo it.
    static func restoreIfNeeded() {
        lock.lock(); defer { lock.unlock() }
        holds = 0
        if UserDefaults.standard.bool(forKey: restoreKey) { restore() }
    }

    private static func restore() {
        set(true)
        UserDefaults.standard.removeObject(forKey: restoreKey)
        Log.write("  auto-hide back on")
    }
}

// MARK: - Screens

struct ScreenInfo {
    /// Frame in CoreGraphics coordinates, to compare with AX frames.
    let frame: CGRect
    /// The notch's horizontal span, on screens that have one.
    let notch: ClosedRange<CGFloat>?
    /// The notch itself, in CoreGraphics coordinates.
    var notchRect: CGRect? {
        notch.map { CGRect(x: $0.lowerBound, y: frame.minY, width: $0.upperBound - $0.lowerBound, height: notchHeight) }
    }
    let notchHeight: CGFloat

    /// How much of `r` can be seen: on some screen, and not behind a notch.
    static func visibleFraction(of r: CGRect, on screens: [ScreenInfo]) -> CGFloat {
        guard r.width > 0, r.height > 0 else { return 0 }
        func area(_ a: CGRect) -> CGFloat { a.isNull ? 0 : a.width * a.height }
        let seen = screens.reduce(CGFloat(0)) { sum, s in
            sum + area(s.frame.intersection(r)) - (s.notchRect.map { area($0.intersection(r)) } ?? 0)
        }
        return seen / area(r)
    }

    static func all() -> [ScreenInfo] {
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        return NSScreen.screens.map { s in
            let f = s.frame
            var notch: ClosedRange<CGFloat>?
            if let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea, left.maxX < right.minX {
                notch = left.maxX...right.minX
            }
            return ScreenInfo(frame: CGRect(x: f.minX, y: mainHeight - f.maxY, width: f.width, height: f.height),
                              notch: notch, notchHeight: s.safeAreaInsets.top)
        }
    }

    static func toCG(_ p: NSPoint) -> CGPoint {
        CGPoint(x: p.x, y: (NSScreen.screens.first?.frame.height ?? 0) - p.y)
    }
}

// MARK: - Menu bar items

enum Placement: String {
    case underNotch = "under the notch"
    case offScreen = "off screen"
    case visible = "visible"
}

struct BarItem: Identifiable {
    let id: String
    let pid: pid_t
    let appName: String
    let label: String?
    let frame: CGRect
    let placement: Placement
    let icon: NSImage
    let element: AXUIElement

    var name: String {
        // Apple's own extras all belong to Control Center; their label says which one.
        if appName == "Control Center" || appName == "SystemUIServer" { return label ?? appName }
        return appName
    }

    var detail: String? { name == label ? nil : label }
}

enum MenuBar {
    /// SF Symbols for Apple's extras, which otherwise all show the Control Center icon.
    static let appleSymbols: [String: String] = [
        "com.apple.menuextra.clock": "clock",
        "com.apple.menuextra.controlcenter": "switch.2",
        "com.apple.menuextra.sound": "speaker.wave.2.fill",
        "com.apple.menuextra.wifi": "wifi",
        "com.apple.menuextra.battery": "battery.100",
        "com.apple.menuextra.bluetooth": "dot.radiowaves.left.and.right",
        "com.apple.menuextra.focusmode": "moon.fill",
        "com.apple.menuextra.now-playing": "play.fill",
        "com.apple.menuextra.display": "display",
        "com.apple.menuextra.screenmirroring": "rectangle.on.rectangle",
        "com.apple.menuextra.spotlight": "magnifyingglass",
        "com.apple.menuextra.siri": "mic.fill",
        "com.apple.menuextra.airdrop": "airplayaudio",
        "com.apple.menuextra.keyboardbrightness": "light.max",
        "com.apple.menuextra.userswitcher": "person.crop.circle",
        "com.apple.menuextra.textinput": "keyboard",
    ]

    static func placement(of r: CGRect, on screens: [ScreenInfo]) -> Placement {
        // The screen whose menu bar holds the item: same column, top edge close
        // to the item. A hidden menu bar sits just above the screen, so allow
        // for that.
        guard let s = screens.first(where: {
            $0.frame.minX <= r.midX && r.midX < $0.frame.maxX && abs(r.minY - $0.frame.minY) < 60
        }) else { return .offScreen }
        // macOS never draws status items left of the notch; anything there is hidden.
        if let notch = s.notch, r.minX < notch.upperBound { return .underNotch }
        if r.minX < s.frame.minX - 1 || r.maxX > s.frame.maxX + 1 { return .offScreen }
        return .visible
    }

    static func scan() -> [BarItem] {
        // One unresponsive app shouldn't stall the whole scan.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.3)
        let me = getpid()
        let screens = ScreenInfo.all()
        // Ask only the apps that own a window at the status item level. Asking
        // every running app is slow, since some take the whole timeout to answer.
        let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        let owners = Set(windows.compactMap { w -> pid_t? in
            (w[kCGWindowLayer as String] as? Int) == Int(CGWindowLevelForKey(.statusWindow))
                ? (w[kCGWindowOwnerPID as String] as? Int).map { pid_t($0) } : nil
        })
        var items: [BarItem] = []
        for app in NSWorkspace.shared.runningApplications
        where owners.contains(app.processIdentifier) && app.processIdentifier != me && !app.isTerminated {
            let appEl = AXUIElementCreateApplication(app.processIdentifier)
            guard let barRef = AX.attr(appEl, "AXExtrasMenuBar"), CFGetTypeID(barRef) == AXUIElementGetTypeID() else { continue }
            let bar = barRef as! AXUIElement
            let appName = app.bundleIdentifier == "com.apple.TextInputMenuAgent"
                ? "Input Source" : app.localizedName ?? app.bundleIdentifier ?? "pid \(app.processIdentifier)"
            for (i, el) in AX.children(bar).enumerated() {
                // Spacers like Hidden Bar's separator are thousands of points wide.
                guard let frame = AX.frame(el), frame.width > 0, frame.width < 400 else { continue }
                var label = (AX.string(el, kAXTitleAttribute) ?? AX.string(el, kAXDescriptionAttribute) ?? AX.string(el, kAXHelpAttribute))
                    .map { $0.split(whereSeparator: \.isNewline).joined(separator: " · ") }
                if let l = label, NSImage(systemSymbolName: l, accessibilityDescription: nil) != nil {
                    label = nil // an SF Symbol name, not something to read
                }
                let identifier = AX.string(el, "AXIdentifier") ?? ""
                var icon = app.icon ?? NSWorkspace.shared.icon(for: .application)
                if let symbol = appleSymbols[identifier] ?? (app.bundleIdentifier == "com.apple.TextInputMenuAgent" ? "keyboard" : nil),
                   let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) {
                    icon = image
                }
                items.append(BarItem(
                    id: "\(app.processIdentifier)-\(i)-\(identifier)",
                    pid: app.processIdentifier,
                    appName: appName,
                    label: label,
                    frame: frame,
                    placement: placement(of: frame, on: screens),
                    icon: icon,
                    element: el
                ))
            }
        }
        // Left to right, the order they have in the menu bar.
        return items.sorted { $0.frame.minX < $1.frame.minX }
    }

    /// The app's windows that are ordered in, other than its status items:
    /// an open menu, popover or panel shows up here.
    static func shownWindows(of pid: pid_t) -> [CGWindowID: (layer: Int, bounds: CGRect)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let statusLevel = Int(CGWindowLevelForKey(.statusWindow))
        var out: [CGWindowID: (layer: Int, bounds: CGRect)] = [:]
        for w in list where (w[kCGWindowOwnerPID as String] as? Int) == Int(pid) {
            guard let layer = w[kCGWindowLayer as String] as? Int, layer != statusLevel,
                  let id = w[kCGWindowNumber as String] as? Int,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: b) else { continue }
            out[CGWindowID(id)] = (layer, bounds)
        }
        return out
    }

    /// Opens an item. `target` is where a popover that lands off screen should go,
    /// in CoreGraphics coordinates (its top centre). `holding` says the caller
    /// has turned auto-hide off with `MenuBarHiding.hold()`; this releases it
    /// once what the item opened has closed.
    static func open(_ item: BarItem, target: CGPoint, holding: Bool, done: (() -> Void)? = nil) {
        let beforeCG = Set(shownWindows(of: item.pid).keys)
        DispatchQueue.global(qos: .userInitiated).async {
            // An item Hidden Bar, Ice or Thaw pushed off screen opens its menu
            // off screen too, so have the manager show it first.
            let revealed = revealHiddenByManager(item)
            let settleMs = holding ? waitUntilSettled(item) : 0
            let start = Date()
            // An item that shows a menu often doesn't answer until the menu
            // closes, so press on another thread and watch for windows here.
            var err = AXError.success
            var pressMs = -1
            let pressed = DispatchSemaphore(value: 0)
            DispatchQueue.global(qos: .userInitiated).async {
                AXUIElementSetMessagingTimeout(item.element, 0.5)
                err = AXUIElementPerformAction(item.element, kAXPressAction as CFString)
                pressMs = Int(Date().timeIntervalSince(start) * 1000)
                pressed.signal()
            }
            // Wait up to 1.5 s for a menu or popover. Never press a second
            // time: a slow app would get its menu opened and then closed.
            var appeared: [(CGWindowID, (layer: Int, bounds: CGRect))] = []
            while Date().timeIntervalSince(start) < 1.5 {
                appeared = shownWindows(of: item.pid).filter { !beforeCG.contains($0.key) }.map { ($0.key, $0.value) }
                if !appeared.isEmpty { break }
                usleep(20_000)
            }
            let waitMs = Int(Date().timeIntervalSince(start) * 1000)
            // A menu or popover opens next to its item. When the item is off
            // screen or under the notch, so is what it opens: move it into view.
            rescue(item, opened: appeared.map { $0.1.bounds }, target: target)
            _ = pressed.wait(timeout: .now() + 1)
            let windows = appeared.map { "#\($0.0) layer \($0.1.layer) at \(Int($0.1.bounds.minX)),\(Int($0.1.bounds.minY)) \(Int($0.1.bounds.width))x\(Int($0.1.bounds.height))" }
            Log.write("\(item.name) [\(item.placement.rawValue), x=\(Int(item.frame.minX))]: settled in \(settleMs) ms, AXPress=\(err.rawValue) in \(pressMs) ms, "
                + (windows.isEmpty ? "nothing opened after \(waitMs) ms" : "opened \(windows.joined(separator: "; ")) after \(waitMs) ms"))
            if holding || revealed != nil {
                // Keep the menu bar, and the manager's items, shown until what
                // opened has closed.
                let ids = Set(appeared.map { $0.0 })
                let shownAt = Date()
                while !ids.isEmpty, Date().timeIntervalSince(shownAt) < 30 * 60,
                      !ids.isDisjoint(with: shownWindows(of: item.pid).keys) {
                    usleep(150_000)
                }
                Log.write("\(item.name) closed after \(Int(Date().timeIntervalSince(shownAt))) s")
                if let toggle = revealed { rehide(item, with: toggle) }
                if holding { MenuBarHiding.release() }
            }
            DispatchQueue.main.async { done?() }
        }
    }

    /// Waits for the menu bar to finish sliding in: the item has reached the
    /// top edge of its screen. Usually done already, since the panel shows the
    /// menu bar when it opens. Returns how long it took, in ms.
    static func waitUntilSettled(_ item: BarItem) -> Int {
        let start = Date()
        let screens = ScreenInfo.all()
        while Date().timeIntervalSince(start) < 0.6 {
            guard let f = AX.frame(item.element) else { break }
            guard let screen = screens.first(where: {
                $0.frame.minX <= f.midX && f.midX < $0.frame.maxX && abs(f.minY - $0.frame.minY) < 60
            }) else {
                // Off every screen: there's no edge to wait for, so give it the
                // usual slide time.
                usleep(300_000)
                break
            }
            if f.minY >= screen.frame.minY - 1 { break }
            usleep(16_000)
        }
        return Int(Date().timeIntervalSince(start) * 1000)
    }

    // MARK: Menu bar managers

    /// Hidden Bar, Ice and Thaw hide items by widening a divider, which pushes
    /// everything left of it off screen. What such an item opens lands off
    /// screen too, so the manager has to show its items first. Bartender is
    /// left out: it's closed source, and how it hides items isn't known.
    static let managers: [(bundleID: String, name: String, toggleIDs: [String])] = [
        ("com.dwarvesv.minimalbar", "Hidden Bar", ["hiddenbar_expandcollapse"]),
        ("com.jordanbaird.Ice", "Ice", ["Ice.ControlItem.Visible", "IceIcon"]),
        ("com.stonerl.Thaw", "Thaw", ["Thaw.ControlItem.Visible"]),
    ]

    /// The item that shows a running manager's hidden items, as the arrow in
    /// Hidden Bar or the app's icon in Ice and Thaw.
    static func managerToggle() -> (name: String, element: AXUIElement)? {
        for app in NSWorkspace.shared.runningApplications where !app.isTerminated {
            guard let id = app.bundleIdentifier,
                  let manager = managers.first(where: { id.hasPrefix($0.bundleID) }) else { continue }
            let appEl = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(appEl, 0.3)
            guard let barRef = AX.attr(appEl, "AXExtrasMenuBar"), CFGetTypeID(barRef) == AXUIElementGetTypeID() else { continue }
            // Its dividers are thousands of points wide while collapsed; the
            // toggle is a normal-sized item.
            let items = AX.children(barRef as! AXUIElement).compactMap { el -> (AXUIElement, CGRect, String)? in
                guard let f = AX.frame(el), f.width > 0, f.width < 400 else { return nil }
                return (el, f, AX.string(el, "AXIdentifier") ?? "")
            }
            if let named = items.first(where: { manager.toggleIDs.contains($0.2) }) {
                return (manager.name, named.0)
            }
            // Without a known identifier, the toggle is the manager's rightmost
            // item: its dividers sit to the left of it.
            if let rightmost = items.max(by: { $0.1.minX < $1.1.minX }) {
                return (manager.name, rightmost.0)
            }
        }
        return nil
    }

    /// Asks the running manager to show its hidden items, then waits for
    /// `item` to come on screen. Returns the toggle to press again afterwards,
    /// or nil when there was nothing to do or it didn't work.
    static func revealHiddenByManager(_ item: BarItem) -> (name: String, element: AXUIElement)? {
        // Where the item is now, not when the panel scanned: the manager may
        // have hidden its items again since.
        guard let current = AX.frame(item.element), placement(of: current, on: ScreenInfo.all()) == .offScreen,
              let toggle = managerToggle() else { return nil }
        let start = Date()
        AXUIElementSetMessagingTimeout(toggle.element, 0.5)
        let err = AXUIElementPerformAction(toggle.element, kAXPressAction as CFString)
        var now = current
        while Date().timeIntervalSince(start) < 1.0 {
            if let f = AX.frame(item.element) { now = f }
            if placement(of: now, on: ScreenInfo.all()) != .offScreen { break }
            usleep(16_000)
        }
        let shown = placement(of: now, on: ScreenInfo.all()) != .offScreen
        Log.write("\(item.name) [off screen, x=\(Int(current.minX))]: pressed \(toggle.name)'s toggle (AXPress=\(err.rawValue)), "
            + (shown ? "item at x=\(Int(now.minX)) after" : "item still off screen after")
            + " \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        return shown ? toggle : nil
    }

    /// Hides the manager's items again, unless it already did that itself.
    static func rehide(_ item: BarItem, with toggle: (name: String, element: AXUIElement)) {
        guard let f = AX.frame(item.element), placement(of: f, on: ScreenInfo.all()) != .offScreen else { return }
        let err = AXUIElementPerformAction(toggle.element, kAXPressAction as CFString)
        Log.write("  pressed \(toggle.name)'s toggle again to hide its items (AXPress=\(err.rawValue))")
    }

    static func rescue(_ item: BarItem, opened: [CGRect], target: CGPoint) {
        let screens = ScreenInfo.all()
        // Anything behind the notch counts, however little.
        let hidden = opened.filter { r in
            ScreenInfo.visibleFraction(of: r, on: screens) < 0.99
                || screens.contains { $0.notchRect.map { !$0.intersection(r).isNull } ?? false }
        }
        guard !hidden.isEmpty else { return }
        // Windows (popovers, panels) are in the app's AXWindows; an open menu
        // hangs off the item itself.
        let appEl = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(appEl, 0.3)
        AXUIElementSetMessagingTimeout(item.element, 0.3)
        let candidates = AX.children(appEl, kAXWindowsAttribute) + AX.children(item.element)
        for r in hidden {
            let to = CGPoint(x: target.x - r.width / 2, y: target.y)
            guard let el = candidates.first(where: { c in
                guard let f = AX.frame(c) else { return false }
                return abs(f.minX - r.minX) < 4 && abs(f.minY - r.minY) < 4 && abs(f.width - r.width) < 4
            }) else {
                Log.write("  can't move the window at \(Int(r.minX)),\(Int(r.minY)): not found in Accessibility")
                continue
            }
            let role = AX.string(el, kAXRoleAttribute) ?? "?"
            var settable: DarwinBoolean = false
            AXUIElementIsAttributeSettable(el, kAXPositionAttribute as CFString, &settable)
            AX.setPosition(el, to)
            let now = AX.frame(el)
            Log.write("  moved \(role) from \(Int(r.minX)),\(Int(r.minY)) to \(Int(to.x)),\(Int(to.y)): settable=\(settable.boolValue), now at "
                + (now.map { "\(Int($0.minX)),\(Int($0.minY))" } ?? "?"))
        }
    }
}

// MARK: - Model

final class BarModel: ObservableObject {
    @Published var items: [BarItem] = []
    @Published var trusted = AXIsProcessTrusted()
    @Published var showVisible = UserDefaults.standard.bool(forKey: "showVisible") {
        didSet { UserDefaults.standard.set(showVisible, forKey: "showVisible") }
    }
    @Published var revealMenuBar = UserDefaults.standard.object(forKey: "revealMenuBar") as? Bool ?? true {
        didSet { UserDefaults.standard.set(revealMenuBar, forKey: "revealMenuBar") }
    }
    var onOpen: (BarItem) -> Void = { _ in }

    var hidden: [BarItem] { items.filter { $0.placement != .visible } }
    var visible: [BarItem] { items.filter { $0.placement == .visible } }

    func reload() {
        trusted = AXIsProcessTrusted()
        items = trusted ? MenuBar.scan() : []
    }
}

// MARK: - UI

struct ItemCell: View {
    let item: BarItem
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            VStack(spacing: 4) {
                // App icons carry their own padding; symbols need some added.
                Image(nsImage: item.icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: item.icon.isTemplate ? 22 : 30, height: item.icon.isTemplate ? 22 : 30)
                    .frame(width: 30, height: 30)
                    .foregroundStyle(.primary)
                Text(item.name)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(item.detail ?? " ")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 76, height: 70)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? Color.primary.opacity(0.1) : .clear))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("\(item.appName)\(item.label.map { " – \($0)" } ?? ""), \(item.placement.rawValue)")
    }
}

struct PanelContent: View {
    @ObservedObject var model: BarModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    private let columns = [GridItem(.adaptive(minimum: 76, maximum: 76), spacing: 6)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.trusted {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Mental Menubar needs Accessibility access to see and open menu bar items.")
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Open Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                        Button("Check again") { model.reload() }
                    }
                }
            } else {
                section("Hidden", model.hidden, empty: "Nothing is hidden right now.")
                if model.showVisible {
                    section("In the menu bar", model.visible, empty: "No visible items.")
                }
            }

            Divider()
            HStack(spacing: 14) {
                Toggle("Show visible items", isOn: $model.showVisible)
                Toggle("Show menu bar while open", isOn: $model.revealMenuBar)
                    .help("Turns auto-hide off while an item's menu is open, so it opens below the notch")
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.borderless)
            }
            .toggleStyle(.checkbox)
            .font(.caption)
        }
        .padding(12)
        .frame(width: 6 * 76 + 5 * 6 + 24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [BarItem], empty: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        if items.isEmpty {
            Text(empty).font(.callout).foregroundStyle(.secondary)
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(items) { item in
                    ItemCell(item: item) { model.onOpen(item) }
                }
            }
        }
    }
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

// MARK: - Hotkey

/// A global hotkey through Carbon, which needs no extra permission.
final class HotKey {
    private static var action: () -> Void = {}
    private var ref: EventHotKeyRef?

    init(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        HotKey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            HotKey.action()
            return noErr
        }, 1, &spec, nil, nil)
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: 0x4E424152, id: 1),
                            GetApplicationEventTarget(), 0, &ref)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = BarModel()
    let devBackground = ProcessInfo.processInfo.environment["MENTAL_MENUBAR_DEV_BACKGROUND"] == "1"
    var panel: Panel!
    var statusItem: NSStatusItem?
    var hotKey: HotKey?
    var clickMonitor: Any?
    /// The panel shows the menu bar while it's open, so it has finished sliding
    /// in by the time an item is clicked.
    var panelHolding = false

    func applicationDidFinishLaunching(_ note: Notification) {
        MenuBarHiding.restoreIfNeeded()
        panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        let host = NSHostingController(rootView: PanelContent(model: model))
        host.sizingOptions = [.preferredContentSize]
        panel.contentViewController = host

        model.onOpen = { [weak self] item in self?.open(item) }

        if devBackground {
            NSApp.setActivationPolicy(.prohibited)
            model.showVisible = ProcessInfo.processInfo.environment["MENTAL_MENUBAR_DEV_SHOW_VISIBLE"] == "1"
            model.reload()
            panel.layoutIfNeeded()
            panel.setFrameOrigin(NSPoint(x: -20000, y: 200))
            panel.orderFrontRegardless()
            print("window \(panel.windowNumber)")
            fflush(stdout)
            // MENTAL_MENUBAR_DEV_SNAPSHOT=file.png draws the panel to a file and quits.
            if let path = ProcessInfo.processInfo.environment["MENTAL_MENUBAR_DEV_SNAPSHOT"] {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [panel] in
                    guard let view = panel?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                    exit(0)
                }
            }
            return
        }

        if !AXIsProcessTrusted() {
            // Shows the system prompt once; the panel explains it too.
            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "mentalmenubar"
        let icon = Bundle.main.image(forResource: "MenuBarIcon")
            ?? NSImage(systemSymbolName: "menubar.rectangle", accessibilityDescription: nil)
        icon?.isTemplate = true
        icon?.size = NSSize(width: 16, height: 16)
        icon?.accessibilityDescription = "Mental Menubar"
        item.button?.image = icon
        item.button?.target = self
        item.button?.action = #selector(statusClicked)
        statusItem = item

        // ⌃⌥⌘B, for when Mental Menubar's own item ends up under the notch.
        hotKey = HotKey(keyCode: kVK_ANSI_B, modifiers: controlKey | optionKey | cmdKey) { [weak self] in
            self?.toggle(anchor: nil)
        }
    }

    @objc func statusClicked() {
        toggle(anchor: statusItem?.button?.window?.frame)
    }

    /// Shows the panel under `anchor` (a menu bar button's frame), or at the
    /// top centre of the screen with the pointer.
    func toggle(anchor: NSRect?) {
        if panel.isVisible { hide(); return }
        let revealing = model.revealMenuBar && !panelHolding && MenuBarHiding.isHidden
        if model.revealMenuBar, !panelHolding { panelHolding = MenuBarHiding.hold() }
        model.reload()
        place(anchor: anchor)
        panel.makeKeyAndOrderFront(nil)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hide()
        }
        // A hidden menu bar lays its items out as if the notch weren't there,
        // so that first scan finds nothing hidden. Scan again once it's in.
        if revealing { rescanWhenShown(anchor: anchor) }
    }

    /// Waits for the menu bar to finish sliding in, then lists the items again.
    /// It watches an item on a notched screen, as `open` does, since that's
    /// the menu bar whose layout changes.
    private func rescanWhenShown(anchor: NSRect?) {
        let screens = ScreenInfo.all()
        let onNotch = model.items.first { item in
            screens.contains { $0.notch != nil && $0.frame.minX <= item.frame.midX && item.frame.midX < $0.frame.maxX }
        }
        let probe = onNotch ?? model.items.first
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let waited = probe.map { MenuBar.waitUntilSettled($0) } ?? 0
            // Give macOS a moment to push items under the notch.
            usleep(50_000)
            DispatchQueue.main.async {
                guard let self, self.panel.isVisible else { return }
                self.model.reload()
                self.place(anchor: anchor)
                Log.write("menu bar in after \(waited) ms, \(self.model.hidden.count) hidden")
            }
        }
    }

    /// Sizes the panel to its content and puts it under `anchor`.
    private func place(anchor: NSRect?) {
        panel.layoutIfNeeded()
        let size = panel.contentViewController?.view.fittingSize ?? panel.frame.size
        let mouse = NSEvent.mouseLocation
        let screen = anchor.flatMap { a in NSScreen.screens.first { $0.frame.intersects(a) } }
            ?? NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main!
        let top: CGFloat
        let midX: CGFloat
        if let a = anchor, a.minY >= screen.frame.minY {
            top = a.minY - 4
            midX = a.midX
        } else {
            // Below the menu bar or notch, even when the menu bar is hidden.
            let inset = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
            top = screen.frame.maxY - inset - 6
            midX = screen.frame.midX
        }
        let x = min(max(midX - size.width / 2, screen.frame.minX + 8), screen.frame.maxX - size.width - 8)
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    func hide() {
        panel.orderOut(nil)
        if let m = clickMonitor { NSEvent.removeMonitor(m) }
        clickMonitor = nil
        if panelHolding {
            panelHolding = false
            MenuBarHiding.release()
        }
    }

    func applicationWillTerminate(_ note: Notification) {
        MenuBarHiding.restoreIfNeeded()
    }

    func windowDidResignKey(_ note: Notification) {
        if !devBackground { hide() }
    }

    func open(_ item: BarItem) {
        let target = ScreenInfo.toCG(NSPoint(x: panel.frame.midX, y: panel.frame.maxY))
        Log.write("clicked \(item.name) in the panel")
        // Take the item's hold before the panel lets go of its own, so the
        // menu bar doesn't start to hide in between.
        let holding = model.revealMenuBar && MenuBarHiding.hold()
        hide()
        // Give the panel a moment to give up focus, so that change doesn't
        // land after the item's menu opened and close it again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            MenuBar.open(item, target: target, holding: holding)
        }
    }
}

// MARK: - Entry point

let args = CommandLine.arguments
if args.contains("--list") || args.contains("--press") || args.contains("--reveal") {
    guard AXIsProcessTrusted() else {
        print("No Accessibility access. Grant it to the app running this (Terminal, iTerm…) in System Settings.")
        exit(1)
    }
    let items = MenuBar.scan()
    if let i = args.firstIndex(of: "--reveal") {
        guard i + 1 < args.count, let n = Int(args[i + 1]), items.indices.contains(n) else {
            print("Usage: --reveal N, where N is a number from --list")
            exit(1)
        }
        let item = items[n]
        print("\(item.name): \(item.placement.rawValue) at x=\(Int(item.frame.minX))")
        guard let toggle = MenuBar.revealHiddenByManager(item) else {
            print(MenuBar.managerToggle().map { "\($0.name) didn't bring it on screen" } ?? "No Hidden Bar, Ice or Thaw running, or the item isn't off screen")
            Log.queue.sync {}
            exit(1)
        }
        let f = AX.frame(item.element) ?? .zero
        print("\(toggle.name) showed it: now \(MenuBar.placement(of: f, on: ScreenInfo.all()).rawValue) at x=\(Int(f.minX))")
        usleep(500_000)
        MenuBar.rehide(item, with: toggle)
        usleep(500_000)
        let after = AX.frame(item.element) ?? .zero
        print("After hiding again: \(MenuBar.placement(of: after, on: ScreenInfo.all()).rawValue) at x=\(Int(after.minX))")
        Log.queue.sync {}
        exit(0)
    }
    if let i = args.firstIndex(of: "--press") {
        guard i + 1 < args.count, let n = Int(args[i + 1]), items.indices.contains(n) else {
            print("Usage: --press N, where N is a number from --list")
            exit(1)
        }
        let item = items[n]
        print("Opening \(item.name)\(item.detail.map { " (\($0))" } ?? ""), \(item.placement.rawValue)")
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
        let target = ScreenInfo.toCG(NSPoint(x: screen.frame.midX, y: screen.frame.maxY - 40))
        let holding = !args.contains("--keep-hidden") && MenuBarHiding.hold()
        MenuBar.open(item, target: target, holding: holding) { Log.queue.sync {}; exit(0) }
        RunLoop.main.run()
    }
    for (n, item) in items.enumerated() {
        let f = item.frame
        print(String(format: "%2d  %-16@ %-28@ %-20@ x=%.0f w=%.0f", n,
                     item.placement.rawValue as NSString, item.name as NSString,
                     (item.detail ?? "") as NSString, f.minX, f.width))
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
