import AppKit
import SwiftUI

final class SettingsStore: ObservableObject {
    let backend: BCSettingsBackend
    @Published private(set) var options = [String: NSNumber]()
    @Published private(set) var models = [SettingsModel]()
    @Published private(set) var behaviors = [SettingsBehavior]()
    @Published private(set) var shortcuts = [String: String]()
    @Published var page = 0
    @Published var notices = [String]()
    @Published var unread = false
    @Published var loadOutline: (id: String, progress: CGFloat)?
    @Published var recording: String?
    private var recordingOriginal: String?
    private var recordingBehavior = false
    @Published private(set) var primary = ""
    private let covers = NSCache<NSString, NSImage>()
    var logo: NSImage?
    var icons = [NSImage]()
    private var monitor: Any?

    init(_ backend: BCSettingsBackend) {
        self.backend = backend
        let root = URL(fileURLWithPath: backend.assetRoot())
        logo = NSImage(contentsOf: root.appendingPathComponent("bongocat.png"))
        if let atlas = NSImage(contentsOf: root.appendingPathComponent("ui-symbols@4x.png")),
           let cg = atlas.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let side = cg.height
            for i in 0..<(cg.width / side) {
                if let cell = cg.cropping(to: CGRect(x: i * side, y: 0, width: side, height: side)) {
                    icons.append(NSImage(cgImage: cell, size: NSSize(width: 24, height: 24)))
                }
            }
        }
    }
    func refresh() {
        let snapshot = backend.snapshot()
        let active = snapshot["primary"] as? String ?? ""
        let values = snapshot["options"] as? [String: NSNumber] ?? [:]
        let catalog = (snapshot["models"] as? [[String: Any]] ?? []).compactMap(SettingsModel.init)
        let actions = (snapshot["behaviors"] as? [[String: Any]] ?? []).compactMap(SettingsBehavior.init)
        let keys = snapshot["shortcuts"] as? [String: String] ?? [:]
        if active != primary { primary = active }
        if options != values { options = values }
        if catalog != models { models = catalog }
        if actions != behaviors { behaviors = actions }
        if keys != shortcuts { shortcuts = keys }
    }
    func cover(at path: String) -> NSImage? {
        if let image = covers.object(forKey: path as NSString) { return image }
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        covers.setObject(image, forKey: path as NSString)
        return image
    }
    func invalidateCovers(_ path: String? = nil) {
        if let path = path { covers.removeObject(forKey: path as NSString) }
        else { covers.removeAllObjects() }
        objectWillChange.send()
    }
    func t(_ key: String, _ fallback: String) -> String { backend.text(key, fallback) }
    func number(_ key: String) -> Double { options[key]?.doubleValue ?? 0 }
    func flag(_ key: String) -> Bool { options[key]?.boolValue ?? false }
    func setOpacity(_ value: Double) {
        let percent = min(100, max(10, value.rounded()))
        guard percent != number("opacity") else { return }
        _ = backend.apply("option", "opacity", String(percent))
        options["opacity"] = NSNumber(value: percent)
    }
    func set(_ key: String, _ value: Double) { action("option", key, String(value)) }
    func action(_ action: String, _ target: String = "", _ value: String = "") {
        if let error = backend.apply(action, target, value) { notify(error) }
        // AppKit may keep the main loop inside a stepper tracking session.
        if action == "option" { options = backend.options() }
    }
    func importFolders(_ urls: [URL]) {
        if let error = backend.importFolders(urls) { notify(error) }
    }
    func chooseFolders() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.beginSheetModal(for: window) { [weak self] result in
            if result == .OK { self?.importFolders(panel.urls) }
        }
    }
    func notify(_ message: String) {
        notices = Array(([message] + notices).prefix(20))
        unread = true
    }
    func stopRecording(cancel: Bool = true) {
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let key = recording {
            if cancel, let original = recordingOriginal {
                action(recordingBehavior ? "behaviorKey" : "shortcut", key, original)
            }
            _ = backend.apply("record", "", "0")
        }
        recordingOriginal = nil
        recording = nil
    }
    func record(_ target: String, behavior: Bool) {
        guard recording != target else { return }
        stopRecording()
        recording = target
        recordingBehavior = behavior
        let original = behavior ? behaviors.first(where: { $0.id == target })?.shortcut : shortcuts[target]
        var primaryKey: UInt16?
        _ = backend.apply("record", "", "1")
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self = self else { return event }
            if event.type == .keyUp {
                if event.keyCode == primaryKey { self.stopRecording(cancel: false) }
                return nil
            }
            if event.isARepeat { return nil }
            if event.keyCode == 53 { self.stopRecording(); return nil }
            var chord = ""
            if event.keyCode != 51 && event.keyCode != 117 {
                guard let key = self.backend.keyName(event.keyCode) else { return nil }
                let modifiers: [(NSEvent.ModifierFlags, String)] = [
                    (.control, "Control"), (.shift, "Shift"), (.option, "Alt"), (.command, "Meta")]
                chord = (modifiers.compactMap { event.modifierFlags.contains($0.0) ? $0.1 : nil } + [key]).joined(separator: "+")
            }
            if let error = self.backend.apply(behavior ? "behaviorKey" : "shortcut", target, chord) {
                self.notify(error)
                self.stopRecording()
            } else {
                primaryKey = event.keyCode
                self.recordingOriginal = original ?? ""
            }
            return nil
        }
    }
}

private final class SettingsController: NSObject, NSWindowDelegate {
    let store: SettingsStore
    var window: NSWindow?
    init(backend: BCSettingsBackend) { store = SettingsStore(backend) }
    func show(page: Int) {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 876, height: 650),
                styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.minSize = NSSize(width: 640, height: 440)
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                w.standardWindowButton(button)?.isHidden = true
            }
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView: SettingsView(store: store))
            w.center()
            w.setFrameAutosaveName("BongoCat.SwiftUI.Settings")
            window = w
        }
        store.page = min(3, max(0, page))
        store.refresh()
        window?.title = store.t("native.preferencesWindowTitle", "BongoCat – Settings")
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { store.action("close"); return false }
    func windowDidResignKey(_ notification: Notification) { store.stopRecording() }
    func hide() {
        store.stopRecording()
        store.invalidateCovers()
        if let sheet = window?.attachedSheet { window?.endSheet(sheet) }
        window?.orderOut(nil)
    }
}

private func controller(_ pointer: UnsafeMutableRawPointer) -> SettingsController {
    Unmanaged<SettingsController>.fromOpaque(pointer).takeUnretainedValue()
}
@_cdecl("bc_settings_create") func createSettings(_ backend: UnsafeMutableRawPointer) -> UnsafeMutableRawPointer {
    let object = Unmanaged<BCSettingsBackend>.fromOpaque(backend).takeUnretainedValue()
    return Unmanaged.passRetained(SettingsController(backend: object)).toOpaque()
}
@_cdecl("bc_settings_show") func showSettings(_ p: UnsafeMutableRawPointer, _ page: Int32) { controller(p).show(page: Int(page)) }
@_cdecl("bc_settings_hide") func hideSettings(_ p: UnsafeMutableRawPointer) { controller(p).hide() }
@_cdecl("bc_settings_refresh") func refreshSettings(_ p: UnsafeMutableRawPointer) { controller(p).store.refresh() }
@_cdecl("bc_settings_progress") func progressSettings(_ p: UnsafeMutableRawPointer, _ model: UnsafePointer<CChar>, _ value: Float) {
    let settings = controller(p)
    if value < 1 {
        settings.store.loadOutline = (String(cString: model), CGFloat(value))
        settings.window?.displayIfNeeded()
        CATransaction.flush()
    } else if settings.store.loadOutline != nil {
        settings.store.loadOutline = nil
    }
}
@_cdecl("bc_settings_invalidate_cover") func invalidateCover(_ p: UnsafeMutableRawPointer, _ path: UnsafePointer<CChar>?) {
    controller(p).store.invalidateCovers(path.map { String(cString: $0) })
}
@_cdecl("bc_settings_notice") func noticeSettings(_ p: UnsafeMutableRawPointer, _ message: UnsafePointer<CChar>) {
    controller(p).store.notify(String(cString: message))
}
@_cdecl("bc_settings_release") func releaseSettings(_ p: UnsafeMutableRawPointer) {
    let object = Unmanaged<SettingsController>.fromOpaque(p).takeRetainedValue()
    object.hide()
    object.window?.delegate = nil
    object.window?.close()
    object.store.backend.context = nil
}
