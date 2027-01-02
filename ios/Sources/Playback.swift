import AVFoundation
import MediaPlayer
import os
import SwiftUI

/// Long lists are written here, one after the other, so saving never holds up the screen.
private let disk = DispatchQueue(label: "kiku.disk", qos: .utility)

/// Songs saved on the phone in original quality. Unfinished ones carry on the next time the app opens.
@Observable @MainActor public final class Downloads {
    public static let shared = Downloads()
    public var songs: [String: Item] = [:]; public var waiting: [Item] = []; /// Playlists saved whole, with their song order, so they open without a connection.
    public var lists: [String: Whole] = [:]; public var error: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    public struct Whole: Codable { public var item: Item; public var ids: [String] }
    private struct Saved: Codable { var songs: [String: Item]; var waiting: [Item]; var lists: [String: Whole]? }
    public nonisolated static var dir: URL {
        let u = Engine.home.appending(path: "music")
        // Made once for each person: every cover asks for it, and going to the disk each time made lists stutter.
        made.withLock { if $0 == u { return }; var f = u; var v = URLResourceValues(); v.isExcludedFromBackup = true
            do { try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); try f.setResourceValues(v); $0 = u } catch {} }
        return u
    }
    private nonisolated static let made = OSAllocatedUnfairLock<URL?>(initialState: nil)
    private var index: URL { Self.dir.appending(path: "index.json") }
    /// Whether someone has songs saved here to play without a connection, in an app with several people.
    public nonisolated static func saved(by id: String) -> Bool { Engine.folder.map { FileManager.default.fileExists(atPath: URL.applicationSupportDirectory.appending(path: $0).appending(path: id).appending(path: "music/index.json").path) } ?? false }
    /// Formats iPhones can play as they are; anything else is converted by the server while streaming.
    public nonisolated static let native: Set = ["flac", "mp3", "m4a", "aac", "wav", "alac", "aiff", "mp4"]
    public init() { load() }
    /// Stops what is downloading.
    public func stop() { task?.cancel(); task = nil; again?.cancel() }
    /// Reads what is saved. Where people share a device each has their own, so this runs again when someone else signs in.
    public func load() { stop(); songs = [:]; waiting = []; lists = [:]; said = ""; if let d = try? Data(contentsOf: index), let s = try? JSONDecoder().decode(Saved.self, from: d) { songs = s.songs.filter { FileManager.default.fileExists(atPath: file($0.value).path) }; waiting = s.waiting; lists = s.lists ?? [:] } }
    private func file(_ i: Item) -> URL { Self.dir.appending(path: i.id + "." + (i.container.isEmpty ? "mp3" : i.container)) }
    public func local(_ i: Item) -> URL? { songs[i.id].map(file) }
    public func cover(_ id: String?) -> URL? { guard let id else { return nil }; let u = Self.dir.appending(path: id + ".img"); return FileManager.default.fileExists(atPath: u.path) ? u : nil }
    public var bytes: Int { ((try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []).reduce(0) { $0 + size(at: $1) } }
    private func size(at u: URL) -> Int { (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0 }
    public func size(_ items: [Item]) -> Int { items.reduce(0) { $0 + size(at: file($1)) } }
    public var sorted: [Item] { Asian.shared.keep(Array(songs.values)).sorted { ($0.artist, $0.album, $0.disc, $0.track) < ($1.artist, $1.album, $1.disc, $1.track) } }
    /// The saved songs of an album, artist or playlist, for when the server can't be reached.
    public func of(_ i: Item) -> [Item] {
        switch i.type { case "MusicAlbum": sorted.filter { $0.albumId == i.id }; case "MusicArtist": sorted.filter { $0.artistId == i.id }; case "Saved": sorted; default: Asian.shared.keep(lists[i.id]?.ids.compactMap { songs[$0] } ?? []) }
    }
    public var albums: [Item] { var seen = Set<String>(); let all = sorted; return all.compactMap { s in guard let id = s.albumId, seen.insert(id).inserted else { return nil }; var a = Item(id: id, name: s.album, type: "MusicAlbum", artist: s.artist, imageId: s.imageId, count: all.count { $0.albumId == id }); a.artistId = s.artistId; return a } }
    private func save() { let s = Saved(songs: songs, waiting: waiting, lists: lists), f = index; disk.async { try? JSONEncoder().encode(s).write(to: f, options: .atomic) } }
    public func add(_ items: [Item], whole: Item? = nil) {
        let ok = items.filter { Self.native.contains($0.container) }
        if var w = whole, w.type == "Playlist" || w.type == "Liked" { w.count = ok.count; if !ok.isEmpty { lists[w.id] = Whole(item: w, ids: ok.map(\.id)) } }
        if ok.count < items.count { error = "Can't download \(tally(items.count - ok.count)): \(DEVICE)s can't store that format, so it only streams." }
        for i in ok where songs[i.id] == nil && !waiting.contains(where: { $0.id == i.id }) { waiting.append(i) }; save(); resume()
    }
    /// Fetches any liked songs that aren't on the phone yet, when that is switched on. Formats iPhones can't store are left to stream.
    public func syncLiked() async throws { guard Store.shared.likedOffline else { return }; let who = Store.shared.userId, l = try await Api.tracks(LIKED, every: true).filter { Self.native.contains($0.container) }; if who != Store.shared.userId { return }; if l.contains(where: { s in songs[s.id] == nil && !waiting.contains { $0.id == s.id } }) { add(l, whole: LIKED) } }
    public func remove(_ items: [Item]) { for i in items { if let s = songs[i.id] { try? FileManager.default.removeItem(at: file(s)) }; songs[i.id] = nil; waiting.removeAll { $0.id == i.id }; if !songs.values.contains(where: { $0.imageId == i.imageId }), let c = cover(i.imageId) { try? FileManager.default.removeItem(at: c) } }
        lists = lists.filter { _, v in v.ids.contains { id in songs[id] != nil || waiting.contains { $0.id == id } } }; save() }
    /// Takes an album, artist or list off the phone, with any of its songs still on their way.
    public func drop(_ i: Item) {
        let all = Array(songs.values) + waiting; if i.type == "Liked" { Store.shared.likedOffline = false }
        switch i.type { case "Audio": remove([i]); case "MusicAlbum": remove(all.filter { $0.albumId == i.id }); case "MusicArtist": remove(all.filter { $0.artistId == i.id }); case "Saved": remove(all)
        default: let ids = Set(lists[i.id]?.ids ?? []); remove(all.filter { ids.contains($0.id) }) }
    }
    /// A playlist deleted from the server. Its songs stay under Downloaded.
    public func forget(_ id: String) { if lists.removeValue(forKey: id) != nil { save() } }
    public func clear() {
        let old = task; old?.cancel(); again?.cancel(); waiting = []; lists = [:]; songs = [:]; save()
        // The running download has to stop first, or it would leave its file behind.
        let dir = Self.dir, keep = index.lastPathComponent
        task = Task { await old?.value; for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where f.lastPathComponent != keep { try? FileManager.default.removeItem(at: f) }; if !Task.isCancelled { task = nil; resume() } }
    }
    public func resume() {
        guard task == nil, !waiting.isEmpty else { return }; again?.cancel()
        task = Task { await run(); if !Task.isCancelled { task = nil } }
    }
    private func run() async {
        var later = Set<String>()
        while !Task.isCancelled, let i = waiting.first(where: { !later.contains($0.id) }) {
            if Store.shared.wifiOnly, Net.shared.metered { error = "Downloads are waiting for Wi-Fi."; return }
            let dir = Self.dir // The person can change while this waits.
            do {
                try await fetch(Api.original(i.id), file(i))
                if let u = Api.image(i.imageId, 1000, i.tag), cover(i.imageId) == nil { try? await Api.picture(Api.request(u))?.write(to: dir.appending(path: i.imageId! + ".img"), options: .atomic) }
                if Task.isCancelled { return }
                if waiting.contains(where: { $0.id == i.id }) { waiting.removeAll { $0.id == i.id }; songs[i.id] = i } else { try? FileManager.default.removeItem(at: file(i)) }
                save(); said = ""
            } catch let e as ApiError {
                // Only a song the server doesn't have, or won't give out, leaves the list. Anything else is worth another try.
                switch e.code { case 400, 403, 404, 410: waiting.removeAll { $0.id == i.id }; save(); error = "Couldn't download \(i.name)"
                case 500: later.insert(i.id)
                default: return pause("the server answered \(e.code)") }
            } catch { if !Task.isCancelled { pause("no connection") }; return }
        }
        if !later.isEmpty, !Task.isCancelled { pause("the server couldn't send \(tally(later.count))") }
    }
    @ObservationIgnored private var again: Task<Void, Never>?; @ObservationIgnored private var said = ""
    /// Tries again by itself every minute, and says why only the first time.
    private func pause(_ why: String) { if said != why { said = why; error = "Downloads paused: " + why }; again = Task { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled { again = nil; resume() } } }
    private func fetch(_ u: URL, _ to: URL) async throws {
        let (t, r) = try await URLSession.shared.download(for: Api.request(u)); let code = (r as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw ApiError(code: code) }
        try? FileManager.default.removeItem(at: to); try FileManager.default.moveItem(at: t, to: to)
    }
}

/// Why the music stopped or started, in `playback.log` next to the queue. Only on this device, without song names.
enum Diary {
    static func note(_ what: String) {
        let f = Engine.home.appending(path: "playback.log"), line = Date.now.formatted(.iso8601) + " " + what + "\n"
        disk.async {
            guard let h = try? FileHandle(forWritingTo: f) else { try? Data(line.utf8).write(to: f); return }
            defer { try? h.close() }
            if let end = try? h.seekToEnd(), end > 200_000, let d = try? Data(contentsOf: f) { try? (Data(d.suffix(100_000)) + Data(line.utf8)).write(to: f, options: .atomic) } else { try? h.write(contentsOf: Data(line.utf8)) }
        }
    }
}

public let SIMILAR = "Similar songs"
@Observable public final class Playback {
    public static let shared = Playback()
    public enum Loop: Int { case off, all, one }
    public var queue: [Item] = []; public var index = 0; public var playing = false; public var buffering = false; public var position = 0.0; public var source = ""; public var shuffle = false; public var error: String?
    public var loop = Loop.off { didSet { line(); report(); grow() } }
    public var sleepAt: Date?
    public var sleepAfterSong = false { didSet { line() } }
    public var current: Item? { queue.indices.contains(index) ? queue[index] : nil }
    public var duration: Double {
        guard let i = player.currentItem, i.status == .readyToPlay else { return current?.ms ?? 0 }
        if let l = length, l.0 === i { return l.1 }
        if let ms = current?.ms, ms > 0, let u = (i.asset as? AVURLAsset)?.url, !u.isFileURL, u.pathExtension != "m3u8" { return ms } // iOS only guesses it for these, see `media`.
        let d = i.duration.seconds; guard d.isFinite, d > 0 else { return current?.ms ?? 0 }; length = (i, d * 1000); return d * 1000
    }
    /// Kept, because each time it's asked iOS goes to another process, and screens ask several times a second.
    @ObservationIgnored private var length: (AVPlayerItem, Double)?
    /// The headphones or speaker this phone plays through, by the name its owner gave it. Nothing for the phone's own speaker.
    public struct Output: Equatable { public let name: String, icon: String }
    public var output: Output?
    public func findOutput() {
        #if os(iOS)
        let o = AVAudioSession.sharedInstance().currentRoute.outputs.first { ![.builtInSpeaker, .builtInReceiver].contains($0.portType) }
        let found = o.map { Output(name: $0.portName, icon: [.airPlay, .HDMI, .lineOut, .carAudio, .usbAudio].contains($0.portType) ? "speaker" : "headphones") }
        if found != output { output = found }
        #endif
    }
    @ObservationIgnored public private(set) var player = AVQueuePlayer()
    /// Where the song is right now. `position` only moves twice a second, which is too late for lyrics.
    public var exact: Double { if let aimed { return aimed }; let t = player.currentTime().seconds; return player.currentItem != nil && t.isFinite ? t * 1000 : position }
    /// Where you just jumped to, until the player is there. It reports the old place for a moment, and the seek bar would bounce back.
    @ObservationIgnored private var aimed: Double?; @ObservationIgnored private var jumps = 0
    /// Whether the seek bar may glide: the song is simply playing on. After a jump it goes straight there.
    @ObservationIgnored public private(set) var gliding = false
    /// The next song, already loading behind the current one so there is no gap between them.
    @ObservationIgnored private var upcoming: AVPlayerItem?
    /// For crossfade, the next song starts on this second player while the old one plays on untouched, and then the two change places.
    /// Never move the old song to another player: it can't carry on at exactly the same spot, and that sounds like a record scratch.
    @ObservationIgnored private var other = AVQueuePlayer()
    /// The song waiting on `other`.
    @ObservationIgnored private var lined = 0; @ObservationIgnored private var fade = 1.0; @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var upcomingUid = 0; @ObservationIgnored private var lastUid = 0; @ObservationIgnored private var retried = 0; @ObservationIgnored private var retriedAt = 0.0; @ObservationIgnored private var saving = 0; @ObservationIgnored private var last: AVPlayerItem?
    /// Songs you picked, which play before the rest of the album or playlist carries on.
    public var picked: [Item] { Array(queue.dropFirst(index + 1).prefix { $0.manual }) }
    @ObservationIgnored private var unshuffled: [Item] = []; @ObservationIgnored private var reported: String?; @ObservationIgnored private var watchers: [NSKeyValueObservation] = []; @ObservationIgnored private var sleeper: Task<Void, Never>?; @ObservationIgnored private var art: (String, MPMediaItemArtwork)?; @ObservationIgnored private var ticks = 0
    private struct Saved: Codable { var queue: [Item]; var index: Int; var ms: Double; var source: String }
    private static var file: URL { Engine.home.appending(path: "queue.json") }
    /// Only how far the song is. It changes all the time, and the whole queue is a lot to write for that.
    private struct Place: Codable { var id: String; var ms: Double }
    private static var placeFile: URL { Engine.home.appending(path: "place.json") }

    private func watch() {
        // Both are watched, but only the one in front counts: the other just finishes the old song or waits with the next one.
        watchers = []
        for p in [player, other] {
            watchers += [p.observe(\.timeControlStatus) { [weak self] p, _ in DispatchQueue.main.async { if let self, p === self.player { self.status() } } },
                         p.observe(\.currentItem) { [weak self] p, _ in DispatchQueue.main.async { if let self, p === self.player { self.moved() } } }]
            p.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) { [weak self, weak p] t in
                guard let self, p === player, t.seconds.isFinite, player.currentItem != nil else { return }
                if aimed == nil { gliding = abs(t.seconds * 1000 - position) < 1500; position = t.seconds * 1000 }; if current?.id == reported, player.currentItem === last { heard = position }; ticks += 1; overlap()
                if retried != 0, retried == current?.uid, position > retriedAt + 10_000 { retried = 0 }
                if playing, ticks % 20 == 0 { report(); savePlace() }
            }
        }
    }
    private init() {
        Diary.note("app opened, engine \(Engine.version)")
        watch()
        let n = NotificationCenter.default
        n.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] x in self?.ended(x.object as? AVPlayerItem) }
        n.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] x in if let i = x.object as? AVPlayerItem, i !== self?.other.currentItem { self?.failed() } }
        // A piece of a stream that didn't arrive. No address or message: those can tell which song it was.
        n.addObserver(forName: AVPlayerItem.newErrorLogEntryNotification, object: nil, queue: .main) { [weak self] x in
            guard let self, let i = x.object as? AVPlayerItem, let e = i.errorLog()?.events.last else { return }
            Diary.note("a piece didn't load, \(i === player.currentItem ? "this" : "another") song: \(e.errorDomain) \(e.errorStatusCode)")
        }
        #if os(iOS)
        if Engine.controls { try? AVAudioSession.sharedInstance().setCategory(.playback) }
        n.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] x in
            Diary.note("interruption \(x.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue ? "over, resume \(x.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)" : "began, reason \(x.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt ?? 0)")")
            guard let i = x.userInfo, i[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue else { return }
            // Only if it was the interruption that stopped the music, not you.
            guard let self, wants, player.currentItem != nil else { return }
            reload() // Also when iOS says to stay paused, so that play then starts at once.
            if AVAudioSession.InterruptionOptions(rawValue: i[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0).contains(.shouldResume) { player.play() }
        }
        n.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] x in
            if x.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self?.wants = false; Diary.note("headphones or speaker gone") } // iOS pauses by itself when headphones go.
            self?.findOutput()
        }
        n.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in self?.revive() }
        findOutput()
        #endif
        if Engine.controls { takeControls() }
        restore()
    }
    #if os(iOS)
    /// The part of iOS that plays sound crashed and came back. Players from before it are dead for good, so new ones carry on.
    private func revive() {
        Diary.note("iOS restarted its media player, wanted \(wants)")
        let on = wants, at = position; fading?.cancel(); fading = nil; stalled?.cancel(); stalled = nil; fade = 1; lined = 0; upcoming = nil; last = nil; aimed = nil
        player = AVQueuePlayer(); other = AVQueuePlayer(); watch(); if Engine.controls { try? AVAudioSession.sharedInstance().setCategory(.playback) }
        if on { start(at) } else { applyLevel(); status() }
    }
    #endif
    /// An interruption can leave next to nothing loaded, and `play` alone then waits on what's left of the old request.
    private func reload() {
        guard let c = current, let i = player.currentItem, (i.asset as? AVURLAsset)?.url.isFileURL == false else { return }
        let now = player.currentTime(), ahead = i.loadedTimeRanges.map(\.timeRangeValue).first { $0.containsTime(now) }.map { (CMTimeRangeGetEnd($0) - now).seconds } ?? 0
        let at = exact; guard ahead < 5, at / 1000 + ahead < duration / 1000 - 1 else { return }
        Diary.note("loading again, \(Int(ahead)) s was loaded")
        endFade(); upcoming = nil; player.removeAllItems(); let m = media(c); last = m; player.insert(m, after: nil); seek(at); line()
    }
    private func takeControls() {
        let r = MPRemoteCommandCenter.shared()
        r.playCommand.addTarget { [weak self] _ in self?.resume(); return .success }; r.pauseCommand.addTarget { [weak self] _ in self?.pause("lock screen or headphones"); return .success }
        r.togglePlayPauseCommand.addTarget { [weak self] _ in self?.toggle("lock screen or headphones"); return .success }
        r.nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }; r.previousTrackCommand.addTarget { [weak self] _ in self?.prev(); return .success }
        r.changePlaybackPositionCommand.addTarget { [weak self] e in self?.seek((e as! MPChangePlaybackPositionCommandEvent).positionTime * 1000); return .success }
    }
    /// Puts back what was on when the app last closed.
    public func restore() {
        guard queue.isEmpty else { return }
        if let d = try? Data(contentsOf: Self.file), let s = try? JSONDecoder().decode(Saved.self, from: d), s.queue.indices.contains(s.index) {
            queue = fresh(s.queue); unshuffled = queue; index = s.index; position = s.ms; source = s.source
            if let d = try? Data(contentsOf: Self.placeFile), let p = try? JSONDecoder().decode(Place.self, from: d), p.id == queue[index].id { position = p.ms }
        }
    }
    /// Precise, because a jump inside a FLAC file can otherwise land seconds away from where it was meant to.
    /// Not for a streamed MP3 and such, which would start about a second later. A jump in one with a variable bitrate can land a little off.
    /// A streamed FLAC comes as HLS: the same audio, only repackaged, and a jump needn't download everything before it.
    private func media(_ i: Item, small: Bool = false) -> AVPlayerItem {
        if let f = MainActor.assumeIsolated({ Downloads.shared.local(i) }) { return AVPlayerItem(asset: AVURLAsset(url: f, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])) }
        let head: [String: Any] = ["AVURLAssetHTTPHeaderFieldsKey": ["Authorization": Api.auth]]
        let set = MainActor.assumeIsolated { Store.shared.rate }, rate = (small || thin > .now || shrunk == i.uid) && (set == 0 || set > Self.small) ? Self.small : set
        if rate > 0 || !Downloads.native.contains(i.container) { return AVPlayerItem(asset: AVURLAsset(url: Api.converted(i.id, rate > 0 ? rate : 320), options: head)) }
        if i.container == "flac" { return AVPlayerItem(asset: AVURLAsset(url: Api.lossless(i.id), options: head)) }
        let mime = ["mp3": "audio/mpeg", "wav": "audio/wav", "aac": "audio/aac", "aiff": "audio/aiff"][i.container] ?? "audio/mp4"
        return AVPlayerItem(asset: AVURLAsset(url: Api.original(i.id), options: head.merging([AVURLAssetOverrideMIMETypeKey: mime]) { a, _ in a }))
    }
    private var following: Int? { loop == .one ? index : index + 1 < queue.count ? index + 1 : loop == .all && !queue.isEmpty ? 0 : nil }
    private func fresh(_ l: [Item], manual: Bool = false) -> [Item] { l.map { var i = $0; lastUid += 1; i.uid = lastUid; i.manual = manual || i.manual; return i } }
    /// Puts the right song behind the current one after anything about the order changes.
    private func line() {
        // A song that is going to be faded into loads on the other player. Here as well, it would be downloaded twice.
        let n = sleepAfterSong || player.currentItem == nil ? nil : following.flatMap { fades(into: $0) ? nil : $0 }
        if let n, upcoming != nil, queue[n].uid == upcomingUid { return }
        if let u = upcoming { player.remove(u); upcoming = nil }
        guard let n else { return }
        let m = media(queue[n]); upcoming = m; upcomingUid = queue[n].uid; player.insert(m, after: player.currentItem)
    }
    /// Uses the server address in use now for what comes next. The playing song is left alone.
    public func refresh() {
        if fade >= 1 { endFade() }
        if let u = upcoming { player.remove(u); upcoming = nil }
        if !playing, !buffering { player.removeAllItems() } else { line() }
    }
    private func fades(into n: Int) -> Bool {
        let x = Double(Store.shared.crossfade); guard x > 0, duration / 1000 >= x * 3, !sleepAfterSong, loop != .one, let now = current else { return false }
        return !(Store.shared.gapless && now.albumId != nil && now.albumId == queue[n].albumId)
    }
    /// The whole song has arrived, so the next one can have the connection.
    private func whole(_ total: Double) -> Bool { player.currentItem?.loadedTimeRanges.contains { CMTimeRangeGetEnd($0.timeRangeValue).seconds > total - 1 } ?? false }
    private func overlap() {
        let x = Double(Store.shared.crossfade), total = duration / 1000; guard x > 0, total >= x * 3, fade >= 1, let now = current else { return }
        /// The song to fade into, if that is still what should happen. Asked again when the moment comes, since the queue may have changed.
        func next() -> Int? {
            guard playing, current?.uid == now.uid, let n = following, fades(into: n) else { return nil }; return n
        }
        func left() -> Double { total - player.currentTime().seconds }
        guard Fade.prepares(left: left(), over: x) || left() > 1 && whole(total), let n = next(), lined != queue[n].uid else { return }
        endFade(); let uid = queue[n].uid, item = media(queue[n]); lined = uid; other.volume = 0; other.insert(item, after: nil)
        fading = Task { @MainActor in
            // If the next song isn't ready in time it starts a little later, with a shorter fade, or simply follows the old one.
            while !(playing && Fade.starts(left: left(), over: x) && item.status == .readyToPlay && (item.isPlaybackLikelyToKeepUp || item.isPlaybackBufferFull)) {
                guard item.status != .failed, left() > 0.5 else { return }
                try? await Task.sleep(for: .seconds(min(0.5, max(0.03, left() - x)))); if Task.isCancelled { return }
            }
            guard let n = next(), queue[n].uid == uid else { return }
            await swap(to: n, item, over: min(x, left()))
        }
    }
    /// The song at `n`, waiting on the other player, starts there and fades in over `over` seconds.
    @MainActor private func swap(to n: Int, _ item: AVPlayerItem, over: Double) async {
        let old = player, from = loudness(current)
        if let u = upcoming { old.remove(u); upcoming = nil } // The old one stops after its song.
        player = other; other = old; fade = 0; lined = 0; last = item; index = n; position = 0; aimed = nil; gliding = false
        if queue[n].uid == begun { begun = 0 } // The same song again counts as another play.
        player.volume = 0; player.play(); line(); began()
        let start = ContinuousClock.now
        while fade < 1 {
            try? await Task.sleep(for: .milliseconds(20)); if Task.isCancelled { return }
            let t = min(1, (ContinuousClock.now - start) / .seconds(over)); fade = t >= 1 ? 1 : Fade.rise(t); old.volume = from * Float(Fade.fall(t)) * Float(volume) / 100; applyLevel()
        }
        old.pause(); old.removeAllItems()
    }
    private func endFade() { fading?.cancel(); fading = nil; other.pause(); other.removeAllItems(); lined = 0; fade = 1; applyLevel() }
    /// When you asked for a song that wasn't loaded yet, until it plays.
    @ObservationIgnored private var asked: Date?
    private func start(_ at: Double = 0) {
        guard let c = current else { return }; wants = true; dry = 0; asked = nil; Engine.starting()
        #if os(iOS)
        Task.detached { try? AVAudioSession.sharedInstance().setActive(true) } // Can take a while with Bluetooth, and would hold up the screen.
        #endif
        // The next song may already be loaded on the other player: go straight to it.
        if at == 0, lined == c.uid, let i = other.currentItem, i.status == .readyToPlay {
            (player, other) = (other, player); endFade(); upcoming = nil; last = i; position = 0; aimed = nil; gliding = false; applyLevel(); line(); player.play(); return began()
        }
        endFade()
        // The next song may already be loaded behind this one: step on to it rather than fetch it again.
        if at == 0, let u = upcoming, upcomingUid == c.uid, u.status == .readyToPlay, player.currentItem?.status == .readyToPlay, player.items().dropFirst().first === u { player.advanceToNextItem(); player.play(); return }
        asked = .now; upcoming = nil; player.removeAllItems(); let m = media(c); last = m; player.insert(m, after: nil); position = at; aimed = nil; gliding = false
        if at > 0 { player.seek(to: CMTime(seconds: at / 1000, preferredTimescale: 600)) }
        line(); player.play(); began()
    }
    private func moved() {
        let was = last; last = player.currentItem
        guard let u = upcoming, player.currentItem === u, let n = queue.firstIndex(where: { $0.uid == upcomingUid }) else { return }
        // The player steps over a song it couldn't load. Go back to that one and try it again instead.
        if let was, was.status == .failed || was.error != nil { upcoming = nil; player.removeAllItems(); return failed() }
        if queue[n].uid == begun { begun = 0 } // The same song again counts as another play.
        index = n; upcoming = nil; position = 0; aimed = nil; gliding = false; line(); began()
    }
    private func ended(_ i: AVPlayerItem?) {
        if let i, let last, i !== last { return } // The next song is already on.
        if sleepAfterSong { pause("the sleep timer"); if let r = reported { reported = nil; send("/Stopped", r, heard, [:]) }; begun = 0; let n = following ?? index; player.removeAllItems(); upcoming = nil; index = n; position = 0; sleep(nil); save(); info() } else if let n = following { if player.items().count < 2, fade >= 1 { if queue[n].uid == begun { begun = 0 }; index = n; start() } } // The fade never came, so it simply follows.
        else { if let r = reported { reported = nil; send("/Stopped", r, heard, [:]) }; dry = current?.uid ?? 0; begun = 0; player.pause(); player.removeAllItems(); position = 0; save() }
    }
    /// Tries a stuck song again once, in case the phone has just moved between the home and away addresses.
    private func failed() {
        guard let i = current, saving != i.uid else { return }; let at = position, p = player; saving = i.uid
        Diary.note("song failed: \((player.currentItem?.error as NSError?).map { "\($0.domain) \($0.code)" } ?? "no reason given")")
        Task { @MainActor in defer { if saving == i.uid { saving = 0 } }
            if retried != i.uid { retried = i.uid; retriedAt = at; let rest = stayAwake(); defer { rest() }
                // A tunnel or a change of network takes a while, so it isn't given up at once.
                let end = Date.now + 30
                repeat {
                    let ok = await Api.connect(); if p !== player || current?.uid != i.uid || !wants { return }; if ok { return start(at) }
                    try? await Task.sleep(for: .seconds(3))
                } while .now < end && wants && p === player && current?.uid == i.uid
            }
            guard p === player else { return }; Diary.note("gave up on the song")
            if current?.uid == i.uid { player.pause(); upcoming = nil; player.removeAllItems(); position = at } // Play then starts this song afresh.
            error = "Couldn't play \(i.name). Check the connection to your server."
        }
    }
    /// The song that couldn't keep up with the connection and goes on small, and when that was. The next one gets the chosen quality again.
    @ObservationIgnored private var shrunk = 0; @ObservationIgnored private var shrunkAt = Date.distantPast
    /// Until when every song is streamed small, because it happened twice within ten minutes.
    @ObservationIgnored private var thin = Date.distantPast; @ObservationIgnored private var stalled: Task<Void, Never>?
    private static let small = 192
    /// Between Wi-Fi and mobile data: what was too much for the one says nothing about the other.
    func newNetwork() { thin = .distantPast; shrunkAt = .distantPast }
    /// Keeps the app running in the background without sound, for as long as iOS allows or until what comes back is called.
    @MainActor private func stayAwake() -> @MainActor () -> Void {
        #if os(iOS)
        var id = UIBackgroundTaskIdentifier.invalid
        func rest() { if id != .invalid { UIApplication.shared.endBackgroundTask(id); id = .invalid } }
        id = UIApplication.shared.beginBackgroundTask { MainActor.assumeIsolated { rest() } }; return rest
        #else
        return {}
        #endif
    }
    /// A song in original quality can be too much for mobile data. In the background iOS puts the app to sleep while it waits, and the music stays off,
    /// so after a few seconds a small stream of the same song loads on the other player. The original has three more seconds to come through,
    /// then it makes way: together they only take the connection from each other.
    private func stall() {
        guard buffering, wants else { stalled?.cancel(); stalled = nil; return }
        guard stalled == nil, let c = current else { return }; let p = player
        Diary.note("waiting for data, \(how)")
        stalled = Task { @MainActor in
            let rest = stayAwake(); defer { rest() }
            func waits() -> Bool { !Task.isCancelled && buffering && wants && current?.uid == c.uid && player === p }
            repeat {
                // Wi-Fi gets longer: at home it's rather a hard drive waking up.
                repeat { try? await Task.sleep(for: .seconds(Net.shared.metered ? 4 : 9)); guard waits() else { break } } while await !Api.connect()
                guard waits(), thin < .now, shrunk != c.uid, Store.shared.rate == 0 || Store.shared.rate > Self.small, Downloads.shared.local(c) == nil else { break }
                Diary.note("trying a small stream"); let at = exact, item = media(c, small: true)
                endFade(); other.volume = 0; other.insert(item, after: nil); let jump = jumps, end = Date.now + 3
                if at > 0 { other.seek(to: CMTime(seconds: at / 1000, preferredTimescale: 600)) { _ in } }
                while waits(), jump == jumps, .now < end, item.status != .failed, !(item.status == .readyToPlay && (item.isPlaybackLikelyToKeepUp || item.isPlaybackBufferFull)) { try? await Task.sleep(for: .seconds(0.1)) }
                guard other.currentItem === item else { continue }
                guard waits(), jump == jumps, item.status != .failed else { endFade(); continue }
                if shrunkAt > .now - 600 { thin = .now + 600 }; shrunk = c.uid; shrunkAt = .now; Diary.note("going on with the small stream")
                stalled = nil; (player, other) = (other, player); endFade(); upcoming = nil; last = item; aimed = nil; gliding = false; applyLevel(); line(); player.play(); info(); return
            } while waits()
            if !Task.isCancelled { stalled = nil }
        }
    }
    /// What plays and over what, for the diary.
    private var how: String { MainActor.assumeIsolated {
        let u = (player.currentItem?.asset as? AVURLAsset)?.url, q = u?.query ?? ""
        return "\(current?.container ?? "-") \(u?.isFileURL == true ? "downloaded" : q.contains("audioBitRate") ? "small" : "original"), \(Net.shared.metered ? "mobile" : "Wi-Fi")"
    } }
    private func status() {
        let was = playing
        playing = player.timeControlStatus == .playing; buffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate; stall()
        if playing, let t = asked { asked = nil; Diary.note(String(format: "started after %.1f s, ", Date.now.timeIntervalSince(t)) + how) }
        if playing != was { Diary.note(playing ? "playing" : buffering ? "not playing, waiting" : "not playing, wanted \(wants)") }
        if player.currentItem?.status == .failed { failed() }
        if playing { Task { @MainActor in Connect.shared.playingHere() } }
        // Said twice when paused: the server's own progress timer can overwrite the first one with "still playing".
        if playing { report() } else { save(); Task { @MainActor in try? await Task.sleep(for: .seconds(1.5)); if !playing { report() } } }; info()
    }
    /// The song the server has already counted as started, so nothing is counted twice when the connection comes back.
    @ObservationIgnored private var begun = 0
    /// Whether you want music on, even while a phone call holds it.
    @ObservationIgnored private var wants = false
    /// How far the reported song got: a stop at 0 makes the server, and scrobblers, count it as skipped.
    @ObservationIgnored private var heard = 0.0
    private func tell() { guard let c = current else { return }; if reported != c.id { heard = 0 }; reported = c.id; report(begun == c.uid ? "/Progress" : ""); if !Store.shared.quiet { begun = c.uid } }
    private func began() { applyLevel(); if let r = reported, r != current?.id { send("/Stopped", r, heard, [:]) }; tell(); if let c = current, similar.contains(c.uid) { source = SIMILAR }; save(); info(); grow() }
    /// Songs Kiku added itself once your own were running out, and the song after which there was nothing left.
    @ObservationIgnored private var similar = Set<Int>(); @ObservationIgnored private var grown = 0; @ObservationIgnored private var dry = 0
    public func isSimilar(_ i: Item?) -> Bool { i.map { similar.contains($0.uid) } ?? false }
    /// When the last song starts, lines up more that go with it.
    public func grow() {
        guard Store.shared.endless, let now = current, active, index == queue.count - 1, loop == .off, !sleepAfterSong, grown != now.uid else { return }; grown = now.uid
        Task { @MainActor in
            guard let more = try? await Api.mix(now.id) else { grown = 0; return }
            let have = Set(queue.map(\.id)), list = fresh(Array(more.filter { $0.type == "Audio" && !have.contains($0.id) }.prefix(30)))
            guard !list.isEmpty, current?.uid == now.uid, index == queue.count - 1 else { return }
            similar.formUnion(list.map(\.uid)); queue += list; unshuffled += list; line(); save(); if dry == now.uid { dry = 0; next() }
        }
    }
    /// Private listening: the server isn't told what plays, so it adds nothing to your history.
    public func quiet(_ on: Bool) { if on, let r = reported { send("/Stopped", r, position, [:]); begun = 0 }; Store.shared.quiet = on; if !on { announce() } }
    @ObservationIgnored private var sending: Task<Void, Never>?
    /// Reports go out one at a time, so the server never hears about the end of a song after the start of the next.
    private func send(_ what: String, _ id: String, _ ms: Double, _ more: [String: Any]) { if Store.shared.quiet { return }; let before = sending, uid = current?.uid; sending = Task { @MainActor in await before?.value; let ok = await Api.report(what, id, ms, more)
        if !ok, what.isEmpty, begun == uid { begun = 0 } } } // The server missed the start, so it hears it again once it's back.
    /// Tells the server and any device watching what plays here, so your other devices can show and control it.
    private func report(_ what: String = "/Progress") {
        guard let now = current else { return }
        guard reported == now.id else { if reported == nil { MainActor.assumeIsolated { Connect.shared.tellAll() } }; return } // The server already knows the queue is over, but a device watching still shows it.
        let o: [String: Any] = ["IsPaused": !active, "PlaylistItemId": MainActor.assumeIsolated { Connect.tag(now) }, "RepeatMode": Device.loops.first { $0.1 == loop }!.0, "PlaybackOrder": shuffle ? "Shuffle" : "Default",
            "PlayMethod": (player.currentItem?.asset as? AVURLAsset)?.url.pathExtension == "m3u8" ? (player.currentItem?.asset as? AVURLAsset)?.url.query?.contains("audioCodec=flac") == true ? "DirectStream" : "Transcode" : "DirectPlay"]
        send(what, now.id, position, o); MainActor.assumeIsolated { Connect.shared.tellAll() }
    }
    /// Says it all again after the connection to the server was lost.
    public func announce() { if playing { tell() } else { report() } }
    public var active: Bool { player.timeControlStatus != .paused && player.currentItem != nil }
    /// Carries on with music from another device: the same songs in the same order, from `ms` into the one at `at`.
    public func take(_ items: [Item], at: Int, ms: Double, from: String = "", mixed: Bool = false, go: Bool = true, loop: Loop = .off) {
        guard !items.isEmpty else { return }
        let list = fresh(items); source = from; unshuffled = list; shuffle = mixed; queue = list; index = min(max(0, at), list.count - 1); self.loop = loop
        if ms > 0 { begun = list[index].uid } // The other device has already counted this play.
        if go { start(ms) } else { wants = false; endFade(); player.pause(); upcoming = nil; player.removeAllItems(); position = ms; began() }
    }
    /// Jellyfin measures how loud each song is; quieter playback of loud songs evens them out.
    public func applyLevel() { player.volume = loudness(current) * Float(fade) * Float(volume) / 100 }
    /// Kiku's own volume, 0 to 100, on top of the device's: iOS lets no app change that one. Back to 100 when Kiku restarts, so it's never left quiet.
    public var volume = 100 { didSet { applyLevel(); if volume != oldValue { Engine.volumed(volume) } } }
    private func loudness(_ i: Item?) -> Float { Store.shared.level ? Float(min(1, max(0.05, pow(10, (i?.gain ?? 0) / 20)))) : 1 }
    /// Ask iOS 26 to show the cover edge to edge on the lock screen.
    @ObservationIgnored public var tallArt = false { didSet { if tallArt != oldValue { info() } } }
    private func info() {
        defer { Engine.shows(current, playing || buffering, art.flatMap { $0.0 == current?.imageId ? $0.1 : nil }) }
        guard let c = current else { Engine.publish(nil, false); return }
        var d: [String: Any] = [MPMediaItemPropertyTitle: c.name, MPMediaItemPropertyArtist: Asian.credit(c), MPMediaItemPropertyAlbumTitle: c.album, MPMediaItemPropertyPlaybackDuration: duration / 1000, MPNowPlayingInfoPropertyElapsedPlaybackTime: position / 1000, MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0]
        if let a = art, a.0 == c.imageId { d[MPMediaItemPropertyArtwork] = a.1 } else if let id = c.imageId {
            Task { @MainActor in guard let i = await Covers.load(c, 1000), current?.imageId == id, art?.0 != id else { return }; art = (id, MPMediaItemArtwork(boundsSize: i.size) { @Sendable _ in i }); info() } }
        #if os(iOS)
        if tallArt, c.imageId != nil, #available(iOS 26, *) { d[MPNowPlayingInfoProperty3x4AnimatedArtwork] = LockArt.of(c) }
        #endif
        Engine.publish(d, playing || buffering)
    }
    public func play(_ items: [Item], at: Int = 0, from: String = "", shuffled: Bool = false) {
        guard !items.isEmpty else { return }
        let list = fresh(items.map { var i = $0; i.manual = false; return i })
        source = from; unshuffled = list; shuffle = shuffled; queue = shuffled ? list.shuffled() : list; index = shuffled ? 0 : min(max(0, at), list.count - 1)
        start()
    }
    /// After the last song ended, play goes on to anything added since, or plays that song again.
    public func resume() { if player.currentItem == nil { if dry != 0, dry == current?.uid, index + 1 < queue.count { next() } else { start(position) } } else { Engine.starting(); wants = true; player.play() } }
    public func pause(_ by: String = "Kiku") { Diary.note("paused by \(by)"); wants = false; asked = nil; player.pause(); if fade < 1 { endFade() } }
    public func toggle(_ by: String = "Kiku") { playing || buffering ? pause(by) : resume() }
    public func next() { guard !queue.isEmpty else { return }; if index + 1 < queue.count { index += 1 } else if loop == .all { index = 0 } else { return }; start() }
    public func prev() { if position > 4000 || index == 0 { seek(0) } else { index -= 1; start() } }
    public func jump(_ n: Int) { guard queue.indices.contains(n) else { return }; index = n; start() }
    public func seek(_ ms: Double) { if fade < 1 { endFade() }; position = ms; aimed = ms; gliding = false; jumps += 1; let mine = jumps; report(); player.seek(to: CMTime(seconds: ms / 1000, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in DispatchQueue.main.async { guard let self else { return }; if mine == self.jumps { self.aimed = nil }; self.info() } } }
    public func cycleLoop() { loop = loop == .off ? .all : loop == .all ? .one : .off }
    private func ahead(_ list: [Item]) { if list.map(\.uid) == queue.dropFirst(index + 1).map(\.uid) { return }; queue = queue.prefix(index + 1) + list; line(); save() }
    public func toggleShuffle() {
        guard let now = current else { return }; let mine = picked, rest = Array(queue.dropFirst(index + 1 + mine.count)); shuffle.toggle()
        if shuffle { let ids = Set(mine.map(\.uid)); unshuffled = queue.filter { !ids.contains($0.uid) }; queue = [now] + mine + (queue.prefix(index) + rest).shuffled(); index = 0 }
        else if let at = unshuffled.firstIndex(where: { $0.uid == now.uid }) { queue = unshuffled.prefix(at) + [now] + mine + unshuffled.dropFirst(at + 1); index = at }
        else { let left = Set(rest.map(\.uid)); queue = queue.prefix(index + 1) + mine + unshuffled.filter { left.contains($0.uid) } }
        line(); save()
    }
    public func enqueue(_ items: [Item], next: Bool) {
        if queue.isEmpty { return play(items) }
        queue.insert(contentsOf: fresh(items, manual: true), at: index + 1 + (next ? 0 : picked.count)); line(); save()
    }
    /// Takes out what the settings now exclude. If that is what's playing, the next song starts, or the music stops.
    public func sweep() {
        guard let now = current else { return }; let bad = !Asian.shared.shows(now), keep = queue.filter { $0.uid == now.uid || Asian.shared.shows($0) }; if keep.count == queue.count, !bad { return }
        let ids = Set(keep.map(\.uid)); queue = keep; unshuffled.removeAll { !ids.contains($0.uid) }; index = keep.firstIndex { $0.uid == now.uid } ?? 0
        if !bad { line(); save() } else if keep.count == 1 { clear() } else { let on = active; if index + 1 < queue.count { queue.remove(at: index) } else { queue.remove(at: index); index = 0 }; unshuffled.removeAll { $0.uid == now.uid }; start(); if !on { pause() } }
    }
    public func clearPicked() { ahead(queue.dropFirst(index + 1).filter { !$0.manual }) }
    public func remove(uid: Int) {
        guard let n = queue.firstIndex(where: { $0.uid == uid }), n > index else { return }
        queue.remove(at: n); unshuffled.removeAll { $0.uid == uid }; line(); save()
    }
    /// Swaps two songs still to come.
    public func swap(_ a: Int, _ b: Int) {
        guard let from = queue.firstIndex(where: { $0.uid == a }), let to = queue.firstIndex(where: { $0.uid == b }), from > index, to > index else { return }
        queue.insert(queue.remove(at: from), at: to)
        // A song dropped among your picks becomes one; a pick dropped further down stops being one.
        func mine(_ n: Int) -> Bool { queue.indices.contains(n) && queue[n].manual }
        queue[to].manual = mine(to + 1) || (queue[to].manual && (to == index + 1 || mine(to - 1)))
        line(); save()
    }
    public func liked(_ id: String, _ on: Bool) { for n in queue.indices where queue[n].id == id { queue[n].liked = on }; save() }
    /// Minutes until the music stops; 0 means at the end of this song, nil turns it off.
    public func sleep(_ m: Int?) { sleeper?.cancel(); sleepAt = nil; sleepAfterSong = m == 0; if let m, m > 0 { sleepAt = .now + Double(m * 60); sleeper = Task { @MainActor in try? await Task.sleep(for: .seconds(m * 60)); if !Task.isCancelled { pause("the sleep timer"); sleepAt = nil } } }; grow() }
    public func clear() { wants = false; endFade(); player.removeAllItems(); upcoming = nil; queue = []; unshuffled = []; index = 0; reported = nil; sleep(nil); info(); let f = Self.file; disk.async { try? FileManager.default.removeItem(at: f) } }
    private func savePlace() { guard let c = current else { return }; let p = Place(id: c.id, ms: position), f = Self.placeFile; disk.async { try? JSONEncoder().encode(p).write(to: f, options: .atomic) } }
    private func save() { report(); savePlace(); let from = max(0, index - 100); let s = Saved(queue: Array(queue.dropFirst(from).prefix(500)), index: index - from, ms: position, source: source), f = Self.file; disk.async { try? JSONEncoder().encode(s).write(to: f, options: .atomic) } }
}
