import SwiftUI

struct SettingSection: View {
    let title: String
    let icon: String
    var body: some View {
        HStack(spacing: 9) {
            Capsule().fill(petPink).frame(width: 4, height: 19)
            Image(systemName: icon)
            Text(title)
        }.foregroundColor(petBlue).font(.system(size: 19))
            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
    }
}

struct PreferenceRows: View {
    @ObservedObject var store: SettingsStore
    @State private var help = false
    private let cat = "pages.preference.cat."
    private let general = "pages.preference.general."
    private func label(_ name: String, _ fallback: String) -> String { store.t(cat + "labels." + name, fallback) }
    private func tip(_ name: String, _ fallback: String) -> String { store.t(cat + "hints." + name, fallback) }
    private func highlighted(_ source: String) -> Text {
        var result = Text("")
        var rest = source[...]
        while let start = rest.firstIndex(of: "["), let end = rest[start...].firstIndex(of: "]") {
            result = result + Text(String(rest[..<start])).foregroundColor(.secondary)
                + Text(String(rest[rest.index(after: start)..<end])).foregroundColor(petPink)
            rest = rest[rest.index(after: end)...]
        }
        return result + Text(String(rest)).foregroundColor(.secondary)
    }
    private func row<C: View>(_ icon: String, _ title: String, hint: String = "",
                               @ViewBuilder controls: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundColor(petBlue).frame(width: 20)
                Text(title).font(.system(size: 19))
                Spacer(minLength: 4)
                controls()
            }
            if !hint.isEmpty { highlighted(hint).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true) }
        }.padding(.leading, 17).padding(.trailing, 14).padding(.vertical, 12).frame(minHeight: hint.isEmpty ? 69 : 86, alignment: .leading)
    }
    private func toggle(_ key: String, label: String) -> some View {
        Toggle(label, isOn: Binding(get: { store.flag(key) }, set: { store.set(key, $0 ? 1 : 0) }))
            .labelsHidden().toggleStyle(PetSwitch()).accessibilityLabel(label)
    }
    private func stepper(_ key: String, _ range: ClosedRange<Double>, _ step: Double, defaultValue: Double) -> some View {
        let value = store.number(key)
        let adjust: (Int) -> Void = { direction in
            let next = (store.number(key) / step).rounded() * step + Double(direction) * step
            store.set(key, min(range.upperBound, max(range.lowerBound, next)))
        }
        return HStack(spacing: 5) {
            RepeatButton(title: "−") { adjust(-1) }.frame(width: 19)
            NumberLabel(text: String(format: step < 1 ? "%.1f" : "%.0f", value),
                        step: adjust, reset: { store.set(key, defaultValue) }).frame(width: 40)
            RepeatButton(title: "+") { adjust(1) }.frame(width: 19)
        }.padding(.horizontal, 7)
            .frame(height: 34).background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.14)))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            SettingSection(title: label("windowSettings", "Window"), icon: "macwindow")
            windowRows
            modelRows
            generalRows
        }.padding(.horizontal, 24).padding(.bottom, 22)
    }
    @ViewBuilder private var windowRows: some View {
        let pass = store.t("composables.useAppMenu.labels.passThrough", "Pass Through")
        let top = store.t("composables.useAppMenu.labels.alwaysOnTop", "Always on Top")
        row("rectangle.portrait.and.arrow.right", pass, hint: tip("passThrough", "You can also turn this off from the tray menu")) { toggle("pass", label: pass) }
        row("arrow.up.to.line", top) { toggle("top", label: top) }
        let hover = label("hideOnHover", "Hide on hover") + " (" + label("secondsUnit", "s") + ")"
        row("eye", hover, hint: tip("hoverRequires", "Requires both [Pass Through] and [Always on Top].")) {
            Group {
                stepper("delay", 0...60, 0.1, defaultValue: 0)
                toggle("hover", label: hover)
            }.disabled(!store.flag("hoverAvailable"))
             .opacity(store.flag("hoverAvailable") ? 1 : 0.45)
        }
        VStack(alignment: .leading, spacing: 0) {
            row("square.inset.filled", label("obsBackground", "Solid background")) {
                if store.flag("solid") {
                    ForEach(0..<4) { i in
                        Button(action: { store.set("color", Double(i)) }) {
                            Circle().fill([Color.green, .blue, .red, Color(red: 1, green: 0, blue: 1)][i]).frame(width: 16, height: 16)
                                .overlay(Circle().stroke(store.number("color") == Double(i) ? Color.primary : .clear))
                        }.buttonStyle(PlainButtonStyle())
                    }
                }
                toggle("solid", label: label("obsBackground", "Solid background"))
            }
            Button(tip("obsBackground", "Window capture is black?")) { help = true }
                .buttonStyle(PlainButtonStyle()).foregroundColor(petBlue).padding(.leading, 17).padding(.bottom, 10)
                .alert(isPresented: $help) { Alert(title: Text(label("obsBackground","Solid background")), message: Text(tip("obsBackgroundHelp","Use chroma key for solid-background capture."))) }
        }
        row("arrow.up.right.and.arrow.down.left", label("windowSize", "Window size"), hint: tip("windowSizeMac","[Scroll] to resize, or [right-drag] horizontally")) {
            stepper("scale", 10...500, 1, defaultValue: 100)
            Button(label("resetPosition", "Reset")) { store.set("scale", 100) }.buttonStyle(BlueButton())
        }
        row("square", label("windowCorners", "Window corners") + " (%)") {
            stepper("radius", 0...50, 1, defaultValue: 2); toggle("round", label: label("windowCorners","Window corners"))
        }
        row("circle.lefthalf.fill", label("opacity", "Opacity"), hint: store.t("composables.useAppMenu.labels.wheelOpacityHint","Ctrl+Wheel: opacity")) {
            OpacitySlider(value: store.number("opacity"), label: label("opacity", "Opacity"), change: store.setOpacity)
                .frame(width: 140)
            NumberLabel(text: "\(Int(store.number("opacity").rounded()))%", compact: true,
                        step: { store.setOpacity(store.number("opacity") + Double($0)) },
                        reset: { store.setOpacity(100) }).frame(width: 46)
        }
        row("rectangle.inset.filled", label("keepInScreen","Keep on Screen")) { toggle("keep", label: label("keepInScreen","Keep on Screen")) }
        row("shuffle", label("randomExpression","Random expression")) {
            if store.flag("random") { stepper("interval",1...3600,1, defaultValue: 5) }
            toggle("random", label: label("randomExpression","Random expression"))
        }
    }
    @ViewBuilder private var modelRows: some View {
        SettingSection(title: label("modelSettings", "Model"), icon: "wand.and.stars")
        ForEach([["mirror","mirrorMode","Mirror mode","arrow.left.and.right"],["mouseMirror","mouseMirror","Mirror pointer","cursorarrow"],
                 ["center","mouseCentered","Center pointer on pet","scope"],["ignore","ignoreMouse","Ignore mouse","cursorarrow.slash"]], id: \.self) { entry in
            row(entry[3], label(entry[1],entry[2])) { toggle(entry[0], label: label(entry[1],entry[2])) }
        }
        row("speedometer", label("maxFPS","Maximum frame rate")) { stepper("fps",1...240,1, defaultValue: 60) }
    }
    @ViewBuilder private var generalRows: some View {
        SettingSection(title: store.t(general + "labels.appSettings","Application"), icon: "app")
        row("power", store.t(general + "labels.launchOnStartup","Launch on Startup")) { toggle("auto", label: store.t(general + "labels.launchOnStartup","Launch on Startup")) }
        SettingSection(title: store.t(general + "labels.appearanceSettings","Appearance"), icon: "paintpalette")
        row("globe", store.t(general + "labels.language","Language")) {
            Picker("", selection: Binding(get: { Int(store.number("language")) }, set: { store.set("language",Double($0)) })) {
                ForEach([1, 2, 0, 3, 4, 5, 6, 7, 8, 9], id: \.self) { i in
                    Text(["English","简体中文","繁體中文","Français","Deutsch","日本語","한국어","Português","Русский","Español"][i]).tag(i)
                }
            }.labelsHidden().frame(width: 140)
        }
        row("circle.lefthalf.fill",store.t(general + "labels.themeMode","Theme")) {
            Picker("", selection: Binding(get: { Int(store.number("theme")) }, set: { store.set("theme",Double($0)) })) {
                ForEach(Array(["auto","lightMode","darkMode"].enumerated()), id: \.offset) { Text(store.t(general + "options." + $0.element, $0.element)).tag($0.offset) }
            }.labelsHidden().pickerStyle(SegmentedPickerStyle()).frame(maxWidth: 210)
        }
    }
}
private struct OpacitySlider: NSViewRepresentable {
    let value: Double
    let label: String
    let change: (Double) -> Void

    final class Control: NSSlider {
        var change: ((Double) -> Void)?
        private(set) var tracking = false

        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            tracking = true
            super.mouseDown(with: event)
            tracking = false
            doubleValue = doubleValue.rounded()
        }

        override func scrollWheel(with event: NSEvent) {
            guard event.scrollingDeltaY != 0 else { return }
            doubleValue = min(maxValue, max(minValue, doubleValue.rounded() + (event.scrollingDeltaY > 0 ? 1 : -1)))
            changed()
        }

        @objc func changed() { change?(doubleValue) }
    }

    func makeNSView(context: Context) -> Control {
        let slider = Control()
        slider.minValue = 10
        slider.maxValue = 100
        slider.numberOfTickMarks = 0
        slider.isContinuous = true
        slider.target = slider
        slider.action = #selector(Control.changed)
        return slider
    }

    func updateNSView(_ slider: Control, context: Context) {
        slider.change = change
        slider.setAccessibilityLabel(label)
        if !slider.tracking && slider.doubleValue != value { slider.doubleValue = value }
    }
}

struct PetSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(action: { configuration.isOn.toggle() }) {
            Capsule().fill(configuration.isOn ? petBlue : Color.secondary.opacity(0.10))
                .frame(width: 46, height: 25)
                .overlay(Circle().fill(Color.white).padding(3).shadow(radius: 1.5)
                    .frame(width: 25).frame(maxWidth: .infinity, alignment: configuration.isOn ? .trailing : .leading))
        }.buttonStyle(PlainButtonStyle())
    }
}
struct BlueButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 15).padding(.vertical, 5).foregroundColor(.white)
            .background(RoundedRectangle(cornerRadius: 9).fill(petBlue.opacity(configuration.isPressed ? 0.75 : 1)))
    }
}
