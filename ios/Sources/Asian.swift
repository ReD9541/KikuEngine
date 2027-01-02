import SwiftUI
import os

/// "Exclude Asian-language songs": keeps songs sung in Japanese, Korean, Chinese, Hindi and other Asian languages out of every list.
/// The language comes from each song's lyrics on the server, read once and remembered. Songs without lyrics go by their artist, title and genre.
/// It goes by the language and not by who sings, so an English song by a Japanese band stays.
@Observable public final class Asian {
    public static let shared = Asian()
    public struct Song { public let id, name, album, artist: String; public let albumId, artistId: String?; public let people: [String]; public let genres: [String]; public let words: Bool }
    /// `heard` is 0 for a song in another language, 1 for an Asian one, 2 when the lyrics don't tell. `out` is hidden, `known` was looked at.
    private struct Saved: Codable { var user = "", day = "", ready = false; var heard: [String: Int] = [:]; var out = Set<String>(), known = Set<String>() }
    private struct Now { var on = false, out = Set<String>(), known = Set<String>(), blocked = Set<String>() }
    private let now = OSAllocatedUnfairLock(initialState: Now())
    public private(set) var on = UserDefaults.standard.bool(forKey: "noAsian")
    /// The "Explicit songs" switch. The marked song ids come from `tools/explicit.py`.
    public private(set) var explicit = !UserDefaults.standard.bool(forKey: "noExplicit")
    public static let marked = Set((Bundle.main.url(forResource: "explicit", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "").split(whereSeparator: \.isNewline).map(String.init))
    /// How far the first look through the lyrics is, in percent.
    public private(set) var progress: Int?
    @ObservationIgnored private var saved = Saved(); @ObservationIgnored private var job: Task<Void, Never>?
    private static var file: URL { Engine.home.appending(path: "asian.json") }
    private init() { if on { read() } else { share() } }

    private func read() { saved = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved(); if saved.user != Store.shared.userId { saved = Saved(); saved.user = Store.shared.userId }; share() }
    /// The artist line for the lock screen, which takes only text: a boxed E in front, as in the lists.
    public static func credit(_ i: Item) -> String { marked.contains(i.id) ? "\u{1F134} " + i.artist : i.artist }
    private func share() { let n = Now(on: on, out: saved.out, known: saved.known, blocked: explicit ? [] : Self.marked); now.withLock { $0 = n } }
    private func write() { try? FileManager.default.createDirectory(at: Engine.home, withIntermediateDirectories: true); try? JSONEncoder().encode(saved).write(to: Self.file, options: .atomic) }
    /// Changes when mixes made before should be made again.
    public var stamp: String { (on ? (saved.ready ? "a" : "b") : "") + (explicit ? "" : "e") }

    @MainActor public func set(_ to: Bool) { on = to; UserDefaults.standard.set(to, forKey: Engine.key("noAsian")); job?.cancel(); job = nil; progress = nil; if to { read() } else { share() }; changed(); run() }
    @MainActor public func setExplicit(_ to: Bool) { explicit = to; UserDefaults.standard.set(!to, forKey: Engine.key("noExplicit")); share(); changed() }
    @MainActor private func changed() { Playback.shared.sweep(); Engine.changed() }
    /// Looks through the library once a day. Only songs that weren't heard before have their lyrics read.
    /// Stops a check that is under way, so it can't go on as someone else.
    @MainActor func stop() { job?.cancel(); job = nil; progress = nil }
    /// Takes up this person's switches and list. Until they set their own, a switch stays as it was for everyone on this device.
    @MainActor func load() {
        stop(); saved = Saved()
        func flag(_ k: String) -> Bool { UserDefaults.standard.object(forKey: Engine.key(k)) as? Bool ?? UserDefaults.standard.bool(forKey: k) }
        on = flag("noAsian"); explicit = !flag("noExplicit")
        if on { read() } else { share() }
    }
    @MainActor public func run() {
        if saved.user != Store.shared.userId, on { read() }
        let day = Date.now.formatted(.iso8601.year().month().day()); guard on, Store.shared.token != nil, job == nil, saved.day != day else { return }
        job = Task { do { try await look(day) } catch {}; if !Task.isCancelled { job = nil; progress = nil } }
    }
    @MainActor private func look(_ day: String) async throws {
        let songs = try await Api.everySong(); var lists: [(String, [String])] = []
        for p in try await Api.items("Playlist", limit: 300, every: true) { lists.append((p.id, try await Api.playlistSongs(p.id, every: true).map(\.id))) }
        let all = lists; func sort() async { let h = saved.heard, r = await Task.detached { Self.sort(songs, all, h) }.value; if Task.isCancelled { return }; saved.out = r.0; saved.known = r.1; share(); write() }
        await sort(); try Task.checkCancellation(); changed()
        let todo = songs.filter { $0.words && saved.heard[$0.id] == nil }; if todo.count > 30 { progress = 0 }
        for n in stride(from: 0, to: todo.count, by: 8) {
            let got = try await withThrowingTaskGroup(of: (String, Int).self) { g in for s in todo[n..<min(n + 8, todo.count)] { g.addTask { (s.id, Self.judge(try await Api.words(s.id))) } }; return try await g.reduce(into: []) { $0.append($1) } }
            try Task.checkCancellation(); for (i, v) in got { saved.heard[i] = v }
            if progress != nil { progress = min(99, (n + 8) * 100 / todo.count) }; if n % 400 == 392 { await sort() }
        }
        saved.ready = true; await sort(); try Task.checkCancellation(); saved.day = day; write(); changed()
    }

    /// Whether a list may show this.
    public func shows(_ i: Item) -> Bool { let n = now.withLock { $0 }; return Self.shows(i, n) }
    public func keep(_ l: [Item]) -> [Item] { let n = now.withLock { $0 }; return n.on || !n.blocked.isEmpty ? l.filter { Self.shows($0, n) } : l }
    private static func shows(_ i: Item, _ n: Now) -> Bool {
        if n.blocked.contains(i.id) { return false }
        if !n.on || ["Liked", "Saved"].contains(i.type) { return true }; let id = i.type == "Mix" ? String(i.id.dropFirst(4)) : i.id
        if n.out.contains(id) { return false }; if n.known.contains(id) { return true }
        if ["MusicGenre", "Genre"].contains(i.type) { return !genre([i.name]) }
        return !script(i.name) && !script(i.album) && !(["Audio", "MusicAlbum"].contains(i.type) && script(i.main))
    }

    private static func letter(_ u: Unicode.Scalar) -> Bool { switch u.value { case 0x0900...0x0DFF, 0x0E00...0x109F, 0x1100...0x11FF, 0x1780...0x17FF, 0x3040...0x30FF, 0x3130...0x318F, 0x3400...0x9FFF, 0xA000...0xA4CF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0xFF66...0xFF9F: u.value != 0x30FB && u.value != 0x30FC; default: false } }
    public static func script(_ s: String) -> Bool { s.unicodeScalars.contains(where: letter) }
    private static let kinds = ["pop", "rock", "rap", "indie", "r&b", "metal", "punk", "hip hop"], named = ["japan", "anime", "city pop", "shibuya kei", "shimokita", "kayo", "enka", "vocaloid", "utaite", "visual kei", "korea", "mandopop", "cantopop", "chinese", "bollywood", "hindi", "indian classical", "nepali", "asian"]
    public static func genre(_ g: [String]) -> Bool { g.contains { r in let t = r.lowercased().replacingOccurrences(of: "-", with: " "); return named.contains { t.hasPrefix($0) } || kinds.contains { k in ["j ", "k ", "c ", "j", "k"].contains { t == $0 + k } } } }

    private static let english = Set("the you and i to me my it in of is that on we your im all for be no with dont but what this so just when know like are its was not do can if they have get out up now she he her his at as from one will never got were there youre a oh yeah love".split(separator: " ").map(String.init))
    /// The language of a song's words.
    public static func judge(_ text: String) -> Int {
        var asian = 0, latin = 0, words: [String] = [], w = ""
        for u in text.lowercased().unicodeScalars {
            if letter(u) { asian += 1 } else if 97...122 ~= u.value || 0xC0...0x24F ~= u.value { latin += 1; w.unicodeScalars.append(u); continue } else if u == "'" || u == "’" { continue }
            if !w.isEmpty { words.append(w); w = "" }
        }
        if !w.isEmpty { words.append(w) }
        if asian + latin < 40 { return 2 }; if Double(asian) > 0.04 * Double(asian + latin) { return 1 }
        let known = Double(words.count { english.contains($0) }) / Double(max(1, words.count)); if known >= 0.2 { return 0 }
        // Japanese written with Latin letters is nearly all open syllables: "kimi no na wa".
        return known < 0.12 && Double(words.count { $0.wholeMatch(of: /(?:(?:ky|gy|sh|ch|ts|ny|hy|by|py|my|ry|[kstnhmyrwgzdbpjf])?k?[aiueoāīūēō]+n?)+/) != nil }) > 0.85 * Double(words.count) ? 1 : 2
    }
    /// What to hide: songs, albums and artists with nothing else to show, and playlists that are nearly all Asian.
    public static func sort(_ songs: [Song], _ lists: [(String, [String])], _ heard: [String: Int]) -> (Set<String>, Set<String>) {
        var votes: [String: (Int, Int)] = [:], tally: [String: (Int, Int, Int)] = [:]
        for s in songs { if let h = heard[s.id], h < 2 { votes[s.artist, default: (0, 0)].0 += h; votes[s.artist]!.1 += 1 }; tally[s.artist, default: (0, 0, 0)].0 += script(s.name + s.album) ? 1 : 0; tally[s.artist]!.1 += genre(s.genres) ? 1 : 0; tally[s.artist]!.2 += 1 }
        var out = Set<String>(), known = Set<String>(), shown = Set<String>()
        for s in songs { let h = heard[s.id] ?? 2, v = votes[s.artist], t = tally[s.artist]!, n = Double(t.2)
            // Too little to go on in the words themselves, so the artist's other songs decide, and without those the tags.
            let hide = script(s.name) || script(s.album) || h == 1 || (h == 2 && (v.map { $0.0 * 2 >= $0.1 } ?? (script(s.artist) || genre(s.genres) || Double(t.0) >= 0.3 * n || Double(t.1) >= 0.4 * n)))
            let up = [s.albumId].compactMap { $0 } + s.people; known.insert(s.id); known.formUnion(up); if hide { out.insert(s.id) } else { shown.formUnion(up) } }
        let gone = out; out.formUnion(known.subtracting(shown).subtracting(songs.map(\.id)))
        for (id, l) in lists { known.insert(id); let c = l.count { gone.contains($0) }; if c > 0, c * 10 >= l.count * 8 { out.insert(id) } }
        return (out, known)
    }
}
