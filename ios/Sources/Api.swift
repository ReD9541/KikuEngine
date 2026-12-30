import SwiftUI
import Security
import Network

/// A song, album, artist, playlist or genre. `entryId` is a song's place in a playlist.
public struct Item: Codable, Identifiable, Hashable {
    public var id = ""; public var name = ""; public var type = ""; public var artist = ""; public var album = ""; public var container = ""
    public var artistId: String?; public var albumId: String?; public var imageId: String?; public var entryId: String?
    public var year: Int?; public var gain: Double?
    public var ms = 0.0; public var track = 0; public var disc = 1; public var count = 0; public var liked = false; public var genres: [String] = []; public var plays = 0
    /// The day it came out, as 2017-04-14.
    public var date: String?
    /// Set only in the queue: a number of its own, and whether you added it by hand.
    public var uid = 0; public var manual = false
    /// Which version of its picture the server has, so a changed cover is fetched again and an unchanged one never is.
    public var tag: String?
    /// The first artist's own name. `artist` lists them all with commas, and some names have a comma of their own.
    public var lead: String?; public var main: String { lead ?? artist.components(separatedBy: ", ")[0] }

    public init(id: String, name: String, type: String, artist: String = "", imageId: String? = nil, count: Int = 0, lead: String? = nil) { self.lead = lead; self.count = count; self.id = id; self.name = name; self.type = type; self.artist = artist; self.imageId = imageId }
    /// Reads songs saved by older versions too, where some fields don't exist yet.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self); func s(_ k: CodingKeys) -> String { (try? c.decode(String.self, forKey: k)) ?? "" }; func o(_ k: CodingKeys) -> String? { try? c.decode(String.self, forKey: k) }; func n(_ k: CodingKeys) -> Int { (try? c.decode(Int.self, forKey: k)) ?? 0 }
        id = try c.decode(String.self, forKey: .id); name = s(.name); type = s(.type); artist = s(.artist); album = s(.album); container = s(.container)
        artistId = o(.artistId); albumId = o(.albumId); imageId = o(.imageId); entryId = o(.entryId); year = try? c.decode(Int.self, forKey: .year); gain = try? c.decode(Double.self, forKey: .gain)
        ms = (try? c.decode(Double.self, forKey: .ms)) ?? 0; track = n(.track); disc = max(1, n(.disc)); count = n(.count); liked = (try? c.decode(Bool.self, forKey: .liked)) ?? false
        genres = (try? c.decode([String].self, forKey: .genres)) ?? []; plays = n(.plays); manual = (try? c.decode(Bool.self, forKey: .manual)) ?? false; tag = o(.tag); lead = o(.lead)
    }
    public init(_ o: [String: Any]) {
        id = o["Id"] as? String ?? ""; name = o["Name"] as? String ?? ""; type = o["Type"] as? String ?? ""
        let people = (o["ArtistItems"] as? [[String: Any]]).flatMap { $0.isEmpty ? nil : $0 } ?? o["AlbumArtists"] as? [[String: Any]] ?? []
        artist = people.compactMap { $0["Name"] as? String }.joined(separator: ", "); if artist.isEmpty { artist = o["AlbumArtist"] as? String ?? "" }
        artistId = people.first?["Id"] as? String; lead = people.first?["Name"] as? String; album = o["Album"] as? String ?? ""; albumId = o["AlbumId"] as? String
        date = (o["PremiereDate"] as? String).map { String($0.prefix(10)) }; year = o["ProductionYear"] as? Int; gain = o["NormalizationGain"] as? Double; ms = (o["RunTimeTicks"] as? Double ?? 0) / 10_000
        track = o["IndexNumber"] as? Int ?? 0; disc = o["ParentIndexNumber"] as? Int ?? 1; count = o["ChildCount"] as? Int ?? 0
        liked = (o["UserData"] as? [String: Any])?["IsFavorite"] as? Bool ?? false; container = (o["Container"] as? String ?? "").components(separatedBy: ",")[0]
        entryId = o["PlaylistItemId"] as? String; genres = o["Genres"] as? [String] ?? []; plays = (o["UserData"] as? [String: Any])?["PlayCount"] as? Int ?? 0
        imageId = o["AlbumPrimaryImageTag"] is String && albumId != nil ? albumId : (o["ImageTags"] as? [String: Any])?["Primary"] != nil ? id : nil
        tag = (albumId != nil ? o["AlbumPrimaryImageTag"] as? String : nil) ?? (o["ImageTags"] as? [String: Any])?["Primary"] as? String
    }
    public var kind: String {
        switch type {
        case "MusicArtist": "Artist"
        case "Playlist", "Liked", "Saved": count > 0 ? "Playlist • " + tally(count) : "Playlist"
        case "MusicGenre", "Genre": "Genre"
        case "MusicAlbum": artist.isEmpty ? "Album" : artist
        default: artist
        }
    }
    /// The same, with the type in front, for lists that mix types.
    /// "14 Apr 2017", or only the year when the server doesn't know the day: it says 1 January then.
    public var released: String? {
        if let date, !date.hasSuffix("-01-01"), let d = try? Date(date, strategy: .iso8601.year().month().day()) { var s = Date.FormatStyle.dateTime.day().month(.abbreviated).year(); s.timeZone = .gmt; return d.formatted(s) }
        return year.map(String.init)
    }
    public var tagged: String { type == "MusicAlbum" ? (artist.isEmpty ? "Album" : "Album • " + artist) : type == "Audio" ? "Song • " + artist : kind }
}
public struct LyricLine: Hashable, Codable { public let ms: Double?; public let text: String }
public struct ApiError: LocalizedError { public let code: Int; public var text = ""; public init(code: Int, text: String = "") { self.code = code; self.text = text }; public var errorDescription: String? { !text.isEmpty ? text : code == 401 ? "Not signed in" : "The server answered \(code)" } }

/// Sign-in and settings. The token is kept in the Keychain.
@Observable public final class Store {
    public static let shared = Store()
    private let d = UserDefaults.standard
    /// While one person's settings are put in place, so nothing is saved or acted on.
    @ObservationIgnored private var loading = false
    private func keep(_ k: String, _ v: Any?) { if !loading { d.set(v, forKey: Engine.key(k)) } }
    public var token: String?; public var userId: String; public var userName: String; public var servers: [String]; public var base: String
    public private(set) var deviceId: String
    /// Which server Kiku is talking to, or nil when none answers.
    public var online: String?
    public var gapless: Bool { didSet { keep("gapless", gapless); if gapless != oldValue { changed("gapless") } } }
    public var wifiOnly: Bool { didSet { keep("wifiOnly", wifiOnly) } }
    public var crossfade: Int { didSet { keep("crossfade", crossfade); if crossfade != oldValue { changed("crossfade") } } }
    /// In kbps; 0 means the original file.
    public var homeKbps: Int { didSet { keep(Engine.folder == nil ? "home" : "kbps", homeKbps); if homeKbps != oldValue { changed("home") }; if !loading { Playback.shared.refresh() } } }
    public var awayKbps: Int { didSet { keep("away", awayKbps); if !loading { Playback.shared.refresh() } } }
    public var lookId: String { didSet { keep("look", lookId) } }
    /// "auto", "day" or "night", for the themes that have both. Auto follows the iPhone's dark mode, kept in `phoneDark`.
    public var tone: String { didSet { keep("tone", tone) } }
    #if os(iOS)
    public var phoneDark = UITraitCollection.current.userInterfaceStyle == .dark
    #else
    public var phoneDark = false
    #endif
    /// Simple on/off settings: keep going with similar songs, use less mobile data, download what you like, show lyrics on the player, stay awake for them, let other devices play here, and leave no trace of what you play.
    public var endless: Bool { didSet { keep("endless", endless); if endless != oldValue { changed("endless") }; if endless, !loading { Playback.shared.grow() } } }
    public var saver: Bool { didSet { keep("saver", saver); if !loading { Playback.shared.refresh() } } }
    public var likedOffline: Bool { didSet { keep("likedOffline", likedOffline) } }
    public var lyrics: Bool { didSet { keep("lyrics", lyrics) } }
    public var awake: Bool { didSet { keep("awake", awake) } }
    public var shared: Bool { didSet { keep("shared", shared) } }
    /// Whether this device joins the music of your other devices, or always plays its own.
    public var together: Bool { didSet { keep("together", together) } }
    public var quiet: Bool { didSet { keep("quiet", quiet) } }
    public var startTab: String { didSet { keep("startTab", startTab) } }
    /// What this phone is called in the list of devices.
    public var deviceName: String { didSet { keep("name", deviceName) } }
    /// Goes up when Kiku moves to another of the server's addresses.
    public var moves = 0
    /// What to stream at, in kbps; 0 means the original file.
    @MainActor public var rate: Int {
        let away = Engine.folder == nil ? awayKbps : homeKbps // An app with its own sign-ins has only one quality setting.
        return !Net.shared.metered ? homeKbps : saver ? (away == 0 ? 96 : min(away, 96)) : away
    }
    /// The address that answered last, tried first the next time Kiku opens.
    public func reach(_ u: String) { if base != u { base = u; moves += 1; if Engine.folder == nil { d.set(u, forKey: "base") } } }
    /// What you opened last, newest first.
    public var recents: [Item] { didSet { keep("recents", try? JSONEncoder().encode(recents)) } }
    public var level: Bool { didSet { keep("level", level); if level != oldValue { changed("level") }; if !loading { Playback.shared.applyLevel() } } }
    private func at(_ k: String) -> Int { d.integer(forKey: Engine.key("at." + k)) }
    @ObservationIgnored private var adopting = false
    /// Later than the change before it, even when that came from a device whose clock runs ahead.
    private func changed(_ k: String) { if adopting || loading { return }; d.set(max(Int(Date.now.timeIntervalSince1970 * 1000), at(k) + 1), forKey: Engine.key("at." + k)); Task { @MainActor in Connect.shared.tellSettings() } }
    /// The settings that are the same on all your devices. Mobile data quality and data saver aren't: what suits one device could cost money on another.
    var marks: [String: Shared.Mark] {
        let all: [String: NSNumber] = ["home": NSNumber(value: homeKbps), "crossfade": NSNumber(value: crossfade), "gapless": NSNumber(value: gapless), "level": NSNumber(value: level), "endless": NSNumber(value: endless)]
        return Dictionary(uniqueKeysWithValues: all.map { ($0, Shared.Mark(value: $1, at: at($0))) })
    }
    /// Takes over settings that were changed on another device.
    func adopt(_ new: [String: Shared.Mark]) {
        adopting = true; defer { adopting = false }
        for (k, m) in new { let v = m.value
            if marks[k]?.value != v { switch k { case "home": homeKbps = v.intValue; case "crossfade": crossfade = v.intValue; case "gapless": gapless = v.boolValue; case "level": level = v.boolValue; case "endless": endless = v.boolValue; default: break } }
            d.set(m.at, forKey: Engine.key("at." + k)) }
    }
    private init() {
        let id = d.string(forKey: "device") ?? UUID().uuidString; deviceId = id; d.set(id, forKey: "device")
        servers = (d.stringArray(forKey: "servers") ?? Engine.servers).filter(Self.usable); base = ""
        userId = d.string(forKey: "userId") ?? ""; userName = d.string(forKey: "userName") ?? ""
        level = d.object(forKey: "level") as? Bool ?? true; gapless = d.object(forKey: "gapless") as? Bool ?? true; wifiOnly = d.object(forKey: "wifiOnly") as? Bool ?? true
        crossfade = d.object(forKey: "crossfade") as? Int ?? 6; homeKbps = d.integer(forKey: "home"); awayKbps = d.integer(forKey: "away"); let old = d.string(forKey: "look") ?? "kiku"; lookId = old == "kiku" ? "neutral" : old; tone = d.string(forKey: "tone") ?? (old == "kiku" ? "night" : old == "haruki" ? "day" : "auto"); // The old black look became Neutral at night, and Haruki used to have only its day colours.
        startTab = d.string(forKey: "startTab") ?? "Home"; deviceName = d.string(forKey: "name") ?? DEVICE
        endless = d.object(forKey: "endless") as? Bool ?? true; saver = d.bool(forKey: "saver"); likedOffline = d.bool(forKey: "likedOffline"); lyrics = d.object(forKey: "lyrics") as? Bool ?? true; awake = d.object(forKey: "awake") as? Bool ?? true; shared = d.object(forKey: "shared") as? Bool ?? true; together = d.object(forKey: "together") as? Bool ?? true; quiet = d.bool(forKey: "quiet")
        recents = d.data(forKey: "recents").flatMap { try? JSONDecoder().decode([Item].self, from: $0) } ?? []
        token = Engine.folder == nil ? Self.key(nil) : nil; base = d.string(forKey: "base").flatMap { servers.contains($0) ? $0 : nil } ?? servers.first ?? ""
    }
    private func load() {
        func get<V>(_ k: String, _ v: V) -> V { d.object(forKey: Engine.key(k)) as? V ?? v }
        level = get("level", true); gapless = get("gapless", true); wifiOnly = get("wifiOnly", true); crossfade = get("crossfade", 6); homeKbps = get("kbps", 0); endless = get("endless", true)
        saver = get("saver", true); likedOffline = get("likedOffline", false); shared = get("shared", true); together = get("together", true); quiet = get("quiet", false)
        recents = d.data(forKey: Engine.key("recents")).flatMap { try? JSONDecoder().decode([Item].self, from: $0) } ?? []
    }
    /// For an app that signs people in itself (see `Engine.folder`): puts one person's sign-in, settings and downloads in place.
    @MainActor public func enter(user: String, name: String, token: String?, base: String, servers: [String], device: String, deviceName: String) {
        precondition(Engine.folder != nil)
        Mixes.shared.reset(); Connect.shared.reset()
        loading = true; defer { loading = false }
        userId = user; userName = name; deviceId = device; self.deviceName = deviceName; self.servers = servers; self.base = base; self.token = token
        load(); Asian.shared.load(); Downloads.shared.load()
    }
    /// Someone is done: their music stops, and nothing of theirs goes on by itself.
    @MainActor public func leave() {
        precondition(Engine.folder != nil)
        Downloads.shared.stop(); Playback.shared.clear(); Connect.shared.reset(); Asian.shared.stop(); Mixes.shared.reset(); token = nil
    }
    private static func usable(_ u: String) -> Bool { guard let c = URL(string: u, encodingInvalidCharacters: false).flatMap({ URLComponents(url: $0, resolvingAgainstBaseURL: false) }) else { return false }; return ["http", "https"].contains(c.scheme?.lowercased()) && !(c.host ?? "").isEmpty }
    /// Saves the addresses, or says which one can't be right and leaves everything as it was. The one in use changes once a new one answers.
    public func setServers(_ s: String) -> String? {
        let new = s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { var u = $0.contains("://") ? $0 : "http://" + $0; while u.hasSuffix("/") { u.removeLast() }; return u }
        if let bad = new.first(where: { !Self.usable($0) }) { return "“\(bad)” isn't a web address. Check it for spaces or typing mistakes." }
        if new.isEmpty { return "Type at least one address." }
        servers = new; d.set(servers, forKey: "servers"); return nil
    }
    /// Stops using an address that is no longer saved, even when none of the new ones answers.
    public func settle() { if !servers.contains(base) { base = servers.first ?? "" } }
    public func signIn(_ t: String, _ id: String, _ name: String) { marks.keys.forEach { d.removeObject(forKey: Engine.key("at." + $0)) } // What was changed for another account isn't sent to this one's devices.
        userId = id; userName = name; d.set(id, forKey: "userId"); d.set(name, forKey: "userName"); _ = Self.key(t); token = t }
    public func signOut() { _ = Self.key(""); token = nil; recents = []; quiet = false; likedOffline = false }
    public func seen(_ i: Item) { if quiet { return }; recents = Array(([i] + recents.filter { $0.id != i.id }).prefix(60)) }
    /// Gives recently opened things the picture the server has now: it can be added or changed after you opened them.
    public func repaint(_ now: [Item]) {
        var new = recents; for n in now { if n.imageId != nil, let i = new.firstIndex(where: { $0.id == n.id }) { new[i].imageId = n.imageId; new[i].tag = n.tag } }
        if new != recents { recents = new }
    }
    public func forget(_ id: String) { recents.removeAll { $0.id == id } }
    /// nil reads the token, "" deletes it, anything else saves it.
    private static func key(_ new: String?) -> String? {
        if Engine.folder != nil { return new } // The app keeps the sign-ins itself.
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "kiku", kSecAttrAccount: "token"]
        guard let new else { var r: CFTypeRef?; SecItemCopyMatching(q.merging([kSecReturnData: true]) { a, _ in a } as CFDictionary, &r); return (r as? Data).flatMap { String(data: $0, encoding: .utf8) } }
        SecItemDelete(q as CFDictionary)
        if !new.isEmpty { SecItemAdd(q.merging([kSecValueData: Data(new.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { a, _ in a } as CFDictionary, nil) }
        return new
    }
}

/// Whether the phone is on Wi-Fi or paid data. Watching it also moves Kiku between the home and away addresses.
@MainActor public final class Net {
    public static let shared = Net(); public var metered = false; private let watch = NWPathMonitor(); private var job: Task<Void, Never>?
    public func start() { watch.pathUpdateHandler = { p in Task { @MainActor in
        let old = Store.shared.rate; self.metered = p.isExpensive
        // Moving between Wi-Fi and mobile data can change the quality to stream at, even when the address stays the same.
        if Store.shared.rate != old { Playback.shared.refresh() }; guard p.status == .satisfied else { return }
        self.job?.cancel(); self.job = Task { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled, Store.shared.token != nil, await Api.connect() { Downloads.shared.resume(); await Kept.refresh() } }
    } }; watch.start(queue: .main) }
}

/// The parts of Jellyfin's API that Kiku uses. The token travels in a header, never in a URL.
public enum Api {
    public static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    private static func session(_ n: Int) -> URLSession { let c = URLSessionConfiguration.default; c.httpMaximumConnectionsPerHost = n; c.urlCache = nil; return URLSession(configuration: c) }
    public static let net = session(12), pictures = session(8)
    /// A picture is whole when its last bytes are there. The server can send half of one it's still making.
    public static func whole(_ d: Data) -> Bool {
        guard d.count > 100 else { return false }; let b = [UInt8](d.prefix(8)), end = d.suffix(2048)
        if b[0] == 0xFF, b[1] == 0xD8 { return end.range(of: Data([0xFF, 0xD9])) != nil }
        if b[0] == 0x89, b[1] == 0x50 { return end.range(of: Data("IEND".utf8)) != nil }
        if b[0] == 0x52, b[1] == 0x49 { return d.count >= 8 + (0..<4).reduce(0) { $0 + Int(b[4 + $1]) << (8 * $1) } }
        return true
    }
    /// Loads a picture, asking again while only part of it comes. If the last two tries give the same bytes, they are taken as they are.
    public static func picture(_ r: URLRequest) async -> Data? {
        var last = Data()
        for n in 0..<4 {
            if n > 0 { try? await Task.sleep(for: .milliseconds(400 * n)) }; if Task.isCancelled { return nil }
            do {
                let (d, a) = try await pictures.data(for: r); guard (a as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                if whole(d) || n == 3 && !d.isEmpty && d == last { return d }; last = d
            } catch { if (error as? URLError)?.code != .networkConnectionLost { return nil } }
        }
        return nil
    }
    public static var auth: String {
        let s = Store.shared, name = String(s.deviceName.unicodeScalars.filter { 32...126 ~= $0.value && $0 != "\"" }.map(Character.init)); let t = s.token.map { ", Token=\"\($0)\"" } ?? ""
        return "MediaBrowser Client=\"Kiku\", Device=\"\(name.trimmingCharacters(in: .whitespaces).isEmpty ? DEVICE : name)\", DeviceId=\"\(s.deviceId)\", Version=\"\(version)\"\(t)"
    }
    /// Uses the first saved address that answers: home first, then the away one.
    @MainActor private static var looking = false
    /// An answer came although the server was thought to be gone, so say it's back.
    @MainActor private static func back() { if Store.shared.online == nil, Store.shared.token != nil, !looking { looking = true; Task { _ = await connect() } } }
    @MainActor public static func connect() async -> Bool {
        looking = true; defer { looking = false }
        let urls = Store.shared.servers, old = Store.shared.base
        let ok = await withTaskGroup(of: (Int, String?).self) { g in
            for (n, u) in urls.enumerated() { g.addTask {
                guard let url = URL(string: u + "/System/Info/Public") else { return (n, nil) }
                guard let (d, r) = try? await net.data(for: URLRequest(url: url, timeoutInterval: 3)), (r as? HTTPURLResponse)?.statusCode == 200 else { return (n, nil) }
                return (n, ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["ServerName"] as? String ?? "your server")
            } }
            // Once one address answers, the ones listed before it get a moment more, not the full wait.
            var ok: [Int: String] = [:]; var timed = false
            for await (n, name) in g {
                if n < 0 { break }; guard let name else { continue }; ok[n] = name
                if n == 0 { break }; if !timed { timed = true; g.addTask { try? await Task.sleep(for: .seconds(0.7)); return (-1, nil) } }
            }
            g.cancelAll(); return ok
        }
        guard !Task.isCancelled else { return false }
        if let n = ok.keys.min() { Store.shared.reach(urls[n]); Store.shared.online = "Connected to \(ok[n]!) " + (n == 0 ? "at home" : "away from home") } else { Store.shared.online = nil }
        Store.shared.settle()
        if old != Store.shared.base { Playback.shared.refresh(); Connect.shared.redial() }
        return !ok.isEmpty
    }
    public static func url(_ path: String, _ q: [String: Any?] = [:]) -> URL {
        var c = URLComponents(string: Store.shared.base + path) ?? URLComponents()
        let items = q.compactMap { k, v in v.map { URLQueryItem(name: k, value: "\($0)") } }
        if !items.isEmpty { c.queryItems = items; c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B") }
        return c.url ?? URL(string: "http://invalid")!
    }
    public static func request(_ url: URL, _ method: String = "GET") -> URLRequest { var r = URLRequest(url: url, timeoutInterval: 30); r.httpMethod = method; r.setValue(auth, forHTTPHeaderField: "Authorization"); return r }
    /// Sends a request and gives back the answer. When the server can't be reached it looks for it again first, since the phone may have just left home.
    private static func raw(_ method: String, _ path: String, _ q: [String: Any?] = [:], body: [String: Any]? = nil) async throws -> Data {
        if Pages.only { throw Pages.Missing() }
        func once() async throws -> Data {
            var r = request(url(path, q), method)
            if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            let (d, a) = try await net.data(for: r); let code = (a as? HTTPURLResponse)?.statusCode ?? 0
            guard 200..<300 ~= code else { throw ApiError(code: code) }; await back(); return d
        }
        let was = Store.shared.base
        do { return try await once() } catch let e as URLError where e.code != .cancelled && method == "GET" { if Store.shared.base == was { _ = await connect() }; if Store.shared.base == was || Task.isCancelled { throw e }; return try await once() }
    }
    @discardableResult public static func call(_ method: String, _ path: String, _ q: [String: Any?] = [:], body: [String: Any]? = nil) async throws -> [String: Any] {
        let d = try await raw(method, path, q, body: body) // On its own line: inside the `try?` below, a request that failed would pass for an empty answer.
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }
    /// Leaves out what is excluded in the settings, unless `every` says otherwise.
    private static func list(_ path: String, _ q: [String: Any?], keep: Bool = true, every: Bool = false) async throws -> [Item] { let l = try await all(path, q, keep: keep); return every ? l : Asian.shared.keep(l) }
    private static func all(_ path: String, _ q: [String: Any?], keep: Bool) async throws -> [Item] {
        let key = me + path + "?" + q.compactMap { k, v in v.map { "\(k)=\($0)" } }.sorted().joined(separator: "&")
        if Pages.only { return try await Pages.read(key) }
        let d = try await raw("GET", path, q), items = try Pages.parse(d); if keep { Pages.keep(key, d, items) }; return items
    }
    private static var me: String { Store.shared.userId }

    public static func login(_ name: String, _ pw: String) async throws { signedIn(try await call("POST", "/Users/AuthenticateByName", body: ["Username": name, "Pw": pw])) }
    public static func quickStart() async throws -> (String, String) { let o = try await call("POST", "/QuickConnect/Initiate"); return (o["Code"] as? String ?? "", o["Secret"] as? String ?? "") }
    public static func quickReady(_ s: String) async throws -> Bool { try await call("GET", "/QuickConnect/Connect", ["secret": s])["Authenticated"] as? Bool ?? false }
    public static func quickFinish(_ s: String) async throws { signedIn(try await call("POST", "/Users/AuthenticateWithQuickConnect", body: ["Secret": s])) }
    private static func signedIn(_ o: [String: Any]) { guard let t = o["AccessToken"] as? String, let u = o["User"] as? [String: Any] else { return }; Store.shared.signIn(t, u["Id"] as? String ?? "", u["Name"] as? String ?? "") }

    public static func items(_ type: String, sort: String = "SortName", desc: Bool = false, limit: Int = 50, start: Int = 0, search: String? = nil, filters: String? = nil, parent: String? = nil, artist: String? = nil, albumArtist: String? = nil, genre: String? = nil, every: Bool = false) async throws -> [Item] {
        do { return try await list("/Items", ["userId": me, "recursive": true, "includeItemTypes": type, "sortBy": sort, "sortOrder": desc ? "Descending" : "Ascending", "limit": limit, "startIndex": start, "searchTerm": search, "filters": filters, "parentId": parent, "artistIds": artist, "albumArtistIds": albumArtist, "genreIds": genre, "fields": type.contains("Playlist") ? "ChildCount" : filters == "IsFavorite" ? "Genres" : nil, "enableTotalRecordCount": false, "enableImageTypes": "Primary", "imageTypeLimit": 1], keep: search == nil && !sort.contains("Random"), every: every) }
        catch let e as Pages.Missing { guard filters == nil, genre == nil, start == 0, let l = try await Kept.answer(type, search: search, parent: parent, artist: artist, albumArtist: albumArtist, limit: limit) else { throw e }; return every ? l : Asian.shared.keep(l) }
    }
    public static func artists(search: String? = nil, limit: Int = 100, start: Int = 0, liked: Bool? = nil, every: Bool = false) async throws -> [Item] { if Pages.only, let search { return Kept.search(try await artists(limit: ARTISTS, every: every), search, limit) }; return try await list("/Artists/AlbumArtists", ["userId": me, "searchTerm": search, "limit": limit, "startIndex": start, "sortBy": "SortName", "isFavorite": liked, "enableImageTypes": "Primary", "imageTypeLimit": 1], keep: search == nil, every: every) }
    public static func genres() async throws -> [Item] { try await list("/MusicGenres", ["userId": me, "sortBy": "SortName", "limit": 60]) }
    /// Everything of one kind, for the library kept on the phone.
    public static func everything(_ type: String) async throws -> [Item] { try await list("/Items", ["userId": me, "recursive": true, "includeItemTypes": type, "sortBy": "SortName", "limit": 100_000, "fields": "Genres", "enableTotalRecordCount": false, "enableImageTypes": "Primary", "imageTypeLimit": 1], every: true) }
    public static func item(_ id: String) async throws -> Item { let l: [Item]; do { l = try await list("/Items/\(id)", ["userId": me], every: true) } catch let e as Pages.Missing { guard let i = try await Kept.one(id) else { throw e }; return i }
        guard let i = l.first else { throw ApiError(code: 404) }; return i }
    public static func byIds(_ ids: [String]) async throws -> [Item] { if ids.isEmpty { return [] }; var got: [String: Item] = [:]; for n in stride(from: 0, to: ids.count, by: 100) { for i in try await list("/Items", ["userId": me, "ids": ids[n..<min(n + 100, ids.count)].joined(separator: ",")], every: true) { got[i.id] = i } }; return ids.compactMap { got[$0] } }
    public static func logout() async { _ = try? await call("POST", "/Sessions/Logout") }
    public static func mix(_ id: String) async throws -> [Item] { try await list("/Items/\(id)/InstantMix", ["userId": me, "limit": 60], keep: false) }
    /// Songs by this artist and the ones that go with it. Jellyfin's own mix is only a shuffle of a genre, so it is kept for artists you never played.
    public static func artistMix(_ id: String) async throws -> [Item] { if let l = try await Mixes.shared.songs(id) { return l }; return try await mix(id) }
    /// What you play most, with genres.
    public static func played() async throws -> [Item] { try await list("/Items", ["userId": me, "recursive": true, "includeItemTypes": "Audio", "sortBy": "PlayCount", "sortOrder": "Descending", "limit": 1000, "filters": "IsPlayed", "fields": "Genres", "enableTotalRecordCount": false, "enableImageTypes": "Primary", "imageTypeLimit": 1], keep: false) }
    public static func playlistSongs(_ id: String, every: Bool = false) async throws -> [Item] { try await list("/Playlists/\(id)/Items", ["userId": me], keep: false, every: every) }
    /// The whole library with what is needed to tell its language.
    public static func everySong() async throws -> [Asian.Song] { (try await call("GET", "/Items", ["userId": me, "recursive": true, "includeItemTypes": "Audio", "limit": 100_000, "fields": "Genres", "enableTotalRecordCount": false, "enableImages": false, "enableUserData": false])["Items"] as? [[String: Any]] ?? []).map { o in let i = Item(o)
        return Asian.Song(id: i.id, name: i.name, album: i.album, artist: i.main, albumId: i.albumId, artistId: i.artistId, people: ["ArtistItems", "AlbumArtists"].flatMap { (o[$0] as? [[String: Any]] ?? []).compactMap { $0["Id"] as? String } }, genres: i.genres, words: o["HasLyrics"] as? Bool ?? false) } }
    /// A song's words as plain text, or nothing when the server has none.
    public static func words(_ id: String) async throws -> String { do { return (try await call("GET", "/Audio/\(id)/Lyrics")["Lyrics"] as? [[String: Any]] ?? []).compactMap { $0["Text"] as? String }.joined(separator: "\n") } catch is ApiError { return "" } }
    public static func similar(_ id: String) async throws -> [Item] { try await list("/Artists/\(id)/Similar", ["userId": me, "limit": 12]) }
    public static func tracks(_ i: Item, every: Bool = false) async throws -> [Item] {
        switch i.type {
        case "Audio": [i]
        case "Playlist": try await list("/Playlists/\(i.id)/Items", ["userId": me], every: every)
        case "Liked": try await items("Audio", limit: 3000, filters: "IsFavorite", every: every)
        case "Saved": await Downloads.shared.sorted
        case "Mix": switch i.id { case "surprise": try await items("Audio", sort: "Random", limit: 100); case "forgotten": try await items("Audio", sort: "DatePlayed", limit: 60, filters: "IsPlayed"); default: try await artistMix(String(i.id.dropFirst(4))) }
        case "MusicArtist": try await items("Audio", sort: "Album,ParentIndexNumber,IndexNumber", limit: 500, artist: i.id)
        case "MusicGenre", "Genre": try await items("Audio", sort: "Random", limit: 200, genre: i.id)
        default: try await items("Audio", sort: "ParentIndexNumber,IndexNumber,SortName", limit: 500, parent: i.id)
        }
    }
    public static func like(_ id: String, _ on: Bool) async throws { try await call(on ? "POST" : "DELETE", "/UserFavoriteItems/\(id)", ["userId": me]) }
    public static func createPlaylist(_ n: String, _ ids: [String] = []) async throws -> String { try await call("POST", "/Playlists", body: ["Name": n, "Ids": ids, "UserId": me, "MediaType": "Audio", "IsPublic": false])["Id"] as? String ?? "" }
    public static func add(_ ids: [String], to p: String) async throws { for i in stride(from: 0, to: ids.count, by: 80) { try await call("POST", "/Playlists/\(p)/Items", ["ids": ids[i..<min(i + 80, ids.count)].joined(separator: ","), "userId": me]) } }
    public static func rename(_ p: String, _ n: String) async throws { try await call("POST", "/Playlists/\(p)", body: ["Name": n]) }
    public static func remove(_ entry: String, from p: String) async throws { try await call("DELETE", "/Playlists/\(p)/Items", ["entryIds": entry]) }
    public static func move(_ entry: String, in p: String, to n: Int) async throws { try await call("POST", "/Playlists/\(p)/Items/\(entry)/Move/\(n)") }
    public static func deletePlaylist(_ p: String) async throws { try await call("DELETE", "/Items/\(p)") }
    @MainActor private static var words: [String: [LyricLine]] = [:]
    private static func lines(_ o: [String: Any]?) -> [LyricLine] { (o?["Lyrics"] as? [[String: Any]] ?? []).map { LyricLine(ms: ($0["Start"] as? Double).map { $0 / 10_000 }, text: $0["Text"] as? String ?? "") } }
    /// The words of a song. When the server's own copy has no timings, `first` gets that copy while a timed one is looked for.
    @MainActor public static func lyrics(_ i: Item, first: @MainActor ([LyricLine]) -> Void = { _ in }) async throws -> [LyricLine] {
        if let w = words[i.id] { return w }; if words.count > 40 { words = [:] }
        // What the phone kept shows at once. The server is still asked, since its copy may have been corrected.
        func kept(_ k: String) -> [LyricLine]? { Pages.note(k + i.id).flatMap { try? JSONDecoder().decode([LyricLine].self, from: Data($0.utf8)) } }
        func keep(_ k: String, _ l: [LyricLine]) { if !l.isEmpty, let d = try? JSONEncoder().encode(l) { Pages.note(k + i.id, String(decoding: d, as: UTF8.self)) } }
        let before = kept("words:"), any = before ?? kept("plain:"); if Pages.only { if let any { return any }; throw Pages.Missing() }; if let before { first(before) }
        var own: [LyricLine] = []
        do { own = lines(try await call("GET", "/Audio/\(i.id)/Lyrics")) } catch let e as ApiError where e.code == 404 {} catch { if let any { return any }; throw error }
        // The server had words for this song before and has none now: they were deleted there, so they go here too, and no others are looked for.
        if !own.isEmpty { Pages.note("own:" + i.id, "1") } else if Pages.note("own:" + i.id) != nil { Pages.note("words:" + i.id, ""); Pages.note("plain:" + i.id, ""); words[i.id] = []; return [] }
        if own.contains(where: { $0.ms != nil }) { words[i.id] = own; if own != before { keep("words:", own) }; return own }
        if let before { words[i.id] = before; return before }
        if !own.isEmpty { keep("plain:", own); first(own) }
        do { var w = try await timed(i); if w == nil, !own.isEmpty { try await Task.sleep(for: .seconds(3)); w = try await timed(i) }; words[i.id] = w ?? own; if let w { keep("words:", w) }; return w ?? own }
        catch is ApiError { words[i.id] = own; return own } catch { return own }
    }
    /// A timed copy from the server's lyrics search, which answers "none" when it is only busy. Only one for a recording of the same length, or the lines would drift.
    @MainActor private static func timed(_ i: Item) async throws -> [LyricLine]? {
        let d = try await raw("GET", "/Audio/\(i.id)/RemoteSearch/Lyrics", [:]), all = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] ?? []
        return all.compactMap { r -> (Double, [LyricLine])? in
            let o = r["Lyrics"] as? [String: Any], long = ((o?["Metadata"] as? [String: Any])?["Length"] as? Double ?? 0) / 10_000, off = long > 0 && i.ms > 0 ? abs(long - i.ms) : 2_999, l = lines(o)
            return off < 3_000 && l.count(where: { $0.ms != nil }) > 1 ? (off, l) : nil
        }.min { $0.0 < $1.0 }?.1
    }
    public static func report(_ what: String, _ id: String, _ ms: Double, _ more: [String: Any] = [:]) async -> Bool {
        (try? await call("POST", "/Sessions/Playing" + what, body: more.merging(["ItemId": id, "PositionTicks": Int(ms * 10_000), "CanSeek": true, "PlayMethod": "DirectPlay"]) { a, _ in a })) != nil }

    // Playing across devices
    public static func sessions() async throws -> [Device] {
        let (d, a) = try await net.data(for: request(url("/Sessions", ["controllableByUserId": me]))); let code = (a as? HTTPURLResponse)?.statusCode ?? 0; guard code == 200 else { throw ApiError(code: code) }
        var seen = Set<String>(); return ((try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] ?? []).filter { $0["SupportsRemoteControl"] as? Bool == true && ($0["PlayableMediaTypes"] as? [String] ?? []).contains("Audio") }.map { Device($0) }.filter { seen.insert($0.id).inserted } }
    public static func controllable() async throws { try await call("POST", "/Sessions/Capabilities/Full", body: ["PlayableMediaTypes": ["Audio"], "SupportedCommands": (Store.shared.shared ? ["SendString", "SetRepeatMode", "SetShuffleQueue"] : [String]()) + (Store.shared.together ? [] : [Device.aloneMark]), "SupportsMediaControl": true]) }
    public static func tell(_ s: String, _ text: String) async throws { try await call("POST", "/Sessions/\(s)/Command", body: ["Name": "SendString", "Arguments": ["String": text]]) }
    static func volume(_ s: String, _ to: Int) async throws { try await call("POST", "/Sessions/\(s)/Command", body: ["Name": "SetVolume", "Arguments": ["Volume": "\(to)"]]) }
    public static func press(_ s: String, _ c: String, _ ms: Double? = nil) async throws { try await call("POST", "/Sessions/\(s)/Playing/\(c)", ["seekPositionTicks": ms.map { Int($0 * 10_000) }]) }
    public static func start(_ s: String, _ ids: [String], _ how: String, _ at: Int = 0, _ ms: Double = 0) async throws { try await call("POST", "/Sessions/\(s)/Playing", ["playCommand": how, "itemIds": ids.joined(separator: ","), "startIndex": at, "startPositionTicks": Int(ms * 10_000)]) }
    /// Covers come in three sizes, so the same one isn't fetched again for every place it's shown.
    @MainActor public static func size(_ px: Int) -> Int { let s = px <= 240 ? 240 : px <= 480 ? 480 : 1000; return Net.shared.metered && Store.shared.saver ? (s == 1000 ? 480 : 240) : s }
    public static func image(_ id: String?, _ px: Int = 480, _ tag: String? = nil) -> URL? { id.map { url("/Items/\($0)/Images/Primary", ["maxWidth": px, "quality": 90, "tag": tag]) } }

    // Your library
    public static func counts() async throws -> (songs: Int, albums: Int, artists: Int) { let o = try await call("GET", "/Items/Counts", ["userId": me]); return (o["SongCount"] as? Int ?? 0, o["AlbumCount"] as? Int ?? 0, o["ArtistCount"] as? Int ?? 0) }
    /// Only the server's owner may ask it to look for new files.
    public static func owner() async throws -> Bool { (try await call("GET", "/Users/Me")["Policy"] as? [String: Any])?["IsAdministrator"] as? Bool ?? false }
    public static func rescan() async throws { try await call("POST", "/Library/Refresh") }
    public static func original(_ id: String) -> URL { url("/Audio/\(id)/stream", ["static": true]) }
    /// Its own play session, or the server stops the song playing when the next one is fetched.
    public static func lossless(_ id: String) -> URL { url("/Audio/\(id)/main.m3u8", ["mediaSourceId": id, "deviceId": Store.shared.deviceId, "playSessionId": UUID().uuidString, "audioCodec": "flac", "segmentContainer": "mp4", "allowAudioStreamCopy": true]) }
    public static func converted(_ id: String, _ kbps: Int) -> URL { url("/Audio/\(id)/main.m3u8", ["mediaSourceId": id, "deviceId": Store.shared.deviceId, "audioCodec": "aac", "audioBitRate": kbps * 1000, "maxAudioChannels": 2, "segmentContainer": "ts"]) }
}

public func tally(_ n: Int) -> String { n == 1 ? "1 song" : "\(n) songs" }
