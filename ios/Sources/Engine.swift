import MediaPlayer
import SwiftUI

/// What the app around the engine gives it. Set before anything else is used.
public enum Engine {
    /// Addresses to try before any have been saved, home first.
    public nonisolated(unsafe) static var servers: [String] = []
    /// What may be shown has changed, so lists should load again.
    @MainActor public static var changed: () -> Void = {}
    /// A page couldn't reach the server.
    @MainActor public static var missed: () -> Void = {}
    /// The song, whether it plays, and its cover once loaded. Called on the main thread, often with nothing new.
    public nonisolated(unsafe) static var shows: (Item?, Bool, MPMediaItemArtwork?) -> Void = { _, _, _ in }

    // For an app that brings its own of something. Set at launch; left alone, everything is as Kiku has it.
    /// Set by an app where several people share the device. It signs them in itself, with `Store.enter` and `leave`, and each person's
    /// settings, queue and downloads are kept apart under this folder name. No sign-in is saved by the engine.
    public nonisolated(unsafe) static var folder: String?
    /// False when the app handles the audio session and the lock screen's buttons itself.
    public nonisolated(unsafe) static var controls = true
    /// What the system is told is on. Replace it when something else in the app plays too.
    public nonisolated(unsafe) static var publish: ([String: Any]?, Bool) -> Void = { d, _ in MPNowPlayingInfoCenter.default().nowPlayingInfo = d }
    /// Music is about to play.
    public nonisolated(unsafe) static var starting: () -> Void = {}
    /// The player's volume changed, perhaps from another device.
    public nonisolated(unsafe) static var volumed: (Int) -> Void = { _ in }
    /// False when a missing artist text mustn't be looked up and saved on the server.
    public nonisolated(unsafe) static var looksUp = true
    /// The name of the list of songs you like.
    public nonisolated(unsafe) static var liked = "Liked Songs"

    /// Where the queue, the downloads and the list of excluded songs lie.
    static var home: URL {
        guard let folder else { return .applicationSupportDirectory }
        let u = URL.applicationSupportDirectory.appending(path: folder).appending(path: Store.shared.userId)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }
    static var cache: URL { folder.map { URL.cachesDirectory.appending(path: $0) } ?? .cachesDirectory }
    /// The name a setting is saved under.
    static func key(_ k: String) -> String { folder == nil ? k : "music.\(k)@\(Store.shared.userId)" }
}

/// Whether this is an iPad.
public let PAD: Bool = { if let m = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return m.hasPrefix("iPad") }; var u = utsname(); uname(&u); return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix(4), as: UTF8.self) == "iPad" } }()
/// What the texts and the list of devices call the device you're holding.
#if os(macOS)
public let DEVICE = "Mac"
#else
public let DEVICE = PAD ? "iPad" : "iPhone"
#endif
public var LIKED: Item { Item(id: "liked", name: Engine.liked, type: "Liked") }
public let SAVED = Item(id: "saved", name: "Downloaded songs", type: "Saved")
