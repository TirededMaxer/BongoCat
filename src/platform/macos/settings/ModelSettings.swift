import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsModel: Identifiable, Equatable {
    let id: String, name: String, cover: String
    let active: Bool, managed: Bool, preset: Bool
    init?(_ row: [String: Any]) {
        guard let id = row["id"] as? String, let name = row["name"] as? String,
              let cover = row["cover"] as? String else { return nil }
        self.id = id; self.name = name; self.cover = cover
        active = row["active"] as? Bool ?? false
        managed = row["managed"] as? Bool ?? false
        preset = row["preset"] as? Bool ?? false
    }
}
struct SettingsBehavior: Identifiable, Equatable {
    let id: String, name: String, shortcut: String
    let expression: Bool
    init?(_ row: [String: Any]) {
        guard let id = row["id"] as? String, let name = row["name"] as? String else { return nil }
        self.id = id; self.name = name
        shortcut = row["shortcut"] as? String ?? ""
        expression = row["expression"] as? Bool ?? false
    }
}

struct ModelsView: View {
    @ObservedObject var store: SettingsStore
    @State private var behaviorSheet = false
    @State private var deleting: SettingsModel?
    @State private var rename: String?
    private let columns = [GridItem(.adaptive(minimum: 160, maximum: 240), spacing: 14)]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(store.t("native.multiplePets","Display multiple"), isOn: Binding(get: { store.flag("multi") }, set: { store.set("multi",$0 ? 1 : 0) }))
                .toggleStyle(SwitchToggleStyle(tint: petBlue))
            HStack {
                SettingSection(title: store.t("pages.preference.model.title","Models"),icon: "wand.and.stars")
                Link(store.t("pages.preference.model.tooltips.moreModels","More models"),destination: URL(string: "https://bongocat.pet/models")!)
            }
            LazyVGrid(columns: columns, spacing: 14) {
                Button(action: { store.chooseFolders() }) {
                    VStack(spacing: 10) {
                        AtlasIcon(store: store,index: 9,size: 35).foregroundColor(petPink)
                        Text(store.t("pages.preference.model.hints.clickOrDragToImport","Click or drag a model folder"))
                        Text(store.t("pages.preference.model.hints.supportedImportFormats","Mver and Tauri")).font(.caption).foregroundColor(.secondary)
                    }.frame(maxWidth: .infinity).frame(height: 158)
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(petBlue,style: StrokeStyle(lineWidth: 1,dash: [5,4])))
                }.buttonStyle(PlainButtonStyle()).disabled(store.flag("busy"))
                ForEach(store.models.filter { !$0.managed }) { card($0) }
            }
            if store.models.contains(where: { $0.managed }) {
                SettingSection(title: store.t("pages.preference.model.nearbyTitle","Nearby models"),icon: "folder")
                LazyVGrid(columns: columns, spacing: 14) { ForEach(store.models.filter { $0.managed }) { card($0) } }
            }
        }.padding(24).onDrop(of: [UTType.fileURL.identifier], isTargeted: nil) { [store] providers in
            guard !providers.isEmpty, !store.flag("busy") else { return false }
            let group = DispatchGroup()
            var folders = [URL]()
            for provider in providers {
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                    DispatchQueue.main.async { if let url = url { folders.append(url) }; group.leave() }
                }
            }
            group.notify(queue: .main) { [weak store] in
                store?.importFolders(folders.filter(\.isFileURL))
            }
            return true
        }.sheet(isPresented: $behaviorSheet, onDismiss: { store.stopRecording() }) {
            BehaviorsView(store: store, close: { behaviorSheet = false })
        }.alert(item: $deleting) { item in
            Alert(title: Text(store.t("native.delete","Delete") + " " + item.name + "?"), primaryButton: .destructive(Text(store.t("native.delete","Delete"))) { store.action("remove",item.id) },
                  secondaryButton: .cancel(Text(store.t("native.cancel","Cancel"))))
        }
    }
    private func card(_ model: SettingsModel) -> some View {
        let outline = store.loadOutline.flatMap { $0.id == model.id ? $0.progress : nil }
        return VStack(spacing: 5) {
            Button(action: { store.action("select",model.id) }) {
                ZStack {
                    Color.secondary.opacity(0.06)
                    if let image = store.cover(at: model.cover) { Image(nsImage: image).resizable().scaledToFit() }
                }.frame(height: 98)
            }.buttonStyle(PlainButtonStyle())
            if rename == model.id {
                RenameField(initial: model.name) { result in
                    if let result = result { store.action("modelName", model.id, result) }
                    if rename == model.id { rename = nil }
                }.frame(height: 23)
            } else {
                Button(action: { store.stopRecording(); rename = model.id }) {
                    Text(model.name).lineLimit(1).frame(maxWidth: .infinity)
                }.buttonStyle(PlainButtonStyle())
            }
            Divider()
            HStack {
                iconButton(12) {
                    if store.primary == model.id { behaviorSheet = true }
                    else { store.action("select",model.id) }
                }.disabled(store.flag("multi") && store.primary != model.id)
                Divider()
                iconButton(13) { store.action("folder",model.id) }
                if !model.preset && !model.managed {
                    Divider()
                    iconButton(14) { deleting = model }.disabled(store.flag("busy"))
                }
            }.frame(height: 27)
        }.padding(4).overlay(
            ZStack {
                RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.18))
                RoundedRectangle(cornerRadius: 12)
                    .trim(from: 0, to: outline ?? (model.active ? 1 : 0))
                    .stroke(petPink, lineWidth: 2)
            }.allowsHitTesting(false)
        )
    }
    private func iconButton(_ index: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) { AtlasIcon(store: store,index: index,size: 16).frame(maxWidth: .infinity) }.buttonStyle(PlainButtonStyle())
    }
}
struct ShortcutField: View {
    @ObservedObject var store: SettingsStore
    let key: String, value: String
    var behavior = false
    var body: some View {
        HStack {
            Button(action: { store.record(key,behavior: behavior) }) {
                Text(store.recording == key ? store.t("components.shortcut.hints.pressRecordShortcut","Press shortcut") :
                    value.isEmpty ? store.t("components.shortcut.hints.clickRecordShortcut","Click to record shortcut") : value)
                    .lineLimit(1)
            }
            if !value.isEmpty { Button(action: { store.stopRecording(); store.action(behavior ? "behaviorKey" : "shortcut",key,"") }) { Image(systemName: "xmark.circle") } }
        }.buttonStyle(PlainButtonStyle()).padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.09)))
    }
}
struct ShortcutsView: View {
    @ObservedObject var store: SettingsStore
    var body: some View {
        VStack {
            SettingSection(title: store.t("pages.preference.shortcut.title","Shortcuts"),icon: "keyboard")
            ForEach([["cat","toggleCat"],["preferences","preferences"],["pass","passThrough"],["top","alwaysOnTop"],["mirror","mirror"]],id: \.self) { key in
                HStack {
                    Text(store.t("native.shortcut." + key[1],key[1]))
                    Spacer()
                    ShortcutField(store: store,key: key[0],value: store.shortcuts[key[0]] ?? "")
                }.padding(.vertical,9)
            }
        }.padding(24)
    }
}
private struct BehaviorsView: View {
    @ObservedObject var store: SettingsStore
    let close: () -> Void
    @State private var expression = false
    @State private var rename: String?
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(store.t("pages.preference.model.behaviorModal.title","Motions and expressions")).font(.headline)
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }
            }
            Picker("",selection: $expression) {
                Text(store.t("pages.preference.model.behaviorModal.labels.motion","Motions")).tag(false)
                Text(store.t("pages.preference.model.behaviorModal.labels.expression","Expressions")).tag(true)
            }.pickerStyle(SegmentedPickerStyle()).labelsHidden()
            ScrollView {
                ForEach(store.behaviors.filter { $0.expression == expression }) { item in
                    HStack {
                        if rename == item.id {
                            RenameField(initial: item.name) { result in
                                if let result = result { store.action("behaviorName", item.id, result) }
                                if rename == item.id { rename = nil }
                            }.frame(height: 23)
                        } else {
                            Button(item.name) { store.stopRecording(); rename = item.id }
                                .buttonStyle(PlainButtonStyle())
                        }
                        Spacer()
                        ShortcutField(store: store,key: item.id,value: item.shortcut,behavior: true)
                        Button(action: { store.action("play",item.id) }) { Image(systemName: "play.fill") }
                    }.padding(5)
                }
                if store.behaviors.filter({ $0.expression == expression }).isEmpty { Text(store.t("native.noBehaviors","No items available")).foregroundColor(.secondary) }
            }
        }.padding(20).frame(minWidth: 440, minHeight: 330)
    }
}
