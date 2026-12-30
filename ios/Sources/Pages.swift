import SwiftUI
import CryptoKit

/// Answers the server gave before, kept on the phone so a page you've already seen opens at once while a fresh copy loads.
public enum Pages {
    /// Work run with this on reads only what is kept here and never asks the server.
    @TaskLocal public static var only = false
    public struct Missing: Error {}
    private final class Box { let items: [Item]; init(_ i: [Item]) { items = i } }
    nonisolated(unsafe) private static let ready: NSCache<NSString, Box> = { let c = NSCache<NSString, Box>(); c.countLimit = 80; return c }()
    public static let dir = folder("pages"), covers = folder("covers")
    private static func folder(_ n: String) -> URL { let u = URL.cachesDirectory.appending(path: n); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
    private static func file(_ k: String) -> URL { dir.appending(path: Insecure.SHA1.hash(data: Data(k.utf8)).map { String(format: "%02x", $0) }.joined()) }

    public static func parse(_ d: Data) throws -> [Item] {
        guard let o = (try JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [] }
        return o["Items"] != nil ? (o["Items"] as? [[String: Any]] ?? []).map(Item.init) : [Item(o)]
    }
    public static func read(_ k: String) async throws -> [Item] {
        if let b = ready.object(forKey: k as NSString) { return b.items }
        guard let d = try? Data(contentsOf: file(k)), let i = try? parse(d) else { throw Missing() }
        ready.setObject(Box(i), forKey: k as NSString); return i
    }
    public static func keep(_ k: String, _ d: Data, _ items: [Item]) {
        let same = ready.object(forKey: k as NSString)?.items == items; ready.setObject(Box(items), forKey: k as NSString); let f = file(k)
        if same, FileManager.default.fileExists(atPath: f.path) { try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: f.path) } else { try? d.write(to: f, options: .atomic) }
    }
    /// Small texts, such as lyrics and artists' stories, kept next to the pages.
    public static func note(_ k: String) -> String? { try? String(contentsOf: file(k), encoding: .utf8) }
    public static func note(_ k: String, _ text: String) { try? text.write(to: file(k), atomically: true, encoding: .utf8) }
    /// What is kept for `f`, or the server's answer when nothing is. For small extras that hardly ever change.
    @MainActor public static func keptOr<T>(_ f: @MainActor () async throws -> T) async throws -> T { do { return try await $only.withValue(true) { try await f() } } catch is Missing { return try await f() } }

    private static func files(_ u: URL) -> [(URL, Int, Date)] { ((try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []).map { f in let v = try? f.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]); return (f, v?.fileSize ?? 0, v?.contentModificationDate ?? .distantPast) } }
    public static func bytes() async -> Int { (files(dir) + files(covers)).reduce(0) { $0 + $1.1 } }
    /// Drops the oldest once there is too much.
    public static func trim() async { for (u, most) in [(dir, 60_000_000), (covers, 300_000_000)] { var sum = 0; for f in files(u).sorted(by: { $0.2 > $1.2 }) { sum += f.1; if sum > most { try? FileManager.default.removeItem(at: f.0) } } } }
    public static func clear() async { await MainActor.run { next?.cancel(); fetched = [] }; ready.removeAllObjects(); await Covers.clear(); for f in files(dir) + files(covers) { try? FileManager.default.removeItem(at: f.0) } }

    @MainActor private static var next: Task<Void, Never>?; @MainActor private static var fetched = Set<String>()
    /// Quietly fetches the pages you're most likely to open next. Only on Wi-Fi.
    @MainActor public static func ahead(_ items: [Item]) {
        next?.cancel(); next = Task {
            try? await Task.sleep(for: .seconds(1.2))
            for i in items { if Task.isCancelled || Net.shared.metered { return }; if ["Mix", "Saved"].contains(i.type) || !fetched.insert(i.id).inserted { continue }; if (try? await detail(i)) == nil { fetched.remove(i.id) } }
            if !Task.isCancelled, fetched.insert("artists").inserted { _ = try? await Api.artists(limit: ARTISTS) }
        }
    }
}
public let ARTISTS = 3000

/// What a page has so far: first what the phone kept from last time, then the server's own answer.
@Observable @MainActor public final class Loader<T> {
    public init() {}
    public var value: T?; /// The newest try didn't reach the server, even if there is something older to show.
    public var failed = false; public var fresh = false; @ObservationIgnored private var part = false; @ObservationIgnored private var got: AnyHashable?
    /// `get` can hand over the first part of a page before the rest is there.
    /// `words` is what was searched for: results for other words don't stay when a search fails.
    public func run(wait: Double = 0, words: AnyHashable? = nil, _ get: @MainActor (@escaping @MainActor (T) -> Void) async throws -> T) async {
        if value == nil || (words != nil && got != words) {
            if value == nil { failed = false }
            let kept = try? await Pages.$only.withValue(true) { try await get { _ in } }; if Task.isCancelled { return }; if let kept { value = kept; got = words }
        }
        if value != nil, wait > 0 { try? await Task.sleep(for: .seconds(wait)); if Task.isCancelled { return } }
        part = value == nil
        do { let v = try await get { [weak self] p in if let self, part { value = p } }; if !Task.isCancelled { value = v; got = words; failed = false; fresh = true } }
        catch { if !Task.isCancelled { if got != words { value = nil }; failed = true; if !(error is ApiError) { Engine.missed() } } }
        part = false
    }
}
