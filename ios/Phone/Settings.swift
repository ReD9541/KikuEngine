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
private let GROUPS = [("Account", "account", "Username • Server"), ("Content and display", "note", "Theme • Content filters • Lyrics"), ("Privacy and social", "lock", "Private session • History"), ("Playback", "volume", "Crossfade • Gapless • Autoplay"),
    ("Apps and devices", "cast", "Stream sharing • Remote control"), ("Data-saving and offline", "download", "Data saver • Downloads"), ("Media quality", "bars", "Streaming bitrate: Wi-Fi and mobile"), ("About", "info", "Version • Data sources")]
/// Every setting with the page it is on, for the search. The last part holds other words people look for.
private let ALL = [("Library", "Account", "songs albums artists count"), ("Rescan library", "Account", "scan server refresh"), ("Server addresses", "Account", "server url home out"), ("Log out", "Account", "sign out"),
    ("Theme", "Content and display", "look colour haruki contract neutral dark light day night brightness"), ("Explicit content", "Content and display", "clean swearing lyrics"), ("Exclude Asian-language songs", "Content and display", "japanese korean chinese language"), ("Default tab", "Content and display", "start page open"), ("Full-bleed album artwork", "Content and display", "cover art player picture"), ("Lyrics preview in player", "Content and display", "words"), ("Keep screen awake on lyrics", "Content and display", "awake words"),
    ("Private session", "Privacy and social", "listening history hidden"), ("Clear recently opened", "Privacy and social", "history"),
    ("Crossfade", "Playback", "overlap fade"), ("Gapless playback", "Playback", "albums"), ("Volume normalisation", "Playback", "even loud quiet level"), ("Autoplay", "Playback", "similar songs endless"),
    ("Device name", "Apps and devices", "device"), ("Share stream", "Apps and devices", "sync together separate own different music"), ("Allow remote control", "Apps and devices", "remote control connect"),
    ("Data saver", "Data-saving and offline", "mobile cellular"), ("Download over Wi-Fi only", "Data-saving and offline", "cellular mobile offline"), ("Download liked songs", "Data-saving and offline", "liked offline"), ("Downloads", "Data-saving and offline", "storage space remove offline"), ("Cached pages and artwork", "Data-saving and offline", "cache storage space clear"),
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
    var body: some View { let find = text.trimmingCharacters(in: .whitespaces).lowercased(), hits = find.isEmpty ? [] : (ALL + new().map { ($0.0.name, $0.1, "") }).filter { !(ui.wide && $0.0 == "Full-bleed album artwork") }.filter { $0.0.lowercased().contains(find) || $0.1.lowercased().contains(find) || $0.2.contains(find) }
        VStack(spacing: 0) { Head(title: "Search settings"); SearchBox(text: $text, hint: "Search by name or keyword", focus: true).padding(.horizontal, 16).padding(.vertical, 8)
            Scroll { if !find.isEmpty, hits.isEmpty { Notice(text: "No setting matches “\(text.trimmingCharacters(in: .whitespaces))”.") }; ForEach(hits, id: \.0) { name, page, _ in Opt(name, page) { ui.push("Set", Item(id: page, name: page, type: "Set")) } } } } } }

struct SettingsPage: View { let name: String; let ui = Ui.shared, down = Downloads.shared; @Bindable var s = Store.shared; @Bindable var own = Prefs.shared
    @State private var asking = ""; @State private var held: Int?; @State private var counts: String?; @State private var owner = false
    private func ask(_ k: String) -> Binding<Bool> { Binding { asking == k } set: { if !$0, asking == k { asking = "" } } }
    private func fact(_ t: String, _ sub: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(t).font(.k(16, .medium)); Text(sub).font(.k(13)).foregroundStyle(L.sub) }.padding(.horizontal, 16).padding(.vertical, 8) }
    @ViewBuilder private var account: some View {
        fact("Username", s.userName)
        fact("Library", counts ?? "Counting…").task(id: s.online) { counts = (try? await Api.counts()).map { "\($0.songs.formatted()) songs · \($0.albums.formatted()) albums · \($0.artists.formatted()) artists" } ?? "Can't reach your server"; owner = (try? await Api.owner()) ?? false }
        H2(text: "Server", top: 18, size: 17)
        if owner { Opt("Rescan library", "Scans the server's media folders for new files") { ui.run("Library scan started. New songs appear as they are indexed.") { try await Api.rescan() } } }
        Opt("Server addresses", s.online ?? "Can't reach your server") { ui.push("Addresses") }
        Pill(text: "Log out", kind: "line") { leave() }.frame(maxWidth: .infinity).padding(.vertical, 24)
    }
    @ViewBuilder private var display: some View {
        Opt("Theme", L.name) { ui.push("Looks") }
        Opt("Default tab", tab(own.startTab)) { pick("Default tab", own.startTab, ["Home", "Search", "Library"], tab) { own.startTab = $0 } }
        if !ui.wide { SwitchRow(title: "Full-bleed album artwork", sub: "Extends the cover to the screen edges in the player, takes the player's colours from it and, on iOS 26 or later, fills the Lock Screen. Off shows the framed cover in your theme", on: $own.fullArt) }
        Setting("explicit"); Setting("asian")
        H2(text: "Lyrics", top: 18, size: 17)
        SwitchRow(title: "Lyrics preview in player", sub: "Shows a lyrics card below the playback controls", on: $own.lyrics)
        SwitchRow(title: "Keep screen awake on lyrics", sub: "Disables auto-lock while the lyrics page is open", on: $own.awake)
    }
    @ViewBuilder private var playback: some View {
        Setting("crossfade") { $0 == 0 ? $1 : "Track overlap: \($1)" }; Setting("gapless"); Setting("level"); Setting("endless")
        Text("Synced across your devices. The most recent change takes precedence.").font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 16).padding(.vertical, 10)
    }
    @ViewBuilder private var offline: some View {
        Setting("saver", "Data saver", "On metered networks, caps streaming at 96 kbps and loads smaller artwork")
        H2(text: "Downloads", top: 18, size: 17)
        Setting("wifiOnly", "Download over Wi-Fi only", "Downloads always use original quality"); Setting("likedOffline")
        H2(text: "Storage on this \(ME)", top: 18, size: 17)
        Opt("Downloads", down.songs.isEmpty ? "Nothing downloaded" : "\(tally(down.songs.count)) · \(size(down.bytes))") { if down.songs.isEmpty, down.waiting.isEmpty { ui.say("Nothing is downloaded yet.") } else { asking = "downloads" } }
        Opt("Cached pages and artwork", held.map { "\(size($0)) cached for faster loading" } ?? "Calculating…") { asking = "pages" }.task(id: asking) { held = await Pages.bytes() }
    }
    @ViewBuilder private var quality: some View {
        Setting("quality", "Wi-Fi streaming quality") { v, _ in rate(v) }
        Opt("Mobile data quality", s.saver ? rate(s.awayKbps) + ", capped at 96 kbps by data saver" : rate(s.awayKbps)) { pick("Mobile data quality", s.awayKbps, RATES, rate) { s.awayKbps = $0 } }
        Text("Changes apply from the next track. Downloads always use original quality. Wi-Fi quality syncs across your devices; mobile data quality and data saver apply to this \(ME) only.").font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 16).padding(.vertical, 10)
    }
    var body: some View { Scroll {
        Head(title: name).padding(.bottom, 8)
        switch name {
        case "Account": account
        case "Content and display": display
        case "Privacy and social":
            Setting("quiet")
            Opt("Clear recently opened", s.recents.isEmpty ? "Nothing to clear" : "\(s.recents.count) entries across Home, Search and Library") { if s.recents.isEmpty { ui.say("There's nothing to clear.") } else { asking = "recents" } }
        case "Playback": playback
        case "Apps and devices":
            Opt("Device name", s.deviceName) { ui.push("Name") }
            Setting("together"); Setting("shared")
        case "Data-saving and offline": offline
        case "Media quality": quality
        default:
            VStack(spacing: 10) { Logo(size: 72); Text("Kiku \(Api.version)").font(.k(16, .bold)); Text("Music engine \(Engine.version)").font(.k(13)).foregroundStyle(L.sub) }.frame(maxWidth: .infinity).padding(.vertical, 20)
            fact("Songs and credits", "Sourced from your Jellyfin server and embedded file tags"); fact("About the artist", "From your server or English Wikipedia (CC BY-SA)")
        }
        ForEach(new().filter { $0.1 == name }.map(\.0)) { Setting($0) }
    }
    .alert("Remove all downloads?", isPresented: ask("downloads")) { Button("Remove", role: .destructive) { s.likedOffline = false; down.clear() }; Button("Keep", role: .cancel) {} } message: { Text(s.likedOffline ? "The files remain on your server. This also disables automatic download of liked songs." : "The files remain on your server.") }
    .alert("Clear saved pages and covers?", isPresented: ask("pages")) { Button("Clear", role: .destructive) { ui.run("Cleared") { await Pages.clear(); held = await Pages.bytes(); ui.version += 1 } }; Button("Keep", role: .cancel) {} } message: { Text("They are fetched from your server again as needed. Downloads are not affected.") }
    .alert("Clear recently opened?", isPresented: ask("recents")) { Button("Clear", role: .destructive) { s.recents = [] }; Button("Keep", role: .cancel) {} } message: { Text("Playlists, likes and play counts are not affected.") } }
}
struct NameView: View { let ui = Ui.shared; @State private var name = Store.shared.deviceName
    var body: some View { Scroll { TopBar(title: "Device name") { ui.back() }; VStack(alignment: .leading, spacing: 22) { Field(label: "Name", value: $name); Text("Identifies this \(ME) in the playback device list on your other devices.").font(.k(13)).foregroundStyle(L.sub)
        Pill(text: "Save", wide: true) { Store.shared.deviceName = String(name.trimmingCharacters(in: .whitespaces).prefix(40)); Connect.shared.redial(); ui.back() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }.padding(24) } } }
#endif
