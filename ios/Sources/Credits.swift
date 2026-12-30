import SwiftUI

/// Someone who worked on a song. `id` is there for its artists, who have a page of their own.
public struct Credit: Hashable { public let name: String; public var roles: [String]; public var id: String? }
extension Api {
    public static func keptCredits(_ id: String) -> [Credit]? { Pages.note("credits:" + id).flatMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }.map(readCredits) }
    /// Who made a song, from its tags on your server. Kept on the phone like pages are.
    public static func credits(_ id: String) async throws -> [Credit] {
        let o = try await call("GET", "/Items/\(id)", ["userId": Store.shared.userId]).filter { ["People", "ArtistItems", "AlbumArtists"].contains($0.key) }
        if let d = try? JSONSerialization.data(withJSONObject: o) { Pages.note("credits:" + id, String(decoding: d, as: UTF8.self)) }; return readCredits(o)
    }
    /// One line per person with everything they did. The album's artist comes first, then the other artists, then the rest.
    public static func readCredits(_ o: [String: Any]) -> [Credit] {
        func all(_ k: String) -> [[String: Any]] { o[k] as? [[String: Any]] ?? [] }
        func s(_ d: [String: Any], _ k: String) -> String { d[k] as? String ?? "" }
        var l: [Credit] = []
        func add(_ name: String, _ role: String, _ id: String? = nil) { let n = name.trimmingCharacters(in: .whitespaces); if n.isEmpty { return }
            if let i = l.firstIndex(where: { $0.name.lowercased() == n.lowercased() }) { if !l[i].roles.contains(role) { l[i].roles.append(role) }; l[i].id = l[i].id ?? id } else { l.append(Credit(name: n, roles: [role], id: id)) } }
        let artists = all("ArtistItems"), here = Set(artists.map { s($0, "Id") }); var main = Set(all("AlbumArtists").map { s($0, "Id") }).intersection(here); if main.isEmpty, let a = artists.first { main = [s(a, "Id")] }
        for a in artists.filter({ main.contains(s($0, "Id")) }) + artists.filter({ !main.contains(s($0, "Id")) }) { add(s(a, "Name"), main.contains(s(a, "Id")) ? "Main Artist" : "Artist", s(a, "Id").isEmpty ? nil : s(a, "Id")) }
        // Some files have all their names in one tag.
        for p in all("People") { let role = s(p, "Type"); if !["Artist", "AlbumArtist", ""].contains(role) { for n in s(p, "Name").split(separator: ";") { add(String(n), role) } } }
        return l
    }
}
