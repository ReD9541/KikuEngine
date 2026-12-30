import SwiftUI

/// Every song, album and artist in the library, kept on the phone. Search results and song, album and artist pages come from here at once, before the server has answered.
public enum Kept {
    @MainActor private static var busy = false
    /// Once a day on Wi-Fi, whenever the app is opened or reaches the server. The note of the day lies next to the pages, so when the phone clears them it goes too. Pages the server already answered are kept by `Pages` as well.
    @MainActor public static func refresh() async {
        let day = Store.shared.userId + Date.now.formatted(.iso8601.year().month().day()); if busy || Store.shared.token == nil || Store.shared.online == nil || Net.shared.metered || Pages.note("kept") == day { return }
        busy = true; defer { busy = false }
        guard (try? await Api.everything("Audio")) != nil, (try? await Api.everything("MusicAlbum")) != nil, (try? await Api.artists(limit: ARTISTS, every: true)) != nil else { return }
        Pages.note("kept", day)
    }
    private static func has(_ s: String, _ find: String) -> Bool { s.range(of: find, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    /// Names that start with the words come first, then names that have them anywhere, then matches on the artist.
    public static func search(_ l: [Item], _ find: String, _ limit: Int) -> [Item] {
        func rank(_ i: Item) -> Int { i.name.range(of: find, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil ? 0 : has(i.name, find) ? 1 : 2 }
        return Array(l.filter { has($0.name, find) || ($0.type == "Audio" && has($0.artist, find)) }.map { (rank($0), $0) }.sorted { ($0.0, -$0.1.plays) < ($1.0, -$1.1.plays) }.prefix(limit).map(\.1))
    }
    /// What the library kept here says to a question, or nil when it can't tell.
    public static func answer(_ type: String, search s: String?, parent: String?, artist: String?, albumArtist: String?, limit: Int) async throws -> [Item]? {
        guard ["Audio", "MusicAlbum"].contains(type) else { return s == nil ? nil : [] }; let all = try await Api.everything(type)
        if let s { return search(all, s, limit) }
        let l: [Item]
        if let parent { l = all.filter { $0.albumId == parent }.sorted { ($0.disc, $0.track) < ($1.disc, $1.track) } }
        else if let a = artist { l = all.filter { $0.artistId == a }.sorted { $0.plays > $1.plays } }
        else if let a = albumArtist { l = all.filter { $0.artistId == a }.sorted { ($0.year ?? 0) > ($1.year ?? 0) } } else { return nil }
        return l.isEmpty ? nil : Array(l.prefix(limit))
    }
    /// An artist's full name. Songs saved by versions before 2.8.1 only have all names in one line, and "Tyler, The Creator" can't be told from two artists.
    public static func name(_ id: String) async -> String? { (try? await Pages.$only.withValue(true) { try await Api.artists(limit: ARTISTS, every: true) })?.first { $0.id == id }?.name }
    public static func one(_ id: String) async throws -> Item? { if let i = try await Api.everything("MusicAlbum").first(where: { $0.id == id }) { return i }; return try await Api.artists(limit: ARTISTS, every: true).first { $0.id == id } }
}

/// Who an artist is. The text comes from your server; when it has none, from the artist's own Wikipedia article, which is then saved on the server for every device.
public struct About: Codable { public var text = "", when = Date.now
    /// Whether Wikipedia was part of the question. Without it, "nothing known" says little.
    var looked: Bool?
    /// Whether a kept answer still stands. A text may have been changed on the server since, so it is asked again after a day.
    /// "Nothing known" is asked again only once a month, to go easy on Wikipedia.
    var stands: Bool { -when.timeIntervalSinceNow < (text.isEmpty ? 30 : 1) * 86400 && (!text.isEmpty || looked == true || !Engine.looksUp) }
    public static let mark = "\n\nSource: Wikipedia"
    /// Without what is left where the article had a pronunciation: "(; born 1998)" or "The song () turned".
    public var words: String { text.replacingOccurrences(of: Self.mark, with: "").replacing(/\(\s*[;,]\s*/, with: "(").replacing(/\s\(\s*\)/, with: "") }
    public var source: String? { text.hasSuffix(Self.mark) ? "From Wikipedia, CC BY-SA" : nil } }
extension Api {
    public static func about(_ id: String) async throws -> About? {
        let key = "about:" + id, old = keptAbout(id), text = old?.text.isEmpty == false ? old : nil
        if old?.stands == true { return text }
        do { return try await freshAbout(id, key) } catch { if let text { return text }; throw error }
    }
    public static func keptAbout(_ id: String) -> About? { Pages.note("about:" + id).flatMap { try? JSONDecoder().decode(About.self, from: Data($0.utf8)) } }
    private static func freshAbout(_ id: String, _ key: String) async throws -> About? {
        func keep(_ t: String) -> About? { let a = About(text: t, looked: Engine.looksUp); if let d = try? JSONEncoder().encode(a) { Pages.note(key, String(decoding: d, as: UTF8.self)) }; return t.isEmpty ? nil : a }
        func said(_ o: [String: Any]) -> String? { (o["Overview"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
        var o = try await call("GET", "/Items/\(id)", ["userId": Store.shared.userId])
        if let t = said(o) { return keep(t) }
        guard Engine.looksUp, let brainz = (o["ProviderIds"] as? [String: Any])?["MusicBrainzArtist"] as? String else { return keep("") }
        guard let t = try await wikipedia(brainz) else { return keep("") }
        // Only the server's owner may change it. For anyone else the text stays on this phone.
        // Read again right before: Wikipedia takes a while, and saving the older copy would undo what was changed meanwhile.
        o = try await call("GET", "/Items/\(id)", ["userId": Store.shared.userId]); if let t = said(o) { return keep(t) }
        o["Overview"] = t + About.mark; _ = try? await call("POST", "/Items/\(id)", body: o); return keep(t + About.mark)
    }
    /// The opening of the English article about exactly this artist. MusicBrainz's number for the artist leads to it, so it is never someone else with the same name.
    private static func wikipedia(_ brainz: String) async throws -> String? {
        func get(_ host: String, _ q: [String: String]) async throws -> [String: Any] {
            var c = URLComponents(string: "https://\(host)/w/api.php")!; c.queryItems = q.merging(["format": "json"]) { a, _ in a }.map { URLQueryItem(name: $0.key, value: $0.value) }
            var r = URLRequest(url: c.url!, timeoutInterval: 10); r.setValue("Kiku (personal music player)", forHTTPHeaderField: "User-Agent")
            let (d, a) = try await URLSession.shared.data(for: r); guard (a as? HTTPURLResponse)?.statusCode == 200, let o = try JSONSerialization.jsonObject(with: d) as? [String: Any], o["error"] == nil else { throw URLError(.badServerResponse) }; return o }
        func first(_ o: [String: Any], _ k: String) -> [String: Any]? { ((o["query"] as? [String: Any] ?? o)[k] as? [String: Any])?.values.first as? [String: Any] }
        guard brainz.wholeMatch(of: /[0-9a-fA-F-]{36}/) != nil, let q = first(try await get("www.wikidata.org", ["action": "query", "generator": "search", "gsrsearch": "haswbstatement:P434=" + brainz, "gsrlimit": "1"]), "pages")?["title"] as? String else { return nil }
        guard let title = ((first(try await get("www.wikidata.org", ["action": "wbgetentities", "ids": q, "props": "sitelinks", "sitefilter": "enwiki"]), "entities")?["sitelinks"] as? [String: Any])?["enwiki"] as? [String: Any])?["title"] as? String else { return nil }
        let t = (first(try await get("en.wikipedia.org", ["action": "query", "prop": "extracts", "exintro": "1", "explaintext": "1", "titles": title]), "pages")?["extract"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).replacing(/\n+/, with: "\n\n")
        return t.map { About(text: $0).words }?.nilIfEmpty
    }
}
private extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
