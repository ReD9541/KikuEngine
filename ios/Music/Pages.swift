import SwiftUI

struct Sleeve: View { let item: Item; var size: CGFloat?; var corner = 9.0
    var body: some View { let shape = AnyShape(item.round ? AnyShape(Circle()) : AnyShape(.rect(cornerRadius: min(corner, T.radius))))
        ZStack { item.type == "Liked" || item.type == "Saved" ? T.sel : T.high; Image(systemName: item.symbol).font(.system(size: (size ?? 150) * 0.32)).foregroundStyle(item.type == "Liked" || item.type == "Saved" ? T.onSel : T.sub.opacity(0.5)) }.aspectRatio(1, contentMode: .fit).overlay { Pic(url: item.art(Int((size ?? 200) * 2))) }.frame(width: size, height: size).clipShape(shape) } }
struct Tile: View { let item: Item; var sub: String?; var width: CGFloat? = 164; let ui = MusicUi.shared
    var body: some View { Button { ui.open(item) } label: { VStack(alignment: item.round ? .center : .leading, spacing: 0) { Sleeve(item: item, corner: 14).lifted(); Text(item.name).font(T.label).foregroundStyle(T.ink).padding(.top, 8); Text(sub ?? item.kind).font(T.data).foregroundStyle(T.sub).padding(.top, 1) }.lineLimit(1).frame(width: width).contentShape(Rectangle()) }.buttonStyle(Press()).contextMenu { MusicMenu(item: item) }.accessibilityElement(children: .combine) } }

/// The menu of a song, album, artist or playlist, for `contextMenu` and `Menu`.
public struct MusicMenu: View { let item: Item, list: Item?, uid: Int?
    public init(item: Item, list: Item? = nil, uid: Int? = nil) { self.item = item; self.list = list; self.uid = uid }
    public var body: some View { Lines(groups: MusicUi.shared.acts(item, list: list, uid: uid)) } }
private struct Lines: View { let groups: [[Act]]
    var body: some View { ForEach(groups.indices, id: \.self) { n in if n > 0 { Divider() }; ForEach(groups[n]) { a in
        if !a.more.isEmpty { Menu(a.name, systemImage: a.icon) { Lines(groups: a.more) } } else if a.icon.isEmpty { Button(a.name, action: a.run) } else { Button(a.name, systemImage: a.icon, role: a.danger ? .destructive : nil, action: a.run) } } } } }

/// One song in a list. A playlist's songs can be dragged to another place in it.
extension View { /// A song's artist line with the E in front of it when the song is marked explicit.
    func marked(_ id: String, _ color: Color? = nil) -> some View { let c = color ?? T.sub; return HStack(spacing: 5) { if Asian.marked.contains(id) { Text("E").font(.system(size: 9, weight: .heavy)).foregroundStyle(c).frame(width: 14, height: 14).overlay(RoundedRectangle(cornerRadius: 3).stroke(c)).accessibilityLabel("Explicit") }; self } } }
struct SongLine: View { let songs: [Item], n: Int; var number: Int?; var from = "", list: Item?, uid: Int?, sub: String?; var art = true; var play: (() -> Void)?; let ui = MusicUi.shared, deck = Deck.shared; @State private var over = false
    var body: some View { let s = songs[n], on = uid != nil ? deck.current?.uid == uid : deck.current?.id == s.id, ink = on ? T.onSel : T.ink, dim = on ? T.onSel : T.sub
        HStack(spacing: 12) {
            Button { if let play { play() } else { deck.play(songs, at: n, from: from) } } label: { HStack(spacing: 12) {
                if let number { Group { if on { Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: deck.playing) } else if over { Image(systemName: "play.fill").font(.system(size: 11)) } else { Text("\(number)").font(T.data) } }.foregroundStyle(dim).frame(width: 28) }
                if art { Sleeve(item: s, size: 40, corner: 6) }
                VStack(alignment: .leading, spacing: 1) { Text(s.name).font(T.label).foregroundStyle(ink); Text(sub ?? s.artist).font(T.data).foregroundStyle(dim).marked(s.id, dim) }.lineLimit(1); Spacer(minLength: 0) }.contentShape(Rectangle()) }.buttonStyle(Press())
            if s.plays > 0, sub == nil, uid == nil { Text("\(s.plays)").font(T.data).foregroundStyle(dim).help(s.plays == 1 ? "Played once" : "Played \(s.plays) times").accessibilityLabel("Played \(s.plays) times") }
            if Downloads.shared.songs[s.id] != nil { Image(systemName: "arrow.down.circle.fill").font(.system(size: 12)).foregroundStyle(dim).help("Downloaded").accessibilityLabel("Downloaded") }
            Button { ui.like(s) } label: { Image(systemName: ui.liked(s) ? "heart.fill" : "heart").font(.system(size: 13, weight: .semibold)).foregroundStyle(on ? T.onSel : ui.liked(s) ? T.acc : T.sub).frame(width: TOUCH ? 44 : 28, height: TOUCH ? 44 : 28).contentShape(Rectangle()) }.buttonStyle(Press()).opacity(TOUCH || over || ui.liked(s) ? 1 : 0).accessibilityLabel(ui.liked(s) ? "Unlike \(s.name)" : "Like \(s.name)")
            Text(clock(s.ms)).font(T.data).foregroundStyle(dim).frame(minWidth: 38, alignment: .trailing)
        }.padding(.horizontal, 10).frame(minHeight: TOUCH ? 58 : 50).background(on ? T.sel : over ? T.high.opacity(0.6) : .clear, in: .rect(cornerRadius: 10)).onHover { over = $0 }.contextMenu { MusicMenu(item: s, list: list, uid: uid) } } }

private let KINDS = [("home", "For you"), ("Playlist", "Playlists"), ("MusicAlbum", "Albums"), ("MusicArtist", "Artists"), ("Audio", "Songs"), ("saved", "Downloaded")]
/// The music tab. `saved` opens it on what is downloaded, if there is something and no server.
public struct MusicTab: View { let ui = MusicUi.shared; @State private var kind: String; @State private var find = ""; @State private var asked = ""; @State private var sort = "SortName"
    public init(saved: Bool = false) { _kind = State(initialValue: saved && Store.shared.online == nil && Downloads.saved(by: Store.shared.userId) ? "saved" : "home") }
    public var body: some View { PageScroll {
        VStack(alignment: .leading, spacing: 12) { Head(text: "Music", note: "").padding(.horizontal, EDGE); ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(KINDS, id: \.0) { k, n in Pill(text: n, on: asked.isEmpty && kind == k) { find = ""; asked = ""; kind = k; sort = "SortName" } } }.padding(.horizontal, EDGE) }.scrollIndicators(.hidden) }.padding(.bottom, 20)
        HStack(spacing: 12) { HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(T.sub); TextField("Find songs, artists, albums and playlists", text: $find).textFieldStyle(.plain).font(T.text); if !find.isEmpty { Button { find = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.sub) }.buttonStyle(.plain).accessibilityLabel("Clear") } }.padding(.horizontal, 14).frame(maxWidth: 420, minHeight: TOUCH ? 46 : 34).background(T.high, in: Capsule())
            if asked.isEmpty, ["MusicAlbum", "Audio", "Playlist"].contains(kind) { Picker("Sort by", selection: $sort) { Text("A to Z").tag("SortName"); Text("Recently added").tag("DateCreated"); if kind != "Playlist" { Text("Artist").tag("AlbumArtist,SortName") }; if kind == "Audio" { Text("Most played").tag("PlayCount,SortName") } }.pickerStyle(.menu).fixedSize() }
            if kind == "Playlist" { Pill(text: "New playlist", icon: "plus") { ui.naming = [] } }
        }.padding(.horizontal, EDGE).padding(.bottom, 22)
        if !asked.isEmpty { Found(words: asked) } else { switch kind { case "home": MusicHome(); case "saved": Saved(); default: wall.id(kind) } }
    }.task(id: find) { try? await Task.sleep(for: .milliseconds(250)); if !Task.isCancelled { asked = find.trimmingCharacters(in: .whitespaces) } }
        .task(id: ui.version) { await ui.relist() } }
    private var wall: some View { let k = kind, by = sort
        return Load([k, by, "\(ui.version)"]) { try await answer { k == "MusicArtist" ? try await Api.artists(limit: ARTISTS) : try await Api.items(k, sort: by, desc: by.hasPrefix("DateC") || by.hasPrefix("PlayC"), limit: 5000) } } show: { l in
            if l.isEmpty { Text(k == "Playlist" ? "No playlists yet. Make one, or \(HOLD.lowercased()) a song to start one with it." : "Nothing here yet.").font(T.text).foregroundStyle(T.sub).padding(EDGE) }
            else if k == "Audio" { LazyVStack(spacing: 2) { ForEach(l.indices, id: \.self) { n in SongLine(songs: l, n: n, number: n + 1, from: "All songs", sub: l[n].artist + ", " + l[n].album) } }.padding(.horizontal, EDGE - 10) }
            else { LazyVGrid(columns: WALL, spacing: 22) { if k == "Playlist" { Tile(item: LIKED, sub: "Songs you like", width: nil) }; ForEach(l) { Tile(item: $0, width: nil) } }.padding(.horizontal, EDGE) } } }
}
private struct HomeMusic { var top: [Item], new: [Item], genres: [Item], played: [Item] }
struct MusicHome: View { let ui = MusicUi.shared, mixes = Mixes.shared, store = Store.shared
    private let extra = [Item(id: "forgotten", name: "Forgotten songs", type: "Mix", artist: "Not played in a while"), Item(id: "surprise", name: "Surprise mix", type: "Mix", artist: "Anything in your library")]
    var body: some View { VStack(alignment: .leading, spacing: 0) {
        Shelf(title: "Made for you", items: mixes.list + extra) { m in Tile(item: m, sub: m.artist, width: 184) }
        Shelf(title: "Recently opened", items: Array(store.recents.prefix(20))) { Tile(item: $0) }
        Load(["home", "\(ui.version)"]) { try await answer {
            async let a = Api.items("MusicAlbum", sort: "DateCreated", desc: true, limit: 24); async let g = Api.genres(); async let p = Api.items("Audio", sort: "DatePlayed", desc: true, limit: 40, filters: "IsPlayed"); async let t = Api.played()
            var plays: [String: (Item, Int)] = [:]; for s in Asian.shared.keep(try await t) { if let id = s.artistId { plays[id, default: (Item(id: id, name: s.main, type: "MusicArtist", imageId: id), 0)].1 += s.plays } }
            return HomeMusic(top: plays.values.sorted { ($0.1, $1.0.name) > ($1.1, $0.0.name) }.prefix(16).map(\.0), new: try await a, genres: try await g, played: try await p) } } show: { d in VStack(alignment: .leading, spacing: 0) {
            Shelf(title: "Played lately", items: d.played) { s in Button { Deck.shared.play(d.played, at: d.played.firstIndex(of: s) ?? 0, from: "Played lately") } label: { VStack(alignment: .leading, spacing: 0) { Sleeve(item: s, corner: 14).lifted(); Text(s.name).font(T.label).foregroundStyle(T.ink).padding(.top, 8); Text(s.artist).font(T.data).foregroundStyle(T.sub) }.lineLimit(1).frame(width: 132).contentShape(Rectangle()) }.buttonStyle(Press()).contextMenu { MusicMenu(item: s) } }
            Shelf(title: "New on your server", items: d.new) { Tile(item: $0) }
            Shelf(title: "Your top artists", items: d.top) { Tile(item: $0, sub: "Artist", width: 132) }
            if !d.genres.isEmpty { VStack(alignment: .leading, spacing: 12) { Head(text: "Genres"); Flow { ForEach(d.genres) { g in Pill(text: g.name) { ui.open(g) } } } }.padding(.horizontal, EDGE).padding(.bottom, 28) } } }
    }.task(id: Asian.shared.stamp) { try? await mixes.refresh() } } }
struct Found: View { let words: String; let ui = MusicUi.shared
    var body: some View { let w = words
        Load([w, "\(ui.version)"]) { try await answer { async let a = Api.artists(search: w, limit: 12); async let b = Api.items("MusicAlbum", limit: 20, search: w); async let p = Api.items("Playlist", limit: 12, search: w); async let s = Api.items("Audio", limit: 40, search: w); return try await [a, b, p, s] } } show: { l in
            if l.allSatisfy(\.isEmpty) { Text("Nothing matches “\(w)”.").font(T.text).foregroundStyle(T.sub).padding(EDGE) }
            VStack(alignment: .leading, spacing: 0) { Shelf(title: "Artists", items: l[0]) { Tile(item: $0, width: 132) }; Shelf(title: "Albums", items: l[1]) { Tile(item: $0) }; Shelf(title: "Playlists", items: l[2]) { Tile(item: $0) }
                if !l[3].isEmpty { Head(text: "Songs").padding(.horizontal, EDGE).padding(.bottom, 10); ForEach(l[3].indices, id: \.self) { n in SongLine(songs: l[3], n: n, from: "Search").padding(.horizontal, EDGE - 10) } } } } } }
struct Saved: View { let down = Downloads.shared
    var body: some View { let l = down.sorted; VStack(alignment: .leading, spacing: 0) {
        if !down.waiting.isEmpty { HStack(spacing: 12) { ProgressView().controlSize(.small); Text("Downloading \(down.waiting[0].name), \(down.waiting.count) to go").font(T.text) }.padding(.horizontal, EDGE).padding(.bottom, 20) }
        if l.isEmpty { Text("Nothing downloaded yet. \(HOLD) a song, album or playlist and choose Download to play it without a connection.").font(T.text).foregroundStyle(T.sub).padding(.horizontal, EDGE) }
        else { Shelf(title: "Playlists", items: [SAVED] + down.lists.values.map(\.item)) { Tile(item: $0) }; Shelf(title: "Albums", items: down.albums) { Tile(item: $0) }; Head(text: "Songs", note: "\(l.count)").padding(.horizontal, EDGE).padding(.bottom, 10); LazyVStack(spacing: 2) { ForEach(l.indices, id: \.self) { n in SongLine(songs: l, n: n, from: SAVED.name, sub: l[n].artist + ", " + l[n].album) } }.padding(.horizontal, EDGE - 10) } } } }

/// An artist's story, on the artist page and in the player. It loads by itself, so a page never waits for Wikipedia.
struct AboutArtist: View { let id: String, title: String; var name: String?; @State private var about: About?; @State private var done = false; @State private var failed = false
    var body: some View { VStack(alignment: .leading, spacing: 10) { Head(text: title)
        if let name { Text(name).font(T.label) }
        if let about { Text(about.words).font(T.text).lineSpacing(4).textSelection(.enabled); if let f = about.source { Text(f).font(T.data).foregroundStyle(T.sub) } }
        else if done { Text("Nothing is known about this artist.").font(T.text).foregroundStyle(T.sub) }
        else if failed { Text("Couldn't load this. Check your connection.").font(T.text).foregroundStyle(T.sub); Pill(text: "Try again") { failed = false } }
        else { ProgressView().accessibilityLabel("Loading") }
    }.frame(maxWidth: 680, alignment: .leading)
        .task(id: failed) { if failed { return }; about = Api.keptAbout(id).flatMap { $0.text.isEmpty ? nil : $0 }
            do { about = try await Api.about(id); done = true } catch { if !Task.isCancelled { failed = true } } } }
}

private struct Record { var item: Item, songs: [Item], more: [Item] = [], like: [Item] = [] }
/// The page of an album, artist, playlist, mix or genre.
public struct MusicPage: View { let start: Item; let ui = MusicUi.shared, down = Downloads.shared; @State private var all = false; @State private var by = ""; @State private var target: Int?
    public init(start: Item) { self.start = start }
    private func load() async throws -> Record { let i = start, local = down.of(i)
        do { switch i.type {
            case "MusicArtist": async let me = Api.item(i.id); async let s = Api.items("Audio", sort: "PlayCount,SortName", desc: true, limit: 500, artist: i.id); async let a = Api.items("MusicAlbum", sort: "ProductionYear,SortName", desc: true, limit: 100, albumArtist: i.id); async let l = try? Api.similar(i.id);
                return Record(item: try await me, songs: try await s, more: try await a, like: await l ?? [])
            case "MusicAlbum": async let me = Api.item(i.id); let s = try await Api.tracks(i), it = try await me; let m = it.artistId == nil ? [] : (try? await Api.items("MusicAlbum", sort: "ProductionYear,SortName", desc: true, limit: 20, albumArtist: it.artistId)) ?? []
                return Record(item: it, songs: s, more: m.filter { $0.id != i.id })
            case "Playlist": async let me = Api.item(i.id); return Record(item: try await me, songs: try await Api.tracks(i))
            default: return Record(item: Mixes.shared.fresh(i), songs: try await Api.tracks(i)) }
        } catch { if local.isEmpty || error is CancellationError { throw error }; return Record(item: i, songs: local) } }
    private func sorted(_ l: [Item]) -> [Item] { switch by { case "Title": l.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }; case "Artist": l.sorted { $0.artist.localizedStandardCompare($1.artist) == .orderedAscending }; case "Album": l.sorted { ($0.album, $0.disc, $0.track) < ($1.album, $1.disc, $1.track) }; default: l } }
    public var body: some View { PageScroll { Load([start.id, "\(ui.version)"]) { try await answer(load) } show: { d in page(d) } } }
    private func page(_ d: Record) -> some View { let i = d.item, artist = i.type == "MusicArtist", album = i.type == "MusicAlbum", list = i.type == "Playlist", s = sorted(d.songs), ms = s.reduce(0) { $0 + $1.ms }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 28) { Sleeve(item: i, size: 216, corner: 14).shadow(color: .black.opacity(0.35), radius: 18, y: 8)
                VStack(alignment: .leading, spacing: 7) { Text(i.name).font(T.h1(38)).lineLimit(3).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if album, i.artistId != nil { Button { ui.openArtist(i) } label: { Text(i.artist).font(T.h2).foregroundStyle(T.acc) }.buttonStyle(Press()) } else if i.type == "Mix" { Text(i.artist).font(T.label).foregroundStyle(T.sub) }
                    Text([album ? i.released : nil, artist ? "\(tally(s.count)) in your library" : tally(s.count), ms > 0 && !artist ? length(ms) : nil].compactMap { $0 }.joined(separator: ", ")).font(T.label).foregroundStyle(T.sub)
                    Flow(gap: 8) { Pill(text: "Play", icon: "play.fill", main: true) { Deck.shared.play(s, from: i.name) }; Pill(text: "Shuffle", icon: "shuffle") { Deck.shared.play(s, from: i.name, shuffled: true) }
                        if artist || album { Pill(text: "Start a mix", icon: "sparkles") { ui.mix(i) } }
                        if i.saves { Pill(text: artist ? (ui.liked(i) ? "Following" : "Follow") : "", icon: artist ? nil : ui.liked(i) ? "heart.fill" : "heart", on: ui.liked(i)) { ui.like(i) }.accessibilityLabel(ui.liked(i) ? "Saved" : "Save") }
                        if i.type != "Mix" { let has = down.has(i); Pill(text: "", icon: has ? "arrow.down.circle.fill" : "arrow.down.circle", on: has) { if has { down.drop(i) } else { down.add(s, whole: i) } }.help(has ? "Remove download" : "Download").accessibilityLabel(has ? "Remove download" : "Download") }
                        Menu { MusicMenu(item: i) } label: { Image(systemName: "ellipsis").frame(width: T.tap, height: T.tap).background(T.high, in: Circle()).contentShape(Circle()) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("More")
                    }.padding(.top, 8) } }.disabled(s.isEmpty && !list).padding(.horizontal, EDGE).padding(.top, 16).padding(.bottom, 26)
            if list || i.type == "Liked", s.count > 1 { Picker("Sort by", selection: $by) { Text("Playlist order").tag(""); ForEach(["Title", "Artist", "Album"], id: \.self) { Text($0).tag($0) } }.pickerStyle(.menu).fixedSize().padding(.horizontal, EDGE).padding(.bottom, 10) }
            if s.isEmpty { Text(list ? "No songs yet. \(HOLD) a song anywhere and choose Add to playlist." : i.type == "Liked" ? "No liked songs yet. \(TOUCH ? "Tap a song's heart to like it." : "Point at a song and click its heart.")" : "No songs here.").font(T.text).foregroundStyle(T.sub).padding(.horizontal, EDGE) }
            if artist, !s.isEmpty { Head(text: "Popular").padding(.horizontal, EDGE).padding(.bottom, 10) }
            let shown = artist && !all ? Array(s.prefix(5)) : s, discs = album && Set(s.map(\.disc)).count > 1, move = list && by.isEmpty
            LazyVStack(alignment: .leading, spacing: 2) { ForEach(shown.indices, id: \.self) { n in let t = shown[n]
                if discs, n == 0 || shown[n - 1].disc != t.disc { Text("Disc \(t.disc)").font(T.h2).foregroundStyle(T.head).padding(.top, n == 0 ? 0 : 16).padding(.leading, 10) }
                let row = SongLine(songs: s, n: n, number: album && t.track > 0 ? t.track : n + 1, from: i.name, list: list ? i : nil, sub: album || artist ? nil : t.artist + ", " + t.album, art: !album)
                if move, let e = t.entryId { row.overlay(alignment: .top) { if target == n { T.acc.frame(height: 2) } }.draggable(e).dropDestination(for: String.self) { l, _ in guard let e = l.first, s.contains(where: { $0.entryId == e }) else { return false }; if s.count(where: { $0.entryId == e }) > 1 { ui.say("This song is in the playlist more than once, and Jellyfin might move the other copy."); return false }; ui.run { let whole = try await Api.tracks(i, every: true).compactMap(\.entryId); var now = s.compactMap(\.entryId); guard whole.contains(e), let from = now.firstIndex(of: e) else { return }; now.remove(at: from); now.insert(e, at: n); try await Api.move(e, in: i.id, to: placeIn(whole, now, n)); ui.version += 1 }; return true } isTargeted: { target = $0 ? n : target == n ? nil : target } } else { row } } }.padding(.horizontal, EDGE - 10)
            if artist, s.count > 5 { Pill(text: all ? "Show fewer" : "Show all \(s.count) songs") { all.toggle() }.padding(.horizontal, EDGE).padding(.top, 10) }
            if artist { AboutArtist(id: i.id, title: "About").padding(.horizontal, EDGE).padding(.top, 34) }
            VStack(alignment: .leading, spacing: 0) { Shelf(title: artist ? "Albums" : "More by \(i.main)", items: d.more) { Tile(item: $0, sub: $0.year.map(String.init) ?? "Album") }; Shelf(title: "Similar in your library", items: d.like) { Tile(item: $0, sub: "Artist", width: 132) } }.padding(.top, 34) } }
}
