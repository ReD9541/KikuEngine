import SwiftUI

/// The mixes on Home. Each is one artist you play a lot plus the artists you play that fit best, and holds songs by those artists only.
/// Who fits comes from the genres of what you play and from who shares your playlists. It is worked out once a day; the songs change daily too.
@MainActor @Observable public final class Mixes {
    public static let shared = Mixes()
    public struct Friend: Codable, Sendable { public let id: String, name: String }
    private struct Saved: Codable { var key = "", list: [Item] = [], with: [String: [Friend]] = [:], genres: [String: Int] = [:] }
    private var saved: Saved
    @ObservationIgnored private var job: Task<Void, Error>?; @ObservationIgnored private var made: [String: [Item]] = [:]
    private init() { saved = UserDefaults.standard.data(forKey: "mixes").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved() }

    private var owner: String { "2|\(Store.shared.userId)|" }
    private var day: String { let c = Calendar.current.dateComponents([.year, .month, .day], from: .now); return "\(c.year!)-\(c.month!)-\(c.day!)" }
    /// Days since 1970 by the clock on the wall, the same number the Android engine uses.
    public nonisolated static var today: Int { Int((Date.now.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT())) / 86_400) }
    /// How often you played songs of each genre, for ordering the genres.
    public var genrePlays: [String: Int] { saved.key.hasPrefix(owner) ? saved.genres : [:] }
    /// Forgets what was being worked out, for when someone else signs in.
    func reset() { job?.cancel(); job = nil; made = [:] }
    public var list: [Item] { saved.key.hasPrefix(owner) ? Asian.shared.keep(saved.list) : [] }
    /// The mix as it is today, for one you opened on an earlier day.
    public func fresh(_ i: Item) -> Item { guard i.type == "Mix", i.id.hasPrefix("mix:"), saved.key.hasPrefix(owner) else { return i }; if let m = saved.list.first(where: { $0.id == i.id }) { return m }; var m = i; m.artist = Self.names(saved.with[String(i.id.dropFirst(4))] ?? []); return m }

    public func refresh() async throws {
        if let job { return try await job.value }; let key = owner + day + Asian.shared.stamp; if saved.key == key { return }
        let t = Task { try await build(key) }; job = t; defer { job = nil }; try await t.value
    }
    private func build(_ key: String) async throws {
        let songs = try await Api.played(); var lists: [[Item]] = []
        let all = try await Api.items("Playlist", limit: 100).filter { 2...200 ~= $0.count }
        for n in stride(from: 0, to: all.count, by: 6) {
            lists += try await withThrowingTaskGroup(of: [Item].self) { g in for p in all[n..<min(n + 6, all.count)] { g.addTask { try await Api.playlistSongs(p.id) } }; return try await g.reduce(into: []) { $0.append($1) } }
        }
        let got = lists, today = Self.today, (with, best) = await Task.detached { Self.match(songs, got, day: today) }.value
        // One at a time, because the server leaves some artists out when asked for several.
        var faces: [Item] = []; for id in best { faces.append(try await Api.item(id)) }
        let list = faces.map { a in var m = Item(id: "mix:" + a.id, name: a.name + " mix", type: "Mix", artist: Self.names(with[a.id]!), imageId: a.imageId ?? songs.first { $0.artistId == a.id }?.imageId); m.tag = a.imageId != nil ? a.tag : songs.first { $0.artistId == a.id }?.tag; return m }
        guard key.hasPrefix(owner) else { return }
        try Task.checkCancellation(); guard key.hasPrefix(owner) else { return }
        var genres: [String: Int] = [:]; for s in songs { for g in s.genres { genres[g, default: 0] += s.plays } }
        saved = Saved(key: key, list: list, with: with, genres: genres); made = [:]; UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "mixes")
    }
    private static func names(_ f: [Friend]) -> String { let n = f.map(\.name); return n.isEmpty ? "" : "With " + (n.count == 1 ? n[0] : n.dropLast().joined(separator: ", ") + " and " + n.last!) }

    /// The artists that go with each artist, and the four to make mixes for on that day, taken in turn from the ones you play most.
    public nonisolated static func match(_ songs: [Item], _ lists: [[Item]], day: Int) -> ([String: [Friend]], [String]) {
        var name: [String: String] = [:], plays: [String: Int] = [:], count: [String: Int] = [:], tagged: [String: Double] = [:], tags: [String: [String: Double]] = [:]
        for s in songs { guard let a = s.artistId, !s.artist.lowercased().hasPrefix("various") else { continue }
            if name[a] == nil { name[a] = s.main }; plays[a, default: 0] += s.plays; count[a, default: 0] += 1
            let g = words(s.genres); if !g.isEmpty { tagged[a, default: 0] += 1; for t in g { tags[a, default: [:]][t, default: 0] += 1 } } }
        // A genre that few artists share says more than one that many do.
        var common: [String: Double] = [:]; for t in tags.values { for k in t.keys { common[k, default: 0] += 1 } }; let total = Double(name.count)
        var look: [String: [String: Double]] = [:]; for (a, t) in tags { look[a] = t.reduce(into: [:]) { $0[$1.key] = $1.value / tagged[a]! * log(1 + total / common[$1.key]!) } }
        let size = look.mapValues { sqrt($0.values.reduce(0) { $0 + $1 * $1 }) }
        // Being together in a short playlist says more than in a long one.
        var near: [String: [String: Double]] = [:]
        for l in lists { let on = Set(l.compactMap(\.artistId)).filter { name[$0] != nil }; let all = Double(Set(l.compactMap(\.artistId)).count); for a in on { for b in on { near[a, default: [:]][b, default: 0] += 1 / all } } }
        var out: [String: [Friend]] = [:]
        for a in name.keys { guard let x = look[a], size[a]! > 0 else { continue }
            var found: [(Double, String)] = []
            for b in name.keys where b != a && plays[b]! >= 3 && count[b]! >= 2 { guard let y = look[b], size[b]! > 0 else { continue }
                let same = x.reduce(0) { $0 + $1.value * (y[$1.key] ?? 0) } / (size[a]! * size[b]!); if same < 0.1 { continue }
                let together = (near[a]?[b] ?? 0) / max(1e-9, sqrt((near[a]?[a] ?? 0) * (near[b]?[b] ?? 0)))
                found.append(((same * tagged[b]! / (tagged[b]! + 2) + together) * (1 + 0.1 * log(1 + Double(plays[b]!))), b)) }
            let top = found.sorted { ($0.0, $1.1) > ($1.0, $0.1) }.prefix(3); if !top.isEmpty { out[a] = top.map { Friend(id: $0.1, name: name[$0.1]!) } } }
        return (out, daily(Array(name.keys.filter { out[$0] != nil && count[$0]! >= 5 }.sorted { (plays[$0]!, $1) > (plays[$1]!, $0) }.prefix(24)), day, 4))
    }
    /// Genre tags come written in many ways, so "Hip-Hop", "Rap" and "Hip Hop" count as one.
    public nonisolated static func words(_ g: [String]) -> Set<String> {
        var o = Set<String>()
        for r in g { let t = r.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "/", with: " ").trimmingCharacters(in: .whitespaces)
            // Jellyfin splits "R&B" into "R" and "B".
            if ["", "b", "other", "unknown", "music", "asian music", "misc"].contains(t) { continue }; if t == "r" { o.insert("r&b"); continue }; if t.hasSuffix(" r") { o.insert("r&b"); o.insert(t + "&b"); continue }
            if t.hasPrefix("rap") || t.contains("hip hop") { o.insert("hip hop") }; o.insert(t) }
        return o
    }

    /// Fifty songs or fewer: twenty by the artist and ten by each of the others, spread evenly. nil when nothing is known about the artist.
    public func songs(_ artist: String) async throws -> [Item]? {
        do { try await refresh() } catch { if !saved.key.hasPrefix(owner) { throw error } }
        guard let f = saved.with[artist] else { return nil }; let d = day, k = d + Asian.shared.stamp + artist; if let m = made[k] { return m }
        var all: [(Double, Item)] = [], had = Set<String>()
        for (n, id) in ([artist] + f.map(\.id)).enumerated() {
            let l = Self.pick(try await Api.items("Audio", sort: "PlayCount,SortName", desc: true, limit: 500, artist: id).filter { !had.contains($0.id) }, d + artist, n == 0 ? 20 : 10); had.formUnion(l.map(\.id))
            for (i, s) in l.enumerated() { all.append(((Double(i) + 0.5) / Double(l.count) + Double(n) * 1e-6, s)) }
        }
        let m = all.sorted { $0.0 < $1.0 }.map(\.1); made[k] = m; return m
    }
    /// A different choice each day that leans to songs you play. Live and other versions of the same song count as one.
    public nonisolated static func pick(_ l: [Item], _ seed: String, _ n: Int) -> [Item] {
        var seen = Set<String>()
        let once = l.filter { s in let full = s.name.lowercased(), short = full.components(separatedBy: CharacterSet(charactersIn: "([")).first!.trimmingCharacters(in: .whitespaces); return (s.ms == 0 || s.ms >= 60_000) && seen.insert(short.isEmpty ? full : short).inserted }
        return Array(once.map { s in (pow(chance(seed + s.id), 1 / Double(1 + min(4, Int.bitWidth - s.plays.leadingZeroBitCount))), s) }.sorted { ($0.0, $0.1.id) > ($1.0, $1.1.id) }.prefix(n).map(\.1))
    }
    nonisolated private static func chance(_ s: String) -> Double { var h: UInt32 = 2_166_136_261; for b in s.utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }; h ^= h >> 16; h = h &* 0x85EBCA6B; h ^= h >> 13; h = h &* 0xC2B2AE35; h ^= h >> 16; return (Double(h) + 0.5) / 4_294_967_296 }
}
