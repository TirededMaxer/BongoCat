import AppKit
import SwiftUI

let petBlue = Color(red: 0.32, green: 0.69, blue: 1)
let petPink = Color(red: 0.97, green: 0.49, blue: 0.67)
let forkURL = URL(string: "https://github.com/TirededMaxer/BongoCat")!
let websiteURL = URL(string: "https://bongocat.pet")!

struct AtlasIcon: View {
    let store: SettingsStore
    let index: Int
    var size: CGFloat = 20
    var body: some View {
        if store.icons.indices.contains(index) {
            Image(nsImage: store.icons[index]).renderingMode(.template).resizable()
                .aspectRatio(contentMode: .fit).frame(width: size, height: size)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @State private var showNotices = false
    @Environment(\.colorScheme) private var systemScheme
    private let icons = [0, 2, 3, 4]
    private let keys = ["cat", "model", "shortcut", "about"]
    private let names = ["Preferences", "Models", "Shortcuts", "About"]
    private func title(_ i: Int) -> String { store.t("pages.preference." + keys[i] + ".title", names[i]) }
    private var scheme: ColorScheme { store.number("theme") == 0 ? systemScheme : store.number("theme") == 2 ? .dark : .light }
    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    AtlasIcon(store: store, index: icons[store.page])
                    Text(title(store.page)).font(.system(size: 20))
                    Spacer()
                    Button(action: { showNotices.toggle(); store.unread = false }) {
                        Image(systemName: "bell").foregroundColor(petPink)
                    }.popover(isPresented: $showNotices) {
                        ScrollView {
                            if store.notices.isEmpty { Text(store.t("native.noNotifications","No notifications")).foregroundColor(.secondary) }
                            else { ForEach(store.notices.indices, id: \.self) { Text(store.notices[$0]).padding(6) } }
                        }.padding().frame(width: 290, height: 160)
                    }
                    Button(action: { store.action("close") }) { Image(systemName: "xmark").foregroundColor(.secondary) }
                        .keyboardShortcut("w", modifiers: .command)
                }.buttonStyle(PlainButtonStyle()).font(.system(size: 17)).foregroundColor(petBlue)
                    .padding(.horizontal, 22).frame(height: 62)
                ScrollView {
                    switch store.page {
                    case 0: PreferenceRows(store: store)
                    case 1: ModelsView(store: store)
                    case 2: ShortcutsView(store: store)
                    default: about
                    }
                }.id(store.page)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(scheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.14) : Color(red: 0.983, green: 0.988, blue: 0.993))
        }.environment(\.colorScheme, scheme).accentColor(petBlue).ignoresSafeArea()
    }
    private var sidebar: some View {
        VStack(spacing: 0) {
            Button(action: { NSWorkspace.shared.open(forkURL) }) {
                VStack(spacing: 1) {
                    logo(78)
                    Text("BongoCat").font(.system(size: 28)).foregroundColor(petPink)
                }.padding(.top, 16)
            }.buttonStyle(PlainButtonStyle())
            Spacer(minLength: 12)
            ForEach(0..<4) { i in
                Button(action: {
                    store.stopRecording()
                    store.page = i
                    store.action("page", "", String(i))
                }) {
                    VStack(spacing: 8) {
                        AtlasIcon(store: store, index: icons[i])
                            .overlay(Group { if i == 3 && store.unread { Circle().fill(Color.red).frame(width: 7, height: 7).offset(x: 47, y: -6) } })
                        Text(title(i)).font(.system(size: 17))
                    }.frame(maxWidth: .infinity).frame(height: 66)
                        .foregroundColor(i == store.page ? .white : .secondary)
                        .background(RoundedRectangle(cornerRadius: 9).fill(i == store.page ? petPink : .clear))
                        .shadow(color: i == store.page ? petPink.opacity(0.25) : .clear, radius: 8, y: 3)
                }.buttonStyle(PlainButtonStyle()).padding(.horizontal, 11)
                if i != 3 { Spacer(minLength: 8) }
            }
            Spacer().frame(height: 22)
        }.frame(width: 150).background(
            LinearGradient(gradient: Gradient(colors: [petBlue.opacity(0.19), .clear, .clear]), startPoint: .topLeading, endPoint: .bottom)
                .background(scheme == .dark ? Color(NSColor.windowBackgroundColor) : .white))
    }
    private func logo(_ side: CGFloat) -> some View {
        Group { if let image = store.logo { Image(nsImage: image).resizable().scaledToFit() } }
            .frame(width: side, height: side).shadow(color: petPink.opacity(0.22), radius: 15)
    }
    private var about: some View {
        VStack(spacing: 3) {
            Button(action: { NSWorkspace.shared.open(websiteURL) }) { logo(166) }.buttonStyle(PlainButtonStyle())
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("BongoCat").font(.system(size: 36))
                Text(store.t("native.support.by", "by ").trimmingCharacters(in: .whitespaces)).foregroundColor(.secondary)
                Link("vladelaina", destination: URL(string: "https://github.com/vladelaina/BongoCat")!)
            }.font(.system(size: 17))
            Link(store.t("native.support.website", "Website: bongocat.pet"), destination: websiteURL)
                .foregroundColor(petPink).font(.system(size: 18))
        }.padding(.top, 10).frame(maxWidth: .infinity)
    }
}
