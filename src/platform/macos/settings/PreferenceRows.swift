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
    private func stepper(_ key: String, _ range: ClosedRange<Double>, _ step: Double) -> some View {
        let value = store.number(key)
        return HStack(spacing: 6) {
            Button("−") { store.set(key, max(range.lowerBound, value - step)) }
            Text(String(format: step < 1 ? "%.1f" : "%.0f", value)).font(.system(size: 18, design: .monospaced)).frame(minWidth: 33)
            Button("+") { store.set(key, min(range.upperBound, value + step)) }
        }.font(.system(size: 18)).buttonStyle(PlainButtonStyle()).padding(.horizontal, 9)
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
        row("eye", hover, hint: tip("hideOnHover", "Hide after the configured delay when the pointer enters the window.")) {
            stepper("delay", 0...60, 0.1); toggle("hover", label: hover)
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
        row("arrow.up.right.and.arrow.down.left", label("windowSize", "Window size"), hint: tip("windowSize","[Scroll] to resize, or [Shift + right-drag] horizontally")) {
            stepper("scale", 10...500, 1)
            Button(label("resetPosition", "Reset")) { store.action("resetPosition") }.buttonStyle(BlueButton())
        }
        row("square", label("windowCorners", "Window corners") + " (%)") {
            stepper("radius", 0...50, 1); toggle("round", label: label("windowCorners","Window corners"))
        }
        row("circle.lefthalf.fill", label("opacity", "Opacity"), hint: store.t("composables.useAppMenu.labels.wheelOpacityHint","Ctrl+Wheel: opacity")) {
            Slider(value: Binding(get: { store.number("opacity") }, set: { store.set("opacity",$0) }), in: 10...100, step: 1).frame(maxWidth: 140)
            Text("\(Int(store.number("opacity")))%")
        }
        row("rectangle.inset.filled", label("keepInScreen","Keep on Screen")) { toggle("keep", label: label("keepInScreen","Keep on Screen")) }
        row("shuffle", label("randomExpression","Random expression")) {
            stepper("interval",1...3600,1); toggle("random", label: label("randomExpression","Random expression"))
        }
    }
    @ViewBuilder private var modelRows: some View {
        SettingSection(title: label("modelSettings", "Model"), icon: "wand.and.stars")
        ForEach([["mirror","mirrorMode","Mirror mode","arrow.left.and.right"],["mouseMirror","mouseMirror","Mirror pointer","cursorarrow"],
                 ["center","mouseCentered","Center pointer on pet","scope"],["ignore","ignoreMouse","Ignore mouse","cursorarrow.slash"]], id: \.self) { entry in
            row(entry[3], label(entry[1],entry[2])) { toggle(entry[0], label: label(entry[1],entry[2])) }
        }
        row("speedometer", label("maxFPS","Maximum frame rate")) { stepper("fps",1...240,1) }
    }
    @ViewBuilder private var generalRows: some View {
        SettingSection(title: store.t(general + "labels.appSettings","Application"), icon: "app")
        row("power", store.t(general + "labels.launchOnStartup","Launch on Startup")) { toggle("auto", label: store.t(general + "labels.launchOnStartup","Launch on Startup")) }
        SettingSection(title: store.t(general + "labels.appearanceSettings","Appearance"), icon: "paintpalette")
        row("globe", store.t(general + "labels.language","Language")) {
            Picker("", selection: Binding(get: { Int(store.number("language")) }, set: { store.set("language",Double($0)) })) {
                ForEach(Array(["English","简体中文","繁體中文","Français","Deutsch","日本語","한국어","Português","Русский","Español"].enumerated()), id: \.offset) { Text($0.element).tag($0.offset) }
            }.labelsHidden().frame(width: 140)
        }
        row("circle.lefthalf.fill",store.t(general + "labels.themeMode","Theme")) {
            Picker("", selection: Binding(get: { Int(store.number("theme")) }, set: { store.set("theme",Double($0)) })) {
                ForEach(Array(["auto","lightMode","darkMode"].enumerated()), id: \.offset) { Text(store.t(general + "options." + $0.element, $0.element)).tag($0.offset) }
            }.labelsHidden().pickerStyle(SegmentedPickerStyle()).frame(maxWidth: 210)
        }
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
