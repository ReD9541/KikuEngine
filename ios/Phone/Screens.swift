#if os(iOS)
import KikuMusic
import SwiftUI

/// Shows what the phone kept from last time, then the server's own answer, with grey stand-ins before either and a retry when both fail. A new `key` reloads quietly.
struct Load<T, V: View>: View {
    var key: AnyHashable = 0; var wait = 0.0; var words: AnyHashable?; let get: @MainActor (@escaping @MainActor (T) -> Void) async throws -> T; var failure: ((@escaping () -> Void) -> AnyView)?; @ViewBuilder let show: (T) -> V
    @State private var l = Loader<T>(); @State private var tries = 0
    var body: some View {
        Group {
            // A page with its own answer to being offline shows that instead of something old.
            if l.failed, let failure { failure { tries += 1 } } else if let value = l.value { show(value) }
            else if l.failed { Notice(text: "Can't reach your server.", action: "Try again") { Ui.shared.run { _ = await Api.connect(); tries += 1 } } }
            else if T.self == HomeData.self { HomeGhost().padding(.top, 54) } else if T.self == [LyricLine].self { Color.clear.frame(height: 80) } else { Ghosts() }
        }.task(id: [key, AnyHashable(tries)]) { await l.run(wait: wait, words: words, get) }
    }
}
/// A scrolling page that leaves room for the dock.
struct Scroll<V: View>: View { var underTop = false; var pin: Pin?; @ViewBuilder let content: V
    var body: some View { ScrollView { LazyVStack(alignment: .leading, spacing: 0) { content }.padding(.bottom, 160).coordinateSpace(.named("page")).background { if pin != nil { ScrollTap(moved: { pin?.y = $0.contentOffset.y }) } } }.scrollDismissesKeyboard(.immediately).plainEdge(underTop).ignoresSafeArea(edges: underTop ? .top : []) } }
/// Where a page's play button is. `gap` is how far it still is under its place in the top bar, and only changes when it's near, so scrolling doesn't redraw anything else.
@Observable @MainActor final class Pin { private(set) var gap = 140.0; @ObservationIgnored var rest = 9999.0 { didSet { move() } }; @ObservationIgnored var y = 0.0 { didSet { move() } }
    private func move() { let g = min(140, max(-40, rest - y - Ui.shared.top - 22)); if g != gap { gap = g } } }
/// The top of an album, playlist, artist or genre page. Back always stays. As the page's own heading scrolls away, the bar fills in, the play button stops in it and the name fades in.
struct PinBar: View { let d: Detail; var songs: [Item]?; let pin: Pin, tint: Color; var photo = false
    var body: some View { let fill = min(1, max(0, (130 - pin.gap) / 35)), name = min(1, max(0, -pin.gap / 30)), tall = Ui.shared.top + 70
        HStack(spacing: 0) { BackBtn(photo: photo) { Ui.shared.back() }; Spacer(); if pin.gap <= 60 { RoundPlay(d: d, songs: songs) { begin(d, songs ?? d.songs) }.padding(.trailing, 16).offset(y: max(0, pin.gap)) } }.frame(height: 44)
            .overlay { Text(d.item.name).font(.k(16, .bold)).lineLimit(1).padding(.horizontal, 72).opacity(name).allowsHitTesting(false).accessibilityHidden(true) }
            .background(alignment: .top) { LinearGradient(stops: [.init(color: tint.blend(L.bg, 0.3), location: 0), .init(color: L.bg, location: (tall - 18) / tall), .init(color: L.bg.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: tall).offset(y: -Ui.shared.top).opacity(fill).allowsHitTesting(fill == 1) } }
}
@MainActor private func begin(_ d: Detail, _ songs: [Item], mixed: Bool = false) { let play = Deck.shared; if d.ready { play.play(songs, from: d.item.name, shuffled: mixed) } else { Ui.shared.run { play.play(try await Api.tracks(d.item), from: d.item.name, shuffled: mixed) } } }
extension View { func pinned(_ pin: Pin) -> some View { onGeometryChange(for: Double.self) { $0.frame(in: .named("page")).midY } action: { pin.rest = $0 } } }
struct ProfileButton: View { var body: some View { Button { Ui.shared.push("Settings") } label: { Avatar().frame(width: 48, height: 48).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Settings and account") } }
struct TabTop<V: View>: View { let title: String; @ViewBuilder var end: V
    var body: some View { HStack(spacing: 0) { ProfileButton(); Text(title).font(.k(24, .heavy, L.serif)).padding(.leading, 4).accessibilityAddTraits(.isHeader); Spacer(); end }.padding(.leading, 8).padding(.trailing, 4).padding(.top, 6) } }
struct SearchBox: View { @Binding var text: String; let hint: String; var focus = false; @FocusState private var on: Bool
    var body: some View { HStack(spacing: 8) { Ic("search", 18).foregroundStyle(L.sub); TextField("", text: $text, prompt: Text(hint).foregroundStyle(L.sub)).font(.k(16, .medium)).focused($on).autocorrectionDisabled().submitLabel(.search).accessibilityLabel(hint); if !text.isEmpty { Btn(icon: "close", label: "Clear", tint: L.sub, size: 14) { text = "" } } }
        .padding(.leading, 12).frame(minHeight: 42).background(L.high, in: Capsule()).onAppear { if focus { on = true } } } }

struct HomeData { let made: [Item], recent: [Item], added: [Item], artists: [Item], lists: [Item] }
@MainActor private func homeData() async throws -> HomeData {
    async let r = Api.items("Audio", sort: "DatePlayed", desc: true, limit: 60, filters: "IsPlayed"); async let t = Api.items("Audio", sort: "PlayCount", desc: true, limit: 200, filters: "IsPlayed")
    async let a = Api.items("MusicAlbum", sort: "DateCreated", desc: true, limit: 16); async let l = Api.items("Playlist", limit: 20)
    let (recent, top, added, lists) = try await (r, t, a, l); var seen = Set<String>()
    let played = recent.compactMap { s -> Item? in guard let id = s.albumId, seen.insert(id).inserted else { return nil }; var i = s; i.id = id; i.name = s.album; i.type = "MusicAlbum"; i.liked = false; return i }
    let artists = Asian.shared.keep((try? await Api.byIds(ranked(top, 12) { $0.artistId })) ?? [])
    var made: [Item] = []
    func mix(_ id: String, _ name: String, _ sub: String, _ p: Item) { var m = Item(id: id, name: name, type: "Mix", artist: sub, imageId: p.imageId); m.tag = p.tag; made.append(m) }
    if let p = played.last { mix("forgotten", "Forgotten songs", "Not played in a while", p) }
    if !added.isEmpty { mix("surprise", "Surprise mix", "100 random songs", added[Int(Date.now.timeIntervalSince1970 / 86_400) % added.count]) }
    return HomeData(made: made, recent: played, added: added, artists: artists, lists: lists)
}
/// The server only counts plays per song, so albums and artists are ranked by adding their songs up.
private func ranked(_ songs: [Item], _ n: Int, _ key: (Item) -> String?) -> [String] { var sum: [String: Int] = [:]; for s in songs { if let k = key(s) { sum[k, default: 0] += s.plays } }; return sum.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(n).map(\.key) }
func unique(_ l: [Item]) -> [Item] { var s = Set<String>(); return l.filter { s.insert($0.id).inserted } }

struct HomeView: View { let ui = Ui.shared
    private func tiles(_ d: HomeData, _ recent: [Item]) -> [Item] { Array(unique([LIKED] + recent.prefix(5) + d.lists + recent.dropFirst(5) + d.added).prefix(8)) }
    var body: some View {
        Load(key: ui.version) { _ in try await homeData() } failure: { retry in AnyView(OfflineHome(retry: retry)) } show: { d in
            let recent = unique(Asian.shared.keep(Store.shared.recents).filter { $0.type != "Liked" && $0.type != "Audio" }.map { r in d.lists.first { $0.id == r.id } ?? Mixes.shared.fresh(r) } + d.recent)
            Scroll {
                HStack(spacing: 4) { ProfileButton(); ScrollView(.horizontal) { HStack(spacing: 8) { Chip(text: "All", on: true) {}; ForEach(["Playlists", "Albums", "Downloaded"], id: \.self) { k in Chip(text: k) { ui.library(k) } } }.padding(.trailing, 16) }.scrollIndicators(.hidden) }.padding(.leading, 8).padding(.vertical, 6)
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: ui.wide ? 4 : 2), spacing: 8) { ForEach(tiles(d, recent)) { i in Button { ui.open(i) } label: { HStack(spacing: 9) { Cover(item: i, px: 180, corner: 0).frame(width: 48); Text(i.name).font(.k(13, .bold)).lineLimit(2).multilineTextAlignment(.leading); Spacer(minLength: 0) }.frame(height: 48).tiled(L).contentShape(Rectangle()) }.buttonStyle(.plain) } }.padding(.horizontal, 16).padding(.vertical, 6)
                Shelf(title: "Made for you", items: Mixes.shared.list + d.made, number: "I").task(id: ui.version) { try? await Mixes.shared.refresh() }.task(id: tiles(d, recent).map(\.id)) { Pages.ahead(tiles(d, recent)) }
                Shelf(title: "Recently played", items: Array(recent.prefix(16)), width: 112, number: "II") { ui.libSort = "Recents"; ui.library("") }
                Shelf(title: "New on your server", items: d.added, number: "III") { ui.libSort = "Recently added"; ui.library("Albums") }
                Shelf(title: "Your top artists", items: d.artists, width: 112, number: "IV")
            }
        }
    }
}
struct OfflineHome: View { let retry: () -> Void; let ui = Ui.shared, down = Downloads.shared
    var body: some View { let songs = down.sorted; var saved = SAVED; saved.count = songs.count
        return Scroll {
            HStack(spacing: 4) { ProfileButton(); Chip(text: "Downloaded", on: true) { ui.library("Downloaded") } }.padding(.leading, 8).padding(.top, 6).padding(.bottom, 12)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) { Ic("offline", 20); VStack(alignment: .leading, spacing: 5) { Text("Can't reach your server").font(.k(18, .heavy)); Text("Your downloads still play. If you're away from home, check that Tailscale is on.").font(.k(14)).foregroundStyle(L.sub) } }
                Pill(text: "Try again", kind: "solid") { ui.run { if await Api.connect() { retry() } else { ui.say("Still can't reach your server.") } } }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading).panel().padding(.horizontal, 16)
            if songs.isEmpty { Notice(text: "Songs you download show up here.") } else {
                Shelf(title: "Ready to play", items: [saved] + Asian.shared.keep(down.lists.values.map(\.item)).sorted { $0.name < $1.name } + down.albums); Color.clear.frame(height: 18)
                ForEach(Array(songs.prefix(30).enumerated()), id: \.element.id) { n, i in SongRow(item: i) { Deck.shared.play(songs, at: n, from: "Downloaded songs") } }
            }
        } }
}

private let GENRE: [UInt] = [0xA8321F, 0x4A3AA8, 0x1D5F78, 0x8A5A12, 0x2F6B3C, 0x8C2A63, 0x4F5B66, 0xA83B48]
@MainActor private var genreOrder: [String: Int] = [:]
@MainActor func genreColor(_ n: String) -> Color { let i = genreOrder[n] ?? genreOrder.count; genreOrder[n] = i; return Color(hex: GENRE[i % GENRE.count]) }
/// A record from your own library, half out of its sleeve, on the genre's colour. Another record each day.
private struct GenreTile: View { let item: Item; @State private var art: Item?
    var body: some View { let c = genreColor(item.name)
        Button { Ui.shared.open(item) } label: { LinearGradient(colors: [c.blend(.white, 0.14), c.blend(.black, 0.38)], startPoint: .topLeading, endPoint: .bottomTrailing).frame(height: 112)
            .overlay(alignment: .bottomTrailing) { if let art { ZStack {
                Circle().fill(Color(hex: 0x111111)).overlay { ForEach([4.0, 10, 16], id: \.self) { Circle().strokeBorder(.white.opacity(0.13), lineWidth: 0.5).padding($0) } }.overlay { Cover(item: art, px: 180, corner: 0).frame(width: 26).clipShape(.circle) }.overlay { Circle().fill(.black).frame(width: 4) }.frame(width: 72).offset(x: -24)
                Cover(item: art, px: 360, corner: 3).frame(width: 76).shadow(color: .black.opacity(0.5), radius: 6, x: -3, y: 3)
            }.rotationEffect(.degrees(9)).offset(x: 8, y: 10).accessibilityHidden(true) } }
            .overlay(alignment: .topLeading) { Text(item.name).font(.k(16, .heavy)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 3, y: 1).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading).padding(12).padding(.trailing, 28) }
            .clipShape(.rect(cornerRadius: 6)).contentShape(Rectangle()) }.buttonStyle(.plain)
        .task(id: Mixes.today) { if let l = try? await Pages.keptOr({ try await Api.items("MusicAlbum", limit: 30, genre: item.id) }), !l.isEmpty { art = l[Mixes.today % l.count] } } } }
/// The genres you play most come first. Colours are handed out by name before that, so a genre keeps its own.
@MainActor private func byPlays(_ g: [Item]) -> [Item] { for i in g { _ = genreColor(i.name) }; let n = Mixes.shared.genrePlays; return g.sorted { (n[$0.name] ?? 0, $1.name) > (n[$1.name] ?? 0, $0.name) } }

private struct Found { let artists: [Item], albums: [Item], lists: [Item], songs: [Item]
    func rows(_ only: String) -> [Item] { switch only { case "Songs": songs; case "Artists": artists; case "Albums": albums; case "Playlists": lists
        default: Array(artists.prefix(2)) + songs.prefix(4) + albums.prefix(3) + lists.prefix(2) + songs.dropFirst(4) + artists.dropFirst(2) + albums.dropFirst(3) + lists.dropFirst(2) } } }
private func find(_ s: String) async throws -> Found { async let a = Api.artists(search: s, limit: 20); async let b = Api.items("MusicAlbum", limit: 30, search: s); async let c = Api.items("Playlist", limit: 20, search: s); async let d = Api.items("Audio", limit: 60, search: s); return try await Found(artists: a, albums: b, lists: c, songs: d) }

struct SearchView: View { let ui = Ui.shared; @State private var typing = false; @State private var text = ""; @State private var only = "Top"
    private var trimmed: String { text.trimmingCharacters(in: .whitespaces) }
    var body: some View { VStack(spacing: 0) { if typing {
        HStack(spacing: 0) { SearchBox(text: $text, hint: "What do you want to listen to?", focus: text.isEmpty); Button("Cancel") { typing = false; text = "" }.buttonStyle(.plain).font(.k(14, .bold)).frame(minHeight: 46).padding(.horizontal, 14) }.padding(.leading, 16).padding(.top, 8).padding(.bottom, 4)
        Chips { ForEach(["Top", "Songs", "Artists", "Albums", "Playlists"], id: \.self) { k in Chip(text: k, on: only == k) { only = k } } }
        if trimmed.isEmpty { if Asian.shared.keep(Store.shared.recents).isEmpty { Notice(text: "Search songs, artists, albums and playlists."); Spacer() } else { Scroll { H2(text: "Recent searches", top: 10, size: 17)
            ForEach(Asian.shared.keep(Store.shared.recents).prefix(20)) { i in if i.type == "Audio" { SongRow(item: i, sub: i.tagged, end: AnyView(HStack(spacing: 0) { SaveBtn(item: i, tint: L.sub, size: 20); Btn(icon: "close", label: "Forget \(i.name)", tint: L.sub, size: 14) { Store.shared.forget(i.id) } }.padding(.trailing, 4))) { Deck.shared.play([i], at: 0, from: "Search") } } else { Line(item: i, end: AnyView(Btn(icon: "close", label: "Forget \(i.name)", tint: L.sub, size: 14) { Store.shared.forget(i.id) })) { ui.open(i) } } } } } }
        else { Scroll { Load(key: trimmed, wait: 0.3, words: trimmed) { _ in try await find(trimmed) } show: { f in let rows = f.rows(only)
            if rows.isEmpty { Notice(text: "Nothing matches “\(trimmed)”.") }
            ForEach(rows, id: \.self) { i in if i.type == "Audio" { SongRow(item: i, sub: i.tagged, end: AnyView(HStack(spacing: 0) { SaveBtn(item: i, tint: L.sub, size: 20); Btn(icon: "more", label: "More for \(i.name)", tint: L.sub, size: 17) { ui.show(i) } })) { Store.shared.seen(i); Deck.shared.play(f.songs, at: f.songs.firstIndex(of: i) ?? 0, from: "Search") } } else { Line(item: i) { ui.open(i) } } } } } }
    } else {
        TabTop(title: "Search") {}
        Button { typing = true } label: { HStack(spacing: 10) { Ic("search", 19); Text("What do you want to listen to?").font(.k(16, .semibold)); Spacer() }.foregroundStyle(Color(hex: 0x4A4A4A)).padding(.horizontal, 12).frame(minHeight: 48).background(.white, in: .rect(cornerRadius: 6)).overlay { if L.light { RoundedRectangle(cornerRadius: 6).strokeBorder(L.track) } } }.buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 8)
        Scroll { Load(key: ui.version) { _ in try await Api.genres() } show: { g in H2(text: "Browse your genres", top: 16); LazyVGrid(columns: Array(repeating: GridItem(spacing: 14), count: ui.wide ? 4 : 2), spacing: 14) { ForEach(byPlays(g)) { GenreTile(item: $0) } }.padding(.horizontal, 16) } }
    } } }
}

/// One page of the library for a filter and an order, with excluded songs still in it so the pages can be counted. "Recents" puts what you opened last on top.
@MainActor private func libraryPage(_ kind: String, _ sort: String, _ find: String?, _ start: Int, _ most: Int = 100) async throws -> [Item] {
    let by = sort == "A to Z" ? "SortName" : sort == "Artist" ? "AlbumArtist,SortName" : sort == "Most played" ? "PlayCount,SortName" : kind == "Songs" && sort == "Recents" ? "DatePlayed" : "DateCreated"
    let type = ["Playlists": "Playlist", "Albums": "MusicAlbum", "Songs": "Audio"][kind] ?? "Playlist,MusicAlbum"; var first: [Item] = []
    if start == 0, find == nil {
        if sort == "Recents" { let want = ["Playlists": "Playlist", "Artists": "MusicArtist", "Albums": "MusicAlbum", "Songs": "-"][kind]; first = Asian.shared.keep(Store.shared.recents).filter { $0.type != "Liked" && $0.type != "Audio" && (want == nil || $0.type == want) } }
        else if sort == "Most played", kind != "Songs", kind != "Playlists" { let top = try await Api.items("Audio", sort: "PlayCount", desc: true, limit: 400, filters: "IsPlayed"); first = try await Api.byIds(ranked(top, 60) { kind == "Artists" ? $0.artistId : $0.albumId }) }
    }
    let page = kind == "Artists" ? try await Api.artists(search: find, limit: most, start: start, every: true) : try await Api.items(type, sort: by, desc: sort != "A to Z" && sort != "Artist", limit: most, start: start, search: find, every: true)
    let new = Dictionary(page.map { ($0.id, $0) }) { a, _ in a } // Recents were saved when opened; the server's copy has today's name and song count.
    return first.map { new[$0.id] ?? $0 } + page
}
struct LibraryView: View { let ui = Ui.shared; @AppStorage("grid") private var grid = false; @State private var finding = false; @State private var text = ""; @State private var list: [Item] = []; @State private var start = 0; @State private var more = true; @State private var failed = false; @State private var loaded = ""; @State private var drawn = ""; @State private var drawnKind = ""; @State private var searched = false
    private var find: String? { let t = text.trimmingCharacters(in: .whitespaces); return t.isEmpty ? nil : t }
    private var key: String { "\(ui.libKind)|\(ui.libSort)|\(find ?? "")|\(ui.version)" }
    /// The server takes just as long to list a hundred artists as all of them, so they come in one go.
    private var step: Int { ui.libKind == "Artists" ? ARTISTS : 100 }
    /// The first page: what the phone kept, then the server's answer in its place.
    private func first() async {
        let mine = "\(ui.libKind)|\(ui.libSort)", kind = ui.libKind, sort = ui.libSort, find = find
        let back = searched && find == nil // Out of a search, so its matches make way for everything again.
        if drawn != mine || back { var kept: [Item] = []
            // What was there stays until the new list is ready, and then one fades into the other.
            if kind != "Downloaded", find == nil, let k = try? await Pages.$only.withValue(true, operation: { try await libraryPage(kind, sort, nil, 0, step) }) { kept = unique(Asian.shared.keep(k)) }
            if Task.isCancelled { return }
            withAnimation(drawn == "" || back ? nil : .easeInOut(duration: 0.22)) { drawn = mine; drawnKind = kind; list = kept }; start = 0; failed = false }
        searched = find != nil; if kind == "Downloaded" { return }
        if find != nil { try? await Task.sleep(for: .seconds(0.3)) }; if Task.isCancelled { return }
        let most = max(step, start)
        do { let got = try await libraryPage(kind, sort, find, 0, most); if Task.isCancelled { return }; let new = unique(Asian.shared.keep(got)); if new != list { list = new }; start = most; more = got.count >= most; failed = false }
        catch { if Task.isCancelled { return }; failed = true; more = false; ui.missed = true; if find != nil { list = [] } }
        loaded = key
    }
    private func page() async {
        do { let next = try await libraryPage(ui.libKind, ui.libSort, find, start, step); if Task.isCancelled { return }; list = unique(list + Asian.shared.keep(next)); start += step; more = next.count >= step }
        catch { if !Task.isCancelled { failed = true; more = false; ui.missed = true } }
    }
    private func pick(_ k: String) { withAnimation(.snappy(duration: 0.32)) { ui.libKind = k } }
    var body: some View { let kind = drawnKind, picked = ui.libKind, cells = grid && kind != "Songs", shown = (find == nil && (kind == "" || kind == "Playlists") ? [LIKED] : []) + list
        VStack(spacing: 0) {
            TabTop(title: "Library") { Btn(icon: "search", label: "Search your library") { finding.toggle(); text = "" }; Btn(icon: "plus", label: "Create playlist") { ui.cover("NewPlaylist") } }
            if finding { SearchBox(text: $text, hint: "Find in Library", focus: true).padding(.horizontal, 16).padding(.vertical, 6) }
            Chips(picked: picked) { if picked != "" { Button { pick("") } label: { Ic("close", 13).frame(width: 34, height: 34).background(L.high, in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Clear filter").transition(.scale(scale: 0.6).combined(with: .opacity)) }
                ForEach([picked].filter { $0 != "" } + ["Playlists", "Artists", "Albums", "Songs", "Downloaded"].filter { $0 != picked }, id: \.self) { k in Chip(text: k, on: k == picked) { pick(k == picked ? "" : k) }.zIndex(k == picked ? 1 : 0) } }
            ZStack(alignment: .top) { if kind == "Downloaded" { DownloadedList(find: find).transition(.opacity) } else { VStack(spacing: 0) {
                HStack { Button { ui.sheet = Sheet(kind: "Pick", title: "Sort by", options: ["Recents", "Recently added", "A to Z", "Artist", "Most played"].map { s in Choice(id: s, on: s == ui.libSort) { ui.libSort = s } }) } label: { HStack(spacing: 6) { Ic("sort", 13); Text(ui.libSort).font(.k(14, .bold)) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHint("Change order"); Spacer()
                    if kind != "Songs" { Btn(icon: grid ? "list" : "grid", label: grid ? "Show as list" : "Show as grid", size: 17) { grid.toggle() } } }.padding(.leading, 16).padding(.trailing, 4)
                Scroll {
                    if cells { LazyVGrid(columns: ui.wide ? [GridItem(.adaptive(minimum: 128), spacing: 16, alignment: .top)] : Array(repeating: GridItem(spacing: 12), count: 3), spacing: 18) { ForEach(shown) { CardView(item: $0) } }.padding(.horizontal, 16).padding(.top, 6) }
                    else { ForEach(shown) { i in if i.type == "Audio" { SongRow(item: i) { Deck.shared.play(list, at: list.firstIndex(of: i) ?? 0, from: "All songs") } } else { Line(item: i, art: 64, saved: Downloads.shared.lists[i.id] != nil) { ui.open(i) } } } }
                    if failed { Notice(text: "Can't reach your server. Your downloads still play.", action: "Try again") { ui.run { _ = await Api.connect(); failed = false; ui.version += 1 } } } else if loaded != key { if list.isEmpty { Ghosts(rows: 9, art: kind == "Songs" ? 48 : 64) } } else if more { Ghosts(rows: 3, art: kind == "Songs" ? 48 : 64).task(id: start) { await page() } } else if list.isEmpty, let find { Notice(text: "Nothing matches “\(find)”.") }
                }
            }.id("\(drawn)|\(cells)").transition(.opacity) } }
        }.task(id: key) { await first() }
    }
}
func size(_ b: Int) -> String { b >= 1_000_000_000 ? String(format: "%.1f GB", Double(b) / 1e9) : "\(max(b > 0 ? 1 : 0, b / 1_000_000)) MB" }
struct DownloadedList: View { let find: String?; let ui = Ui.shared, down = Downloads.shared
    var body: some View { let n = down.songs.count, wait = down.waiting; var saved = SAVED; saved.count = down.sorted.count; let rows = ((n > 0 ? [saved] : []) + Asian.shared.keep(down.lists.values.map(\.item)).sorted { $0.name < $1.name } + down.albums).filter { i in find.map { i.name.localizedCaseInsensitiveContains($0) || i.artist.localizedCaseInsensitiveContains($0) } ?? true }
        return Scroll {
            if let w = wait.first { VStack(spacing: 10) { HStack { Text("Downloading \(w.name)").font(.k(14, .bold)).lineLimit(1); Spacer(); Text("\(wait.count) left").font(.k(14)).foregroundStyle(L.sub) }; Bar(at: Double(n) / Double(n + wait.count)) }.padding(14).panel().padding(.horizontal, 16).padding(.vertical, 8) }
            ForEach(rows) { i in Line(item: i, sub: "\(tally(i.count)) · \(size(down.size(down.of(i))))", art: 64, saved: true) { ui.open(i) } }
            if n == 0, wait.isEmpty { Notice(text: "Songs you download play without a connection. Tap the arrow on any album or playlist.") } else { Text("\(size(down.bytes)) used on this \(ME)").font(.k(13)).foregroundStyle(L.sub).padding(16) }
        } }
}

struct DetailView: View { let start: Item; let ui = Ui.shared; @State private var l = Loader<Detail>(); @State private var tries = 0
    private var key: [Int] { [start.type == "Mix" ? 0 : start.type == "Saved" ? Downloads.shared.songs.count : ui.version, tries] }
    var body: some View { Group {
        if l.value == nil, l.failed { VStack { TopBar(title: start.name) { ui.back() }; Notice(text: "Can't reach your server.", action: "Try again") { ui.run { _ = await Api.connect(); tries += 1 } }; Spacer() } }
        // Until the songs arrive, the page already shows the cover and name you tapped.
        else { let d = l.value ?? Detail(item: start, songs: [], ready: false); switch start.type { case "MusicArtist": ArtistPage(d: d); case "MusicGenre", "Genre": GenrePage(d: d); default: SongsPage(d: d) } }
    // What the phone kept shows at once; the server is asked when the page has finished sliding in, so a redraw can't make it stutter.
    }.task(id: key) { await l.run(wait: 0.4) { part in try await detail(start, part) } } }
}
struct Actions<V: View>: View { let d: Detail; var songs: [Item]?; let pin: Pin; @ViewBuilder var start: V; let ui = Ui.shared, play = Deck.shared, down = Downloads.shared
    var body: some View { let songs = songs ?? d.songs; let can = songs.filter { Downloads.native.contains($0.container) }, all = !can.isEmpty && can.allSatisfy { down.songs[$0.id] != nil }, busy = songs.filter { s in down.waiting.contains { $0.id == s.id } }
        HStack(spacing: 0) {
            start
            if d.ready, d.item.type != "MusicArtist", d.item.type != "Saved" { if !busy.isEmpty { Button { down.remove(busy) } label: { ProgressView().frame(width: 46, height: 46) }.buttonStyle(.plain).accessibilityLabel("Stop downloading") } else { Btn(icon: all ? "downloadOn" : "download", label: all ? "Remove downloads" : "Download all", tint: all ? L.good : L.sub, size: 24) { if all { if d.item.type == "Liked" { Store.shared.likedOffline = false }; down.remove(songs) } else { down.add(songs, whole: d.item) } } } }
            Btn(icon: "more", label: "More", tint: L.sub) { ui.show(d.item) }; Spacer()
            ShuffleBtn(on: play.shuffle && play.source == d.item.name, label: "Shuffle", off: L.sub, size: 23) { begin(d, songs, mixed: true) }
            RoundPlay(d: d, songs: songs) { begin(d, songs) }.pinned(pin).padding(.leading, 8)
        }.padding(.leading, 6).padding(.trailing, 16).padding(.top, 6).padding(.bottom, 10) }
}

/// Playlists, albums, Liked Songs, mixes and downloads: a tinted top and the songs.
struct SongsPage: View { let d: Detail; let ui = Ui.shared; @State private var pin = Pin(); @State private var genre = ""; @State private var sort = "Playlist order"
    private var songs: [Item] { let s = d.songs.filter { genre == "" || $0.genres.contains(genre) }
        switch sort { case "Title": return s.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }; case "Artist": return s.sorted { $0.artist.localizedCaseInsensitiveCompare($1.artist) == .orderedAscending }; case "Album": return s.sorted { ($0.album.lowercased(), $0.disc, $0.track) < ($1.album.lowercased(), $1.disc, $1.track) }; default: return s } }
    private var genres: [String] { var n: [String: Int] = [:]; for s in d.songs { for g in s.genres { n[g, default: 0] += 1 } }; return n.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(8).map(\.key) }
    private var length: String { let m = Int(d.songs.reduce(0) { $0 + $1.ms } / 60_000); return m > 0 ? (m >= 60 ? "\(m / 60) hr " : "") + "\(m % 60) min" : "" }
    private var facts: String { if d.item.type == "MusicAlbum" { return ["Album", d.item.released].compactMap { $0 }.joined(separator: " • ") }; return !d.ready ? " " : [tally(d.songs.count), length].filter { !$0.isEmpty }.joined(separator: ", ") }
    @ViewBuilder private func header(_ tint: Color, _ songs: [Item]) -> some View { let i = d.item, liked = i.type == "Liked"
        let art = Group { if i.imageId == nil, i.type == "Playlist", !d.songs.isEmpty { Quad(songs: d.songs) } else { Cover(item: i, px: 600) } }.framed(L, [i.name, i.released].compactMap { $0 }.joined(separator: ", "))
        // With room to spare the cover sits beside the name; on a phone it's above it.
        let side = ui.wide && !liked
        HStack(alignment: .bottom, spacing: 12) { if side { art.padding(.leading, 28).padding(.top, 60).padding(.bottom, 24) }
        VStack(alignment: L.id == "contract" && !side ? .center : .leading, spacing: 0) {
            if !side { ZStack(alignment: .top) { Color.clear.frame(height: 44); if !liked { art.padding(.top, 22) } } }
            Text(i.name).font(.k(side ? 40 : liked ? 28 : 26, .heavy, L.serif)).padding(.horizontal, 16).padding(.top, liked ? 26 : 20).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
            if i.type == "MusicAlbum" { Button { ui.openArtist(i) } label: { HStack(spacing: 8) { Cover(item: Item(id: i.artistId ?? "", name: "", type: "MusicArtist", imageId: i.artistId), px: 80).frame(width: 24); Text(i.artist).font(.k(14, .bold)) }.padding(.horizontal, 16).padding(.vertical, 5).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHint("Go to artist") }
            if i.type == "Playlist" { HStack(spacing: 8) { Avatar(size: 24); Text(Store.shared.userName).font(.k(14, .bold)) }.padding(.horizontal, 16).padding(.vertical, 5) }
            if i.type == "Mix", !i.artist.isEmpty { Text(i.artist).font(.k(14)).foregroundStyle(L.text.opacity(0.75)).padding(.horizontal, 16).padding(.vertical, 2) }
            Text(facts).font(.k(13)).foregroundStyle(L.text.opacity(0.75)).padding(.horizontal, 16).padding(.vertical, 4)
            if !d.songs.isEmpty || !d.ready { Actions(d: d, songs: songs, pin: pin) { if i.type == "MusicAlbum", d.ready { SaveBtn(item: i, tint: L.sub) } } }
        }.padding(.bottom, side ? 14 : 0) }.padding(.top, ui.top).frame(maxWidth: .infinity, alignment: .leading).background { LinearGradient(colors: [tint, L.bg], startPoint: .top, endPoint: .bottom).overlay(alignment: .top) { tint.frame(height: 600).offset(y: -600) } }
    }
    var body: some View { let i = d.item, album = i.type == "MusicAlbum", list = i.type == "Playlist", liked = i.type == "Liked", songs = songs, genres = liked ? genres : [], discs = album && (d.songs.last?.disc ?? 1) > 1
        Tinted(item: i.imageId == nil ? d.songs.first : i) { t in ZStack(alignment: .top) { Scroll(underTop: true, pin: pin) {
            header(liked ? L.likedTop : t, songs)
            if list, d.ready { Chips { Chip(text: "Add songs") { ui.cover("AddSongs", i) }; Chip(text: "Edit") { ui.run { ui.cover("Edit", i, try await Api.tracks(i, every: true)) } }; if !d.songs.isEmpty { Chip(text: sort == "Playlist order" ? "Sort" : sort, on: sort != "Playlist order") { ui.sheet = Sheet(kind: "Pick", title: "Sort by", options: ["Playlist order", "Title", "Artist", "Album"].map { s in Choice(id: s, on: s == sort) { sort = s } }) } } } }
            if genres.count > 1 { Chips { ForEach(genres, id: \.self) { g in Chip(text: g, on: g == genre) { genre = g == genre ? "" : g } } } }
            if !d.ready { Ghosts(rows: 8, art: album ? nil : 48) } else if d.songs.isEmpty { Notice(text: Asian.shared.on || !Asian.shared.explicit ? "Nothing to show. Songs you excluded in Settings are hidden." : list ? "No songs yet. Tap Add songs to fill it up." : liked ? "Tap + on a song to keep it here." : "No songs here.") }
            ForEach(Array(songs.enumerated()), id: \.offset) { n, s in VStack(alignment: .leading, spacing: 0) {
                if discs, n == 0 || songs[n - 1].disc != s.disc { Text("Disc \(s.disc)").font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 16).padding(.vertical, 12) }
                SongRow(item: s, number: album && L.id == "contract" ? n + 1 : nil, art: !album, menu: { ui.show(s, list: list ? i : nil) }, tick: !liked) { Deck.shared.play(songs, at: n, from: i.name) } } }
            if album, d.ready, !d.songs.isEmpty { Text([tally(d.songs.count), length].filter { !$0.isEmpty }.joined(separator: " • ")).font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 16).padding(.top, 14) }
            if album { Shelf(title: "More by \(i.artist)", items: d.albums.map(years)) }
        }; PinBar(d: d, songs: songs, pin: pin, tint: liked ? L.likedTop : t) } } }
}
private func years(_ i: Item) -> Item { var a = i; a.artist = i.year.map(String.init) ?? "Album"; return a }

struct ArtistPage: View { let d: Detail; let ui = Ui.shared, play = Deck.shared; @State private var all = false; @State private var pin = Pin()
    var body: some View { let i = d.item, scrim = L.light ? Color(hex: 0x121212) : L.bg, plays = d.songs.reduce(0) { $0 + $1.plays }; var hero = i; hero.type = "Hero"
        return Tinted(item: i) { t in ZStack(alignment: .top) { Scroll(underTop: true, pin: pin) {
            Cover(item: hero, px: 1000, corner: 0, square: false).frame(height: 353 + max(0, ui.top - 54)).overlay { LinearGradient(stops: [.init(color: scrim.opacity(0.1), location: 0.4), .init(color: scrim.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) { Text(i.name).font(.k(i.name.count > 16 ? 36 : 46, .black, L.serif)).foregroundStyle(.white).lineLimit(3).minimumScaleFactor(0.7).padding(.horizontal, 16).padding(.vertical, 14).accessibilityAddTraits(.isHeader) }
            Text(!d.ready ? " " : "\(d.albums.count) \(d.albums.count == 1 ? "album" : "albums"), \(tally(d.songs.count))." + (plays > 0 ? " You've played them \(plays) times." : "")).font(.k(14)).foregroundStyle(L.sub).padding(.horizontal, 16).padding(.top, 12)
            Actions(d: d, pin: pin) { FollowBtn(i).padding(.leading, 10); Btn(icon: "mix", label: "Start a mix", tint: L.sub) { ui.run { play.play(try await Api.mix(i.id), from: "\(i.name) mix") } } }
            if !d.songs.isEmpty || !d.ready { H2(text: "Popular", top: 6) }; if !d.ready { Ghosts(rows: 5) }
            ForEach(Array((all ? d.songs : Array(d.songs.prefix(5))).enumerated()), id: \.element.id) { n, s in SongRow(item: s, number: n + 1, sub: s.plays > 0 ? "Played \(s.plays) \(s.plays == 1 ? "time" : "times")" : s.album) { play.play(d.songs, at: n, from: i.name) } }
            if d.songs.count > 5 { Chip(text: all ? "Show fewer" : "Show all \(d.songs.count) songs") { all.toggle() }.padding(.horizontal, 16).padding(.vertical, 4) }
            Shelf(title: "Albums", items: d.albums.map(years)); Shelf(title: "Similar in your library", items: d.similar, width: 112); if d.ready { AboutCard(id: i.id, name: i.name, title: "About") }
        }; PinBar(d: d, pin: pin, tint: t, photo: true) } } }
}
struct GenrePage: View { let d: Detail; let ui = Ui.shared, play = Deck.shared; @State private var pin = Pin()
    var body: some View { let c = genreColor(d.item.name), top = L.light ? c.blend(.white, 0.7) : c
        ZStack(alignment: .top) { Scroll(underTop: true, pin: pin) {
            VStack(alignment: .leading, spacing: 0) { Color.clear.frame(height: 44); Text(d.item.name).font(.k(44, .black, L.serif)).padding(.horizontal, 16).padding(.top, 36).padding(.bottom, 10).accessibilityAddTraits(.isHeader) }.padding(.top, ui.top).frame(maxWidth: .infinity, alignment: .leading).background { LinearGradient(colors: [top, L.bg], startPoint: .top, endPoint: .bottom).overlay(alignment: .top) { top.frame(height: 600).offset(y: -600) } }
            HStack(spacing: 8) { Text(!d.ready ? " " : d.songs.count == 300 ? "Your 300 most played" : tally(d.songs.count)).font(.k(14)).foregroundStyle(L.sub); Spacer(); Btn(icon: "shuffle", label: "Shuffle", tint: L.sub, size: 23) { play.play(d.songs, from: d.item.name, shuffled: true) }; RoundPlay(d: d) { play.play(d.songs, from: d.item.name) }.pinned(pin) }.padding(.horizontal, 16)
            Shelf(title: "Albums", items: d.albums); H2(text: "Most played", top: 24); if !d.ready { Ghosts() }
            ForEach(Array(d.songs.enumerated()), id: \.element.id) { n, s in SongRow(item: s) { play.play(d.songs, at: n, from: d.item.name) } }
        }; PinBar(d: d, pin: pin, tint: top) } }
}

struct AddressesView: View { let ui = Ui.shared; @State private var home = Store.shared.servers.first ?? ""; @State private var away = Store.shared.servers.dropFirst().first ?? ""
    var body: some View { Scroll { TopBar(title: "Addresses") { ui.back() }; VStack(alignment: .leading, spacing: 22) { Field(label: "Server address at home", value: $home, url: true); Field(label: "Server address when out", value: $away, url: true); Text("Kiku uses the first one that answers.").font(.k(13)).foregroundStyle(L.sub)
        Pill(text: "Save and connect", wide: true) { if let wrong = Store.shared.setServers(home + "\n" + away) { return ui.say(wrong) }; ui.run { ui.say(await Api.connect() ? Store.shared.online! : "Can't reach either address."); ui.version += 1 } } }.padding(24) } } }
struct LooksView: View { let ui = Ui.shared
    var body: some View { Scroll { TopBar(title: "Look") { ui.back() }.padding(.bottom, 10)
        ForEach(LOOKS.map(\.now)) { k in let on = k.id == L.id; Button { withAnimation { Prefs.shared.lookId = k.id } } label: { HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) { Logo(size: 20, disc: k.accent, ink: k.onAccent); RoundedRectangle(cornerRadius: 5).fill(k.high); Capsule().fill(k.text).frame(width: 50, height: 6); RoundedRectangle(cornerRadius: 4).fill(k.accent).frame(height: 12) }.padding(10).frame(width: 84, height: 112).background(k.bg, in: .rect(cornerRadius: 10)).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(L.line) }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) { Text(k.name).font(.k(18, .bold)); Text(k.about).font(.k(14)).foregroundStyle(L.sub).multilineTextAlignment(.leading) }; Spacer(minLength: 0)
            if on { Ic("check", 12).foregroundStyle(L.onAccent).frame(width: 26, height: 26).background(L.accent, in: Circle()) }
        }.padding(14).panel().contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).padding(.horizontal, 16).padding(.vertical, 7) }
        let fixed = L.id == "contract"
        HStack(spacing: 6) { Text("Brightness").font(.k(16, .bold)).foregroundStyle(fixed ? L.sub : L.text); Spacer(minLength: 0)
            ForEach([("auto", "Auto"), ("day", "Day"), ("night", "Night")], id: \.0) { id, name in let on = fixed ? id == "night" : Prefs.shared.tone == id
                Button { withAnimation { Prefs.shared.tone = id } } label: { Text(name).font(.k(13, .bold)).foregroundStyle(on ? L.onAccent : L.sub).padding(.horizontal, 14).frame(minHeight: 44).background(on ? L.accent : L.high, in: Capsule()) }.buttonStyle(.plain).disabled(fixed).accessibilityAddTraits(on ? .isSelected : []) }
        }.padding(.horizontal, 14).padding(.vertical, 8).panel().padding(.horizontal, 16).padding(.vertical, 7)
        Text(fixed ? "Contract is always night." : PAD ? "Auto follows your iPad's dark mode." : Prefs.shared.fullArt ? (L.id == "neutral" ? "Auto gives every page the playing cover's colours, light for a pale one and dark for a dark one." : "Auto follows the playing cover: light for a pale one, dark for a dark one.") + " With nothing playing, your iPhone's dark mode." : "Auto follows your iPhone's dark mode.").font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 20).padding(.vertical, 8) } } }
#endif
