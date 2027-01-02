#if os(iOS)
import SwiftUI

/// The phone app's own settings: its look, the page it opens on, how lyrics show and how big the cover is on the player. Saved under the names they had when the engine kept them, so installed apps find theirs.
@Observable final class Prefs { static let shared = Prefs(); private let d = UserDefaults.standard
    var lookId: String { didSet { d.set(lookId, forKey: "look") } }
    /// "auto", "day" or "night", for the themes that have both. Auto follows the playing cover (`coverDark`, with the full-width cover on), else the iPhone's dark mode, kept in `phoneDark`.
    var tone: String { didSet { d.set(tone, forKey: "tone") } }
    var phoneDark = UITraitCollection.current.userInterfaceStyle == .dark
    var coverDark: Bool?
    var startTab: String { didSet { d.set(startTab, forKey: "startTab") } }
    /// Show lyrics on the player, and stay awake for them.
    var lyrics: Bool { didSet { d.set(lyrics, forKey: "lyrics") } }
    var awake: Bool { didSet { d.set(awake, forKey: "awake") } }
    /// The cover edge to edge at the top of the player. Off gives the framed cover.
    var fullArt: Bool { didSet { d.set(fullArt, forKey: "fullArt"); Playback.shared.tallArt = fullArt && !PAD } }
    private init() {
        let old = d.string(forKey: "look") ?? "kiku"; lookId = old == "kiku" ? "neutral" : old
        tone = d.string(forKey: "tone") ?? (old == "kiku" ? "night" : old == "haruki" ? "day" : "auto") // The old black look became Neutral at night, and Haruki used to have only its day colours.
        startTab = d.string(forKey: "startTab") ?? "Home"; lyrics = d.object(forKey: "lyrics") as? Bool ?? true; awake = d.object(forKey: "awake") as? Bool ?? true
        fullArt = d.object(forKey: "fullArt") as? Bool ?? true
    }
}
#endif
