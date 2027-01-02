#if os(iOS)
import KikuMusic
import SwiftUI

/// Follows an artist, or stops following. It asks by itself whether you do already.
struct FollowBtn: View { @Themed var L; let start: Item; let ui = Ui.shared; @State private var known: Item?
    init(_ i: Item) { start = i }
    init(id: String, name: String) { start = Item(id: id, name: name, type: "MusicArtist", imageId: id) }
    var body: some View { let i = known?.id == start.id ? known! : start, on = ui.liked(i)
        Button { ui.like(i) } label: { Text(on ? "Following" : "Follow").font(.k(14, .bold)).lineLimit(1).fixedSize().foregroundStyle(on ? L.accent : L.text).padding(.horizontal, 16).frame(minHeight: 34).overlay { Capsule().strokeBorder(on ? L.accent : L.line) }.padding(.vertical, 5).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(on ? "Following \(i.name). Stop following" : "Follow \(i.name)")
            .task(id: start.id) { if let k = try? await Pages.$only.withValue(true, operation: { try await Api.item(start.id) }), !Task.isCancelled { known = k }; if let f = try? await Api.item(start.id), !Task.isCancelled { known = f } } } }
struct CardTitle: View { @Themed var L; let text: String; var all: (() -> Void)?
    var body: some View { HStack { Text(text).font(.k(16, .bold)).accessibilityAddTraits(.isHeader); Spacer(minLength: 8); if let all { Button("Show all", action: all).buttonStyle(.plain).font(.k(14, .bold)).foregroundStyle(L.accent).frame(minHeight: 40) } }.frame(minHeight: 40) } }
/// Other albums by the artist that is playing.
struct MoreCard: View { @Themed var L; let now: Item; let ui = Ui.shared; @State private var albums: [Item] = []; @State private var of = ""
    var body: some View { let more = of == now.artistId ? albums.filter { $0.id != now.albumId }.prefix(3) : []
        VStack(alignment: .leading, spacing: 0) { if !more.isEmpty { VStack(alignment: .leading, spacing: 0) {
            CardTitle(text: "Discover more by \(now.main)") { ui.openArtist(now) }.padding(.horizontal, 16)
            ForEach(more) { a in Line(item: a, sub: ["Album", a.year.map(String.init)].compactMap { $0 }.joined(separator: " • "), art: 64, end: AnyView(SaveBtn(item: a))) { ui.open(a) } }
        }.padding(.top, 8).padding(.bottom, 8).panel().padding(.horizontal, 16).padding(.vertical, 8) } }
        .task(id: now.artistId) { guard let id = now.artistId else { return }; func get() async throws -> [Item] { try await Api.items("MusicAlbum", sort: "ProductionYear,SortName", desc: true, limit: 20, albumArtist: id) }
            if let k = try? await Pages.$only.withValue(true, operation: { try await get() }), !Task.isCancelled { albums = k; of = id }; if let f = try? await get(), !Task.isCancelled { albums = f; of = id } } } }
/// Who made the song, as far as its tags say. On the player it is a card with the first three; `whole` is the full list.
struct CreditsView: View { @Themed var L; let now: Item; var whole = false; var done: () -> Void = {}; let ui = Ui.shared; @State private var all: [Credit] = []; @State private var of = ""
    private func row(_ c: Credit) -> some View { HStack(spacing: 10) {
        Button { if let id = c.id { var a = Item(id: id, name: c.name, type: "Audio", artist: c.name, lead: c.name); a.artistId = id; done(); ui.openArtist(a) } } label: { Two(title: c.name, sub: c.roles.joined(separator: " • ")).frame(minHeight: 58).contentShape(Rectangle()) }.buttonStyle(.plain).allowsHitTesting(c.id != nil).accessibilityHint(c.id == nil ? "" : "Go to artist")
        if let id = c.id, c.roles[0] == "Main Artist" { FollowBtn(id: id, name: c.name) } } }
    var body: some View { let l = of == now.id ? all : []
        VStack(spacing: 0) { if whole { VStack(spacing: 0) { ForEach(l, id: \.self, content: row) }.padding(.horizontal, 20) } else if !l.isEmpty {
            VStack(spacing: 0) { CardTitle(text: "Credits", all: l.count > 3 ? { ui.sheet = Sheet(kind: "Credits", item: now) } : nil); ForEach(l.prefix(3), id: \.self, content: row) }.padding(.horizontal, 16).padding(.vertical, 8).panel().padding(.horizontal, 16).padding(.vertical, 8) } }
        .task(id: now.id) { let id = now.id; if let k = Api.keptCredits(id) { all = k; of = id }; if let f = try? await Api.credits(id), !Task.isCancelled { all = f; of = id } } } }
#endif
