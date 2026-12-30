import Foundation

/// `ready` is false while the songs are still on their way.
public struct Detail { public let item: Item, songs: [Item]; public var albums: [Item] = []; public var similar: [Item] = []; public var ready = true
    public init(item: Item, songs: [Item], albums: [Item] = [], similar: [Item] = [], ready: Bool = true) { self.item = item; self.songs = songs; self.albums = albums; self.similar = similar; self.ready = ready }
}
/// Everything on an album, artist, genre or playlist page. The songs are handed to `part` as soon as they're there, without waiting for the rest.
@MainActor public func detail(_ s: Item, _ part: @MainActor (Detail) -> Void = { _ in }) async throws -> Detail {
    func me() async throws -> Item { do { return try await Api.item(s.id) } catch is ApiError { return s } }
    do {
        if ["Liked", "Saved", "Mix"].contains(s.type) { let l = try await Api.tracks(s); return Detail(item: Mixes.shared.fresh(s), songs: l) }
        async let own = me()
        switch s.type {
        case "MusicArtist":
            async let top = Api.items("Audio", sort: "PlayCount,SortName", desc: true, limit: 500, artist: s.id); async let al = Api.items("MusicAlbum", sort: "ProductionYear,SortName", desc: true, limit: 60, albumArtist: s.id); async let sim = Api.similar(s.id)
            var d = try await Detail(item: own, songs: top, albums: al); part(d); d.similar = (try? await sim) ?? []; return d
        case "MusicAlbum":
            async let songs = Api.tracks(s); var d = try await Detail(item: own, songs: songs); part(d); let a = d.item
            if let id = a.artistId { d.albums = ((try? await Api.items("MusicAlbum", sort: "ProductionYear,SortName", desc: true, limit: 20, albumArtist: id)) ?? []).filter { $0.id != a.id } }; return d
        case "MusicGenre", "Genre":
            async let al = Api.items("MusicAlbum", sort: "DateCreated", desc: true, limit: 16, genre: s.id); async let songs = Api.items("Audio", sort: "PlayCount,SortName", desc: true, limit: 300, genre: s.id)
            var d = try await Detail(item: own, songs: songs); part(d); d.albums = try await al; return d
        default: async let songs = Api.tracks(s); return try await Detail(item: own, songs: songs)
        }
    } catch let e as URLError where e.code != .cancelled { let saved = Downloads.shared.of(s); if saved.isEmpty { throw e }; Engine.missed(); return Detail(item: s, songs: saved) }
}
