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
}

/// Whether this is an iPad.
public let PAD: Bool = { if let m = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return m.hasPrefix("iPad") }; var u = utsname(); uname(&u); return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix(4), as: UTF8.self) == "iPad" } }()
/// What the texts and the list of devices call the device you're holding.
#if os(macOS)
public let DEVICE = "Mac"
#else
public let DEVICE = PAD ? "iPad" : "iPhone"
#endif
public let LIKED = Item(id: "liked", name: "Liked Songs", type: "Liked"), SAVED = Item(id: "saved", name: "Downloaded songs", type: "Saved")
