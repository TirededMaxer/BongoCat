import AppKit
import SwiftUI

struct RepeatButton: NSViewRepresentable {
    let title: String
    let action: () -> Void

    final class Button: NSButton {
        var change: (() -> Void)?
        @objc func pressed() { change?() }
    }

    func makeNSView(context: Context) -> Button {
        let button = Button(title: title, target: nil, action: nil)
        button.target = button
        button.action = #selector(Button.pressed)
        button.isBordered = false
        button.font = .systemFont(ofSize: 19)
        button.isContinuous = true
        button.setPeriodicDelay(0.36, interval: 0.06)
        return button
    }

    func updateNSView(_ button: Button, context: Context) {
        button.change = action
        button.isEnabled = context.environment.isEnabled
    }
}

struct NumberLabel: NSViewRepresentable {
    let text: String
    var compact = false
    let step: (Int) -> Void
    let reset: () -> Void

    final class Label: NSTextField {
        var step: ((Int) -> Void)?
        var reset: (() -> Void)?
        override var mouseDownCanMoveWindow: Bool { false }

        override func scrollWheel(with event: NSEvent) {
            guard isEnabled, event.scrollingDeltaY != 0 else { super.scrollWheel(with: event); return }
            step?(event.scrollingDeltaY > 0 ? 1 : -1)
        }

        override func mouseDown(with event: NSEvent) {
            if isEnabled && event.clickCount == 2 { reset?() }
        }
    }

    func makeNSView(context: Context) -> Label {
        let label = Label(labelWithString: text)
        label.font = compact ? .systemFont(ofSize: 13) : .monospacedDigitSystemFont(ofSize: 18, weight: .regular)
        label.alignment = compact ? .right : .center
        return label
    }

    func updateNSView(_ label: Label, context: Context) {
        label.stringValue = text
        label.step = step
        label.reset = reset
        label.isEnabled = context.environment.isEnabled
    }
}

struct RenameField: NSViewRepresentable {
    let initial: String
    let finish: (String?) -> Void

    final class Field: NSTextField, NSTextFieldDelegate {
        var done: ((String?) -> Void)?
        var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { removeMonitor(); return }
            DispatchQueue.main.async { [weak self] in
                guard let self = self, let window = self.window, self.done != nil else { return }
                window.makeFirstResponder(self)
                self.currentEditor()?.selectAll(nil)
                self.removeMonitor()
                self.monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                    if let field = self, event.window !== field.window ||
                        !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) {
                        field.end(field.currentEditor()?.string ?? field.stringValue)
                    }
                    return event
                }
            }
        }

        func removeMonitor() {
            if let monitor = monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        func end(_ result: String?) {
            let callback = done
            done = nil
            removeMonitor()
            callback?(result)
        }

        func controlTextDidEndEditing(_ note: Notification) { end(stringValue) }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) { end(nil); return true }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) { end(textView.string); return true }
            return false
        }
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.stringValue = initial
        field.done = finish
        field.delegate = field
        return field
    }

    func updateNSView(_ field: Field, context: Context) {}
    static func dismantleNSView(_ field: Field, coordinator: ()) { field.removeMonitor() }
}
