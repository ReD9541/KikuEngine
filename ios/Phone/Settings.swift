#if os(iOS)
import KikuMusic
import SwiftUI

private struct Opt: View { let title: String, sub: String; let run: () -> Void
    init(_ t: String, _ s: String, _ f: @escaping () -> Void) { title = t; sub = s; run = f }
    var body: some View { Button(action: run) { HStack(spacing: 16) { VStack(alignment: .leading, spacing: 2) { Text(title).font(.k(16, .medium)); Text(sub).font(.k(13)).foregroundStyle(L.sub).multilineTextAlignment(.leading) }; Spacer(minLength: 0); Ic("chevron", 14).foregroundStyle(L.sub) }.padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 60).contentShape(Rectangle()) }.buttonStyle(.plain) } }
private func rate(_ k: Int) -> String { k == 0 ? "Original quality" : kbps(k) }
/// The engine's settings that have a place of their own here. Any other is new, and goes at the end of the page its group belongs to.
private let PLACED = ["explicit", "asian", "quiet", "crossfade", "gapless", "level", "endless", "together", "shared", "saver", "wifiOnly", "likedOffline", "quality"]
private let HOMES = ["sound": "Playback", "share": "Privacy and social", "devices": "Apps and devices", "downloads": "Data-saving and offline"]
@MainActor private func new() -> [(Option, String)] { options().flatMap { g in g.rows.filter { !PLACED.contains($0.id) }.map { ($0, HOMES[g.id] ?? "Content and display") } } }
/// A setting of the engine, in its words or in Kiku's.
private struct Setting: View { let option: Option?; var title: String?; var sub: String?; var says: (Int, String) -> String = { $1 }
    init(_ o: Option) { option = o }
    init(_ id: String, _ title: String? = nil, _ sub: String? = nil, says: @escaping (Int, String) -> String = { $1 }) { option = options().lazy.flatMap(\.rows).first { $0.id == id }; self.title = title; self.sub = sub; self.says = says }
    var body: some View { if let option { let name = title ?? option.name; switch option.kind {
        case .toggle(let on, let set): SwitchRow(title: name, sub: sub ?? option.about ?? "", on: Binding { on } set: { v in set(v) })
        case .pick(let now, let all, let set): Opt(name, says(now, all.first { $0.0 == now }?.1 ?? "")) { pick(name, now, all.map(\.0), { v in says(v, all.first { $0.0 == v }?.1 ?? "") }, { v in set(v) }) } } } } }
private func tab(_ t: String) -> String { t }
@MainActor private func pick<T: Equatable>(_ title: String, _ now: T, _ of: [T], _ name: (T) -> String, _ set: @escaping (T) -> Void) { Ui.shared.sheet = Sheet(kind: "Pick", title: title, options: of.map { v in Choice(id: name(v), on: v == now) { set(v) } }) }

/// The groups of settings, each with its own page.
private let GROUPS = [("Account", "account", "Username • Your server"), ("Content and display", "note", "Look • Asian songs • Lyrics"), ("Privacy and social", "lock", "Private session • Recently opened"), ("Playback", "volume", "Gapless playback • Autoplay"),
    ("Apps and devices", "cast", "Share stream • Remote control"), ("Data-saving and offline", "download", "Data saver • Downloads on Wi-Fi only"), ("Media quality", "bars", "Wi-Fi streaming quality • Mobile data quality"), ("About", "info", "Version • Sources")]
/// Every setting with the page it is on, for the search. The last part holds other words people look for.
private let ALL = [("Your library", "Account", "songs albums artists count"), ("Look for new music", "Account", "scan server refresh"), ("Addresses", "Account", "server url home out"), ("Log out", "Account", "sign out"),
    ("Look", "Content and display", "theme colour haruki contract neutral dark light day night brightness"), ("Explicit songs", "Content and display", "clean swearing lyrics"), ("Exclude Asian songs", "Content and display", "japanese korean chinese language"), ("Open Kiku on", "Content and display", "start page tab"), ("Show lyrics on the player", "Content and display", "words"), ("Keep the screen on for lyrics", "Content and display", "awake words"),
    ("Private session", "Privacy and social", "listening history hidden"), ("Clear recently opened", "Privacy and social", "history"),
    ("Crossfade", "Playback", "overlap fade"), ("Gapless playback", "Playback", "albums"), ("Normalise volume", "Playback", "even loud quiet level"), ("Autoplay", "Playback", "similar songs endless"),
    ("This \(ME)'s name", "Apps and devices", "device"), ("Share stream", "Apps and devices", "sync together separate own different music"), ("Let other devices play here", "Apps and devices", "remote control connect"),
    ("Data saver", "Data-saving and offline", "mobile cellular"), ("Download on Wi-Fi only", "Data-saving and offline", "cellular mobile offline"), ("Download songs you like", "Data-saving and offline", "liked offline"), ("Downloads", "Data-saving and offline", "storage space remove offline"), ("Saved pages and covers", "Data-saving and offline", "cache storage space clear"),
    ("Wi-Fi streaming quality", "Media quality", "kbps bitrate sound"), ("Mobile data quality", "Media quality", "kbps bitrate sound cellular"), ("Version", "About", "kiku")]

/// The bar on top of a settings page, with round buttons.
private struct Head: View { let title: String; var find = false; let ui = Ui.shared
    var body: some View { ZStack { Text(title).font(.k(17, .bold)).lineLimit(1).padding(.horizontal, 64).accessibilityAddTraits(.isHeader); HStack { BackBtn { ui.back() }; Spacer(); if find { BackBtn(icon: "search", label: "Search settings") { ui.push("Find") }.padding(.trailing, 8) } } }.frame(height: 52) } }
/// One of the two switches on top, for what is changed most often.
private struct Tile: View { let icon: String, name: String; @Binding var on: Bool
    var body: some View { Button { on.toggle() } label: { VStack(spacing: 2) { Ic(icon, 22).foregroundStyle(on ? L.accent : L.text).padding(.bottom, 4); Text(name).font(.k(14, .medium)); Text(on ? "On" : "Off").font(.k(13)).foregroundStyle(on ? L.accent : L.sub) }.padding(.horizontal, 8).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 92).panel(L.high).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(on ? "On" : "Off").accessibilityAddTraits([.isButton, .isToggle]).accessibilityAction { on.toggle() } } }
@MainActor private func leave() { let ui = Ui.shared; ui.run { Playback.shared.clear(); await Api.logout(); ui.reset(); Store.shared.signOut(); await Pages.clear() } }

struct SettingsView: View { let ui = Ui.shared; @Bindable var s = Store.shared
    var body: some View { Scroll {
        Head(title: "Settings", find: true)
        HStack(spacing: 8) { Tile(icon: "saver", name: "Data saver", on: $s.saver); Tile(icon: "hidden", name: "Private session", on: Binding { s.quiet } set: { Playback.shared.quiet($0) }) }.padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 8)
        HStack(spacing: 14) { Avatar(size: 44); Two(title: s.userName, sub: s.online ?? "Can't reach your server") }.padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 12)
        ForEach(GROUPS, id: \.0) { name, icon, about in Button { ui.push("Set", Item(id: name, name: name, type: "Set")) } label: { HStack(spacing: 12) { Ic(icon, 21).frame(width: 27); VStack(alignment: .leading, spacing: 2) { Text(name).font(.k(16, .medium)); Text(about).font(.k(13)).foregroundStyle(L.sub).lineLimit(1) }; Spacer(minLength: 0); Ic("chevron", 14).foregroundStyle(L.sub) }.padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 7).frame(minHeight: 56).contentShape(Rectangle()) }.buttonStyle(.plain) }
        Pill(text: "Log out", kind: L.light ? "accent" : "solid") { leave() }.frame(maxWidth: .infinity).padding(.top, 22).padding(.bottom, 12)
    } }
}
/// Looks through the names of all settings.
struct SettingsFind: View { let ui = Ui.shared; @State private var text = ""
    var body: some View { let find = text.trimmingCharacters(in: .whitespaces).lowercased(), hits = find.isEmpty ? [] : (ALL + new().map { ($0.0.name, $0.1, "") }).filter { $0.0.lowercased().contains(find) || $0.1.lowercased().contains(find) || $0.2.contains(find) }
        VStack(spacing: 0) { Head(title: "Search settings"); SearchBox(text: $text, hint: "What are you looking for?", focus: true).padding(.horizontal, 16).padding(.vertical, 8)
            Scroll { if !find.isEmpty, hits.isEmpty { Notice(text: "No setting matches “\(text.trimmingCharacters(in: .whitespaces))”.") }; ForEach(hits, id: \.0) { name, page, _ in Opt(name, page) { ui.push("Set", Item(id: page, name: page, type: "Set")) } } } } } }

struct SettingsPage: View { let name: String; let ui = Ui.shared, down = Downloads.shared; @Bindable var s = Store.shared; @Bindable var own = Prefs.shared
    @State private var asking = ""; @State private var held: Int?; @State private var counts: String?; @State private var owner = false
    private func ask(_ k: String) -> Binding<Bool> { Binding { asking == k } set: { if !$0, asking == k { asking = "" } } }
    private func fact(_ t: String, _ sub: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(t).font(.k(16, .medium)); Text(sub).font(.k(13)).foregroundStyle(L.sub) }.padding(.horizontal, 16).padding(.vertical, 8) }
    @ViewBuilder private var account: some View {
        fact("Username", s.userName)
        fact("Your library", counts ?? "Counting…").task(id: s.online) { counts = (try? await Api.counts()).map { "\($0.songs.formatted()) songs · \($0.albums.formatted()) albums · \($0.artists.formatted()) artists" } ?? "Can't reach your server"; owner = (try? await Api.owner()) ?? false }
        H2(text: "Your server", top: 18, size: 17)
        if owner { Opt("Look for new music", "Your server checks its folders for songs you've added") { ui.run("Your server is looking. New songs show up as it finds them.") { try await Api.rescan() } } }
        Opt("Addresses", s.online ?? "Can't reach your server") { ui.push("Addresses") }
        Pill(text: "Log out", kind: "line") { leave() }.frame(maxWidth: .infinity).padding(.vertical, 24)
    }
    @ViewBuilder private var display: some View {
        Opt("Look", L.name) { ui.push("Looks") }
        Opt("Open Kiku on", tab(own.startTab)) { pick("Open Kiku on", own.startTab, ["Home", "Search", "Library"], tab) { own.startTab = $0 } }
        Setting("explicit"); Setting("asian")
        H2(text: "Lyrics", top: 18, size: 17)
        SwitchRow(title: "Show lyrics on the player", sub: "You can see them under the controls", on: $own.lyrics)
        SwitchRow(title: "Keep the screen on for lyrics", sub: "While the lyrics page is open", on: $own.awake)
    }
    @ViewBuilder private var playback: some View {
        Setting("crossfade") { $0 == 0 ? $1 : "Songs overlap by \($1)" }; Setting("gapless"); Setting("level"); Setting("endless")
        Text("The same on all your devices. The last change counts.").font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 16).padding(.vertical, 10)
    }
    @ViewBuilder private var offline: some View {
        Setting("saver", "Data saver", "On mobile data, songs play at up to 96 kbps and covers load smaller")
        H2(text: "Downloads", top: 18, size: 17)
        Setting("wifiOnly", "Download on Wi-Fi only", "Downloads are always original quality"); Setting("likedOffline")
        H2(text: "Space on this \(ME)", top: 18, size: 17)
        Opt("Downloads", down.songs.isEmpty ? "Nothing downloaded" : "\(tally(down.songs.count)) · \(size(down.bytes))") { if down.songs.isEmpty, down.waiting.isEmpty { ui.say("Nothing is downloaded yet.") } else { asking = "downloads" } }
        Opt("Saved pages and covers", held.map { "\(size($0)), so pages open without waiting" } ?? "Checking…") { asking = "pages" }.task(id: asking) { held = await Pages.bytes() }
    }
    @ViewBuilder private var quality: some View {
        Setting("quality", "Wi-Fi streaming quality") { v, _ in rate(v) }
        Opt("Mobile data quality", s.saver ? rate(s.awayKbps) + ", held to 96 kbps by data saver" : rate(s.awayKbps)) { pick("Mobile data quality", s.awayKbps, RATES, rate) { s.awayKbps = $0 } }
        Text("A new quality starts with the next song. Downloads are always original quality. Wi-Fi quality is the same on all your devices. Mobile data quality and data saver are only for this \(ME).").font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 16).padding(.vertical, 10)
    }
    var body: some View { Scroll {
        Head(title: name).padding(.bottom, 8)
        switch name {
        case "Account": account
        case "Content and display": display
        case "Privacy and social":
            Setting("quiet")
            Opt("Clear recently opened", s.recents.isEmpty ? "Nothing to clear" : "\(s.recents.count) on Home, Search and Library") { if s.recents.isEmpty { ui.say("There's nothing to clear.") } else { asking = "recents" } }
        case "Playback": playback
        case "Apps and devices":
            Opt("This \(ME)'s name", s.deviceName) { ui.push("Name") }
            Setting("together"); Setting("shared")
        case "Data-saving and offline": offline
        case "Media quality": quality
        default:
            VStack(spacing: 10) { Logo(size: 72); Text("Kiku \(Api.version)").font(.k(16, .bold)); Text("Music engine \(Engine.version)").font(.k(13)).foregroundStyle(L.sub) }.frame(maxWidth: .infinity).padding(.vertical, 20)
            fact("Songs and credits", "From your own Jellyfin server and the tags in your files"); fact("About the artist", "From your server, or from English Wikipedia under CC BY-SA")
        }
        ForEach(new().filter { $0.1 == name }.map(\.0)) { Setting($0) }
    }
    .alert("Remove all downloads?", isPresented: ask("downloads")) { Button("Remove", role: .destructive) { s.likedOffline = false; down.clear() }; Button("Keep", role: .cancel) {} } message: { Text(s.likedOffline ? "The songs stay on your server. This also turns off downloading songs you like." : "The songs stay on your server.") }
    .alert("Clear saved pages and covers?", isPresented: ask("pages")) { Button("Clear", role: .destructive) { ui.run("Cleared") { await Pages.clear(); held = await Pages.bytes(); ui.version += 1 } }; Button("Keep", role: .cancel) {} } message: { Text("They load again from your server as you use Kiku. Your downloads stay.") }
    .alert("Clear recently opened?", isPresented: ask("recents")) { Button("Clear", role: .destructive) { s.recents = [] }; Button("Keep", role: .cancel) {} } message: { Text("Your playlists, likes and play counts stay as they are.") } }
}
struct NameView: View { let ui = Ui.shared; @State private var name = Store.shared.deviceName
    var body: some View { Scroll { TopBar(title: "This \(ME)'s name") { ui.back() }; VStack(alignment: .leading, spacing: 22) { Field(label: "Name", value: $name); Text("Your other devices show this name when they list where music can play.").font(.k(13)).foregroundStyle(L.sub)
        Pill(text: "Save", wide: true) { Store.shared.deviceName = String(name.trimmingCharacters(in: .whitespaces).prefix(40)); Connect.shared.redial(); ui.back() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }.padding(24) } } }
#endif
