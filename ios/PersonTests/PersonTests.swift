import XCTest
@testable import KikuEngine

/// Where the engine saves things: Kiku's names stay as they are, and people who share a device share nothing.
final class PersonTests: XCTestCase {
    private let support = URL.applicationSupportDirectory, caches = URL.cachesDirectory

    @MainActor func testStorage() throws {
        // Left alone, as in Kiku. `Store` isn't touched here: it would read the Keychain.
        XCTAssertNil(Engine.folder)
        XCTAssertEqual(Engine.key("gapless"), "gapless")
        XCTAssertEqual(Engine.home, support); XCTAssertEqual(Engine.cache, caches)

        let folder = "kiku-engine-test", d = UserDefaults.standard, mine = support.appending(path: folder)
        func clean() { try? FileManager.default.removeItem(at: mine); try? FileManager.default.removeItem(at: caches.appending(path: folder)); for k in d.dictionaryRepresentation().keys where k.hasSuffix("@anna") || k.hasSuffix("@ben") || k == "noAsian" { d.removeObject(forKey: k) } }
        clean(); defer { clean() }
        Engine.folder = folder; Engine.controls = false; Engine.publish = { _, _ in }

        // What a version before the shared engine left for Anna: it has to be found.
        let song = Item(id: "s1", name: "Song", type: "Audio")
        let songJson = try String(decoding: JSONEncoder().encode(song), as: UTF8.self)
        let anna = mine.appending(path: "anna"), music = anna.appending(path: "music")
        try FileManager.default.createDirectory(at: music, withIntermediateDirectories: true)
        try Data(#"{"queue":[\#(songJson)],"index":0,"ms":1234,"source":"Album"}"#.utf8).write(to: anna.appending(path: "queue.json"))
        try Data(#"{"songs":{"s1":\#(songJson)},"waiting":[]}"#.utf8).write(to: music.appending(path: "index.json"))
        try Data([1]).write(to: music.appending(path: "s1.mp3"))
        d.set(192, forKey: "music.kbps@anna"); d.set(try JSONEncoder().encode([song]), forKey: "music.recents@anna"); d.set(true, forKey: "noAsian")

        let s = Store.shared
        func enter(_ who: String) { s.enter(user: who, name: who, token: "t-" + who, base: "", servers: [], device: "dev", deviceName: "Test"); Playback.shared.restore() }
        enter("anna")
        XCTAssertEqual(s.homeKbps, 192); XCTAssertTrue(s.saver); XCTAssertEqual(s.recents.map(\.id), ["s1"])
        XCTAssertEqual(Playback.shared.queue.map(\.id), ["s1"]); XCTAssertEqual(Array(Downloads.shared.songs.keys), ["s1"])
        XCTAssertTrue(Asian.shared.on, "the switch everyone had stays on")
        s.crossfade = 2; Asian.shared.set(false)

        s.leave()
        XCTAssertNil(s.token); XCTAssertTrue(Playback.shared.queue.isEmpty)
        enter("ben")
        XCTAssertEqual(s.token, "t-ben"); XCTAssertEqual(s.crossfade, 6); XCTAssertEqual(s.homeKbps, 0); XCTAssertTrue(s.recents.isEmpty)
        XCTAssertTrue(Playback.shared.queue.isEmpty); XCTAssertTrue(Downloads.shared.songs.isEmpty)
        XCTAssertEqual(Downloads.dir, mine.appending(path: "ben").appending(path: "music"))
        XCTAssertTrue(Asian.shared.on, "Anna turning it off isn't Ben's choice")

        s.leave(); enter("anna")
        XCTAssertEqual(s.crossfade, 2); XCTAssertFalse(Asian.shared.on); XCTAssertEqual(Array(Downloads.shared.songs.keys), ["s1"])
        s.leave()
    }

    /// An empty artist text kept by an app that didn't ask Wikipedia mustn't hide it for a month from one that does.
    func testKeptArtistText() {
        let was = Engine.looksUp; defer { Engine.looksUp = was }
        let hours = { (h: Double) in Date.now.addingTimeInterval(-h * 3600) }
        Engine.looksUp = true
        XCTAssertFalse(About(text: "").stands)
        XCTAssertTrue(About(text: "", when: hours(48), looked: true).stands)
        XCTAssertFalse(About(text: "", when: hours(31 * 24), looked: true).stands)
        XCTAssertTrue(About(text: "A band.", when: hours(23)).stands)
        XCTAssertFalse(About(text: "A band.", when: hours(25)).stands)
        Engine.looksUp = false
        XCTAssertTrue(About(text: "").stands)
    }
}
