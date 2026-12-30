import SwiftUI

#if os(macOS)
public typealias Picture = NSImage
#else
public typealias Picture = UIImage
#endif

@MainActor public enum Covers {
    private static let cache: NSCache<NSString, Picture> = { let c = NSCache<NSString, Picture>(); c.totalCostLimit = 80_000_000; return c }()
    private static var loading: [String: Task<Picture?, Never>] = [:]
    private static func key(_ i: Item, _ px: Int) -> String { "\(i.imageId ?? "")-\(i.tag ?? "")-\(px)" }
    /// The cover if it's already in memory, or the small one while the bigger one loads.
    public static func ready(_ i: Item?, _ px: Int) -> Picture? { guard let i, i.imageId != nil else { return nil }; return cache.object(forKey: key(i, Api.size(px)) as NSString) ?? cache.object(forKey: key(i, 240) as NSString) }
    public static func load(_ i: Item, _ want: Int) async -> Picture? {
        guard let id = i.imageId else { return nil }; let px = Api.size(want), k = key(i, px)
        if let i = cache.object(forKey: k as NSString) { return i }; if let t = loading[k] { return await t.value }
        let own = Downloads.shared.cover(id), url = Api.image(id, px, i.tag).map { Api.request($0) }
        let t = Task { await fetch(own, url, Pages.covers.appending(path: k), px) }; loading[k] = t; let got = await t.value; loading[k] = nil
        #if os(macOS)
        let scale = 1.0
        #else
        let scale = got?.scale ?? 1
        #endif
        if let got { cache.setObject(got, forKey: k as NSString, cost: Int(got.size.width * got.size.height * scale * scale * 4)) }; return got
    }
    /// Reads a cover from the phone if it's there, else from the server, and gets it ready to draw.
    private nonisolated static func fetch(_ own: URL?, _ r: URLRequest?, _ file: URL, _ px: Int) async -> Picture? {
        var d: Data?; if let own { d = try? Data(contentsOf: own) } else { d = try? Data(contentsOf: file) }
        if let had = d, let r, !Api.whole(had), let got = await Api.picture(r) { d = got; try? got.write(to: own ?? file, options: .atomic) }
        if d == nil, let r, let got = await Api.picture(r) { d = got; try? got.write(to: file, options: .atomic) }
        guard let d, let full = Picture(data: d) else { return nil }
        #if os(macOS)
        return full
        #else
        if min(full.size.width, full.size.height) <= Double(px) { return await full.byPreparingForDisplay() ?? full }
        let k = Double(px) / min(full.size.width, full.size.height); return await full.byPreparingThumbnail(ofSize: CGSize(width: full.size.width * k, height: full.size.height * k)) ?? full
        #endif
    }
    public static func clear() { cache.removeAllObjects() }
}
