import SwiftUI

/// Likes, playlists, questions and messages of the music pages. Set `kit` at launch, before anything of the music is drawn, or only `shell` in an app that draws everything itself.
@Observable @MainActor public final class MusicUi { public static let shared = MusicUi()
    @ObservationIgnored public static var kit: (any Kit)! { didSet { shell = kit } }
    @ObservationIgnored public static var shell: (any Shell)!
    /// Goes up whenever playlists or likes change, so lists reload.
    public var version = 0
    /// Whether the big player covers the page.
    public var playerOpen = false
    public private(set) var lists: [Item] = []
    /// What is being asked: a name for a new playlist with these songs or for this one, whether to delete one, and whose credits to show.
    public var naming: [Item]?; public var renaming: Item?; public var dropping: Item?; public var credits: Item?
    private var likes: [String: Bool] = [:]; @ObservationIgnored private var started = false
    /// Someone came in, after `Store.enter`.
    public func enter() { forget(); lists = []; Playback.shared.restore(); Asian.shared.run(); if !started { started = true; Net.shared.start(); Connect.shared.start() }
        Task { await Pages.trim(); if await Api.connect() { lists = (try? await Api.items("Playlist", limit: 300)) ?? lists; Downloads.shared.resume(); await checkLikes(); try? await Downloads.shared.syncLiked(); await Kept.refresh() } } }
    /// Forgets the likes of whoever was signed in.
    public func forget() { likes = [:] }
    public func leave() { playerOpen = false; Store.shared.leave() }
    public func open(_ i: Item) { if i.type == "Audio" { return Deck.shared.play([i], from: i.album) }; if ["MusicAlbum", "MusicArtist", "Playlist", "Liked"].contains(i.type) { Store.shared.seen(i) }; show(i) }
    private func show(_ i: Item) { playerOpen = false; Self.shell.go(i) }
    /// Opens a song's album or artist straight away with what the song already tells us; the page fills in the rest.
    public func openAlbum(_ i: Item) { guard let id = i.albumId else { return }; var a = Item(id: id, name: i.album, type: "MusicAlbum", artist: i.artist); a.artistId = i.artistId; if i.imageId == id { a.imageId = id; a.tag = i.tag }; near(a) }
    public func openArtist(_ i: Item) { guard let id = i.artistId else { return }; near(Item(id: id, name: i.main, type: "MusicArtist", imageId: id)) }
    private func near(_ i: Item) { show(i); Task { if let full = try? await Pages.keptOr({ try await Api.item(i.id) }) { Store.shared.seen(full) } } }
    func say(_ s: String) { Self.shell.say(s) }
    /// Does something on the server and says how it went.
    public func run(_ done: String? = nil, _ f: @escaping @MainActor () async throws -> Void) { Task { do { try await f(); if let done { say(done) } } catch is CancellationError {} catch { say(error is ApiError ? error.localizedDescription : "Can't reach your server.") } } }
    public func liked(_ i: Item) -> Bool { likes[i.id] ?? i.liked }
    public func set(_ i: Item, _ on: Bool) async throws { try await Api.like(i.id, on); likes[i.id] = on; Playback.shared.liked(i.id, on); version += 1 }
    /// The message comes as soon as the server has it; the copy for offline can take a while, and is tried again at the next start.
    public func like(_ i: Item) { let on = !liked(i); run { try await self.set(i, on); self.say(i.type == "MusicArtist" ? (on ? "Following \(i.name)" : "Not following \(i.name) any more") : i.type != "Audio" ? (on ? "Saved" : "Removed from saved") : on ? "Added to \(Engine.liked)" : "Removed from \(Engine.liked)"); if on, i.type == "Audio" { try? await Downloads.shared.syncLiked() } } }
    /// Likes every song of a playlist that isn't liked yet. If it stops halfway, doing it again carries on.
    func likeAll(_ p: Item) { run {
        var had = Set<String>(); let l = try await Api.tracks(p, every: true).filter { $0.type == "Audio" && !self.liked($0) && had.insert($0.id).inserted }; if l.isEmpty { return self.say("All of these are in \(Engine.liked) already.") }
        self.say("Adding \(tally(l.count)) to \(Engine.liked)…"); defer { self.version += 1 }
        for n in stride(from: 0, to: l.count, by: 8) { let some = l[n..<min(n + 8, l.count)]
            try await withThrowingTaskGroup(of: Void.self) { g in for s in some { g.addTask { try await Api.like(s.id, true) } }; try await g.waitForAll() }
            for s in some { self.likes[s.id] = true; Playback.shared.liked(s.id, true) } }
        self.say("Added \(tally(l.count)) to \(Engine.liked)"); try? await Downloads.shared.syncLiked() } }
    /// Another device doesn't say whether its song is liked.
    public func checkLike(_ i: Item) async { if likes[i.id] == nil, let s = try? await Api.byIds([i.id]).first, likes[i.id] == nil { likes[i.id] = s.liked } }
    /// The queue and recent things were kept with the hearts they had back then, so the server is asked once at the start.
    public func checkLikes() async { let d = Deck.shared, kept = d.queue.dropFirst(max(0, d.index - 5)).prefix(100) + Store.shared.recents.filter { $0.type != "Liked" }; let now = (try? await Api.byIds(Array(Set(kept.map(\.id))))) ?? []; for i in now where i.type == "Audio" && likes[i.id] == nil { likes[i.id] = i.liked }; Store.shared.repaint(now) }
    func relist() async { if let l = try? await answer({ try await Api.items("Playlist", limit: 300) }) { lists = l } }
    /// Puts songs in a playlist, except those already in it.
    func add(_ l: [Item], to p: Item) { run { var had = Set(try await Api.tracks(p, every: true).map(\.id)); let new = l.map(\.id).filter { had.insert($0).inserted }; if new.isEmpty { return self.say("Already in \(p.name)") }; try await Api.add(new, to: p.id); self.version += 1; self.say("Added to \(p.name)") } }
    func mix(_ i: Item) { run { let l = try await i.type == "MusicArtist" ? Api.artistMix(i.id) : Api.mix(i.id); if l.isEmpty { return self.say("Nothing found that goes with this.") }; Deck.shared.play(l.filter { $0.type == "Audio" }, from: i.name + " mix") } }
    func play(_ i: Item, shuffled: Bool = false) { run { Deck.shared.play(try await Api.tracks(i), from: i.name, shuffled: shuffled) } }
}
/// The server's answer, or the copy kept from last time when it can't be reached.
@MainActor func answer<D>(_ f: () async throws -> D) async throws -> D { do { return try await f() } catch let e where !(e is ApiError) && !(e is CancellationError) { do { return try await Pages.$only.withValue(true) { try await f() } } catch { throw e } } }

/// Jellyfin takes out every copy of a song when one is removed, and moves the first.
public let TWICE = "This song is in the playlist more than once, and Jellyfin would remove every copy."

/// The sleep timer's choices, in minutes. 0 is the end of the song.
public let SLEEPS = [("5 minutes", 5), ("15 minutes", 15), ("30 minutes", 30), ("45 minutes", 45), ("1 hour", 60), ("End of this song", 0)]

/// One line of a menu. With `more` it opens another menu. `on` says it is so already, such as a song that is liked.
public struct Act: Identifiable { public let id: String, name: String, icon: String; public var on = false, danger = false; public var more: [[Act]] = []; public var run: @MainActor () -> Void = {} }
extension MusicUi {
    /// Everything that can be done with a song, album, artist, playlist, mix or genre, in groups. `list` is the playlist a song is in, `uid` its place in the queue.
    /// A line added here shows up in every app that uses it.
    public func acts(_ i: Item, list: Item? = nil, uid: Int? = nil) -> [[Act]] {
        let song = i.type == "Audio", artist = i.type == "MusicArtist", down = Downloads.shared, on = liked(i)
        func songs(_ f: @escaping @MainActor ([Item]) -> Void) { run { let l = try await Api.tracks(i); if l.isEmpty { return self.say("No songs here.") }; f(l) } }
        var play: [Act] = [], keep: [Act] = [], go: [Act] = [], edit: [Act] = []
        if !song { play += [Act(id: "play", name: "Play", icon: "play") { self.play(i) }, Act(id: "shuffle", name: "Shuffle", icon: "shuffle") { self.play(i, shuffled: true) }] }
        play += [Act(id: "next", name: "Play next", icon: "text.insert") { songs { Deck.shared.enqueue($0, next: true); self.say("Playing next") } }, Act(id: "queue", name: "Add to queue", icon: "text.append") { songs { Deck.shared.enqueue($0, next: false); self.say("Added to queue") } }]
        if let uid { play.append(Act(id: "unqueue", name: "Remove from queue", icon: "minus.circle") { Deck.shared.remove(uid: uid) }) }
        if i.saves { keep.append(Act(id: "like", name: artist ? (on ? "Stop following" : "Follow") : on ? (song ? "Remove from \(Engine.liked)" : "Remove from saved") : song ? "Add to \(Engine.liked)" : "Save", icon: on ? "heart.slash" : "heart", on: on) { self.like(i) }) }
        keep.append(Act(id: "playlist", name: "Add to playlist", icon: "text.badge.plus", more: [[Act(id: "new", name: "New playlist…", icon: "") { songs { self.naming = $0 } }], lists.filter { $0.id != i.id }.map { p in Act(id: p.id, name: p.name, icon: "") { songs { self.add($0, to: p) } } }]))
        if ["Audio", "MusicAlbum", "MusicArtist", "Playlist"].contains(i.type) { keep.append(Act(id: "mix", name: song ? "Start a mix from this song" : "Start a mix from this", icon: "sparkles") { self.mix(i) }) }
        if !["MusicGenre", "Genre"].contains(i.type) { keep.append(down.has(i) ? Act(id: "download", name: "Remove download", icon: "trash", on: true) { down.drop(i); self.say("Download removed") } : Act(id: "download", name: "Download", icon: "arrow.down.circle") { songs { self.say("Downloading"); down.add($0, whole: song ? nil : i) } }) }
        if song { if i.albumId != nil { go.append(Act(id: "album", name: "Go to album", icon: "square.stack") { self.openAlbum(i) }) }; go.append(Act(id: "credits", name: "Credits", icon: "person.text.rectangle") { self.credits = i }) }
        if song || i.type == "MusicAlbum", i.artistId != nil { go.append(Act(id: "artist", name: "Go to artist", icon: "music.mic") { self.openArtist(i) }) }
        if let list, list.type == "Playlist", let e = i.entryId { go.append(Act(id: "remove", name: "Remove from this playlist", icon: "minus.circle") { self.run {
            if try await Api.tracks(list, every: true).count(where: { $0.id == i.id }) > 1 { return self.say(TWICE) }
            try await Api.remove(e, from: list.id); self.version += 1; self.say("Removed from \(list.name)") } }) }
        if i.type == "Playlist" { go.append(Act(id: "likeall", name: "Add all to \(Engine.liked)", icon: "heart.text.square") { self.likeAll(i) }); edit = [Act(id: "rename", name: "Rename…", icon: "pencil") { self.renaming = i }, Act(id: "delete", name: "Delete playlist…", icon: "trash", danger: true) { self.dropping = i }] }
        return [play, keep, go, edit].filter { !$0.isEmpty }
    }
}

/// One music setting: a switch, or a choice of numbers with their names. `about` explains it.
public struct Option: Identifiable { public enum Kind { case toggle(Bool, @MainActor (Bool) -> Void), pick(Int, [(Int, String)], @MainActor (Int) -> Void) }
    public let id: String, name: String; public var about: String?; public let kind: Kind }
public struct Options: Identifiable { public let id: String, name: String, rows: [Option]; public var about: String? }
/// The streaming qualities devices tell each other about. 0 is the original.
public let RATES = [0, 320, 256, 160, 96]
public func kbps(_ k: Int) -> String { k == 0 ? "Original" : "\(k) kbps" }
/// The music settings, in groups. One added here shows up in every app that draws them.
@MainActor public func options() -> [Options] { let s = Store.shared, asian = Asian.shared
    /// A choice made in an older version, or on another device, is offered too.
    func pick(_ now: Int, _ of: [Int], _ name: (Int) -> String, _ set: @escaping @MainActor (Int) -> Void) -> Option.Kind { .pick(now, (of.contains(now) ? of : (of + [now])).map { ($0, name($0)) }, set) }
    var see = [Option(id: "asian", name: "Exclude Asian-language songs", about: asian.progress.map { "Analysing lyrics: \($0)%. Keep \(MusicUi.shell.name) open until it completes." } ?? "Filters out songs sung in Japanese, Korean, Chinese and other Asian languages", kind: .toggle(asian.on) { asian.set($0) }),
               Option(id: "quiet", name: "Private session", about: "Playback isn't reported to the server: no history or play counts, and other devices can't see it", kind: .toggle(s.quiet) { Playback.shared.quiet($0) })]
    // Only an app that brings a list of explicit songs can hide them.
    if !Asian.marked.isEmpty { see.insert(Option(id: "explicit", name: "Explicit content", about: "Disable to filter out songs marked E", kind: .toggle(asian.explicit) { asian.setExplicit($0) }), at: 0) }
    return [
        Options(id: "sound", name: "Sound", rows: [
            Option(id: "quality", name: "Streaming quality", kind: pick(s.homeKbps, RATES, kbps) { s.homeKbps = $0 }),
            Option(id: "saver", name: "Data saver on metered networks", about: "On cellular and hotspot connections, caps streaming at 96 kbps and loads smaller artwork", kind: .toggle(s.saver) { s.saver = $0 }),
            Option(id: "crossfade", name: "Crossfade", kind: pick(s.crossfade, [0, 2, 4, 6, 8, 12], { $0 == 0 ? "Off" : "\($0) seconds" }) { s.crossfade = $0 }),
            Option(id: "gapless", name: "Gapless playback", about: "Consecutive tracks from the same album play without crossfade", kind: .toggle(s.gapless) { s.gapless = $0 }),
            Option(id: "level", name: "Volume normalisation", about: "Uses each track's gain value to attenuate louder songs to a consistent level", kind: .toggle(s.level) { s.level = $0 }),
            Option(id: "endless", name: "Autoplay", about: "Extends the queue with similar songs when it ends", kind: .toggle(s.endless) { s.endless = $0 })], about: "Synced across your devices, except data saver."),
        Options(id: "share", name: "Content and privacy", rows: see),
        Options(id: "devices", name: "Connected devices", rows: [
            Option(id: "together", name: "Share stream", about: s.together ? "This \(ME) follows playback on your other devices" : "This \(ME) plays independently", kind: .toggle(s.together) { Connect.shared.together($0) }),
            Option(id: "shared", name: "Allow remote control", about: "Your other devices can control playback on this \(ME)", kind: .toggle(s.shared) { s.shared = $0; Connect.shared.redial() })]),
        Options(id: "downloads", name: "Downloads", rows: [
            Option(id: "wifiOnly", name: "Pause downloads on metered networks", kind: .toggle(s.wifiOnly) { s.wifiOnly = $0; Downloads.shared.resume() }),
            Option(id: "likedOffline", name: "Download liked songs", about: "Keeps everything in \(Engine.liked) on this \(ME)", kind: .toggle(s.likedOffline) { s.likedOffline = $0; if $0 { MusicUi.shared.run { try await Downloads.shared.syncLiked() } } })])]
}

extension Downloads { func has(_ i: Item) -> Bool { switch i.type { case "Audio": songs[i.id] != nil; case "MusicAlbum": songs.values.contains { $0.albumId == i.id }; case "MusicArtist": songs.values.contains { $0.artistId == i.id }; case "Saved": !songs.isEmpty; default: lists[i.id] != nil } } }
extension Item {
    /// The saved cover first, so downloads look right without a connection.
    @MainActor func art(_ px: Int) -> URL? { Downloads.shared.cover(imageId) ?? Api.image(imageId, Api.size(px), tag) }
    var round: Bool { type == "MusicArtist" }
    var symbol: String { switch type { case "MusicArtist": "music.mic"; case "Liked": "heart.fill"; case "Saved": "arrow.down.circle.fill"; case "Playlist": "music.note.list"; case "Mix": "sparkles"; default: "music.note" } }
    var saves: Bool { ["MusicAlbum", "Playlist", "MusicArtist", "Audio"].contains(type) }
}
