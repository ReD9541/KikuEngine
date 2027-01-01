import SwiftUI

/// Another device signed in to the same server that can play music, and what it is playing. `entry` is that song's place in its queue.
public struct Device: Identifiable, Equatable {
    public var session = "", id = "", name = "", kiku = false, /** Whether it lets other devices play music on it. */ open = true, /** Whether it plays its own music, so other devices don't join in by themselves. */ alone = false, item: Item?, playing = false, ms = 0.0, entry: String?, loop = Playback.Loop.off, shuffle = false, /** Whose device it is. */ user = "", /** 0 to 100, or nil when it doesn't say. */ volume: Int?, /** Whether it shares its stream settings. Older versions don't. */ tunes = false
    /// A command Kiku never uses. Jellyfin only passes on names it knows, so listing this one tells other Kikus that "Share stream" is off here.
    public static let aloneMark = "GoToSettings"
    public static let loops: [(String, Playback.Loop)] = [("RepeatNone", .off), ("RepeatOne", .one), ("RepeatAll", .all)]
    public static func loop(_ s: String?) -> Playback.Loop { loops.first { $0.0 == s }?.1 ?? .off }
    /// Repeat as numbers both apps agree on: 0 off, 1 this song, 2 everything.
    public static func number(_ l: Playback.Loop) -> Int { loops.firstIndex { $0.1 == l } ?? 0 }
    public init(_ o: [String: Any]) {
        let s = o["PlayState"] as? [String: Any] ?? [:]
        session = o["Id"] as? String ?? ""; id = o["DeviceId"] as? String ?? ""; name = o["DeviceName"] as? String ?? "Another device"; kiku = o["Client"] as? String == "Kiku"; open = !kiku || (o["SupportedCommands"] as? [String] ?? []).contains("SendString"); alone = (o["SupportedCommands"] as? [String] ?? []).contains(Self.aloneMark)
        item = (o["NowPlayingItem"] as? [String: Any]).map { Item($0) }; playing = item != nil && s["IsPaused"] as? Bool != true; ms = (s["PositionTicks"] as? Double ?? 0) / 10_000
        entry = o["PlaylistItemId"] as? String; loop = Self.loop(s["RepeatMode"] as? String); shuffle = s["PlaybackOrder"] as? String == "Shuffle"
        user = o["UserId"] as? String ?? ""; volume = (o["SupportedCommands"] as? [String] ?? []).contains("SetVolume") ? Shared.volume(s["VolumeLevel"]) : nil
    }
}

/// Playing across devices: lets other devices control this iPhone, and lets this iPhone control them. Everything goes through your own Jellyfin server.
@Observable @MainActor public final class Connect {
    public static let shared = Connect()
    public var others: [Device] = []; /// The device whose music this phone is showing and controlling, or nil when it is this phone's own.
    public var remote: Device?; public var queue: [Item] = []; public var index = 0; public var position = 0.0; public var source = ""; public var error: String?
    /// Whether Kiku is on screen, and whether the list of devices is.
    @ObservationIgnored public var visible = false; @ObservationIgnored public var choosing = false
    @ObservationIgnored private var socket: URLSessionWebSocketTask?; @ObservationIgnored private var retryAt = Date.distantPast; @ObservationIgnored private var lastBeat = Date.now; @ObservationIgnored private var busyAt = Date.distantPast
    @ObservationIgnored private var polledAt = Date.distantPast; @ObservationIgnored private var hold = Date.distantPast; @ObservationIgnored private var polling = false; @ObservationIgnored private var moving = false; @ObservationIgnored private var line: Task<Void, Never>?
    /// This phone's own session, the devices watching what plays here and until when, and the queue they were last told about.
    @ObservationIgnored private var me: String?; @ObservationIgnored private var watchers: [String: Date] = [:]; @ObservationIgnored private var told: [String]?; @ObservationIgnored private var watchedAt = Date.distantPast; @ObservationIgnored private var empty = 0
    /// The volume the watching devices were last told.
    @ObservationIgnored private var toldVolume = 100
    /// When you last moved another device's volume, and what it said (with its id) while you did: that may still be about an earlier step.
    @ObservationIgnored private var volumeAt = Date.distantPast; @ObservationIgnored private var late: (String, Int)?; @ObservationIgnored private var turning: Task<Void, Never>?
    private static let settle = 1.5
    /// When to send the shared settings again, because the server couldn't be reached.
    @ObservationIgnored private var unsent: Date?
    private var play: Playback { .shared }
    /// Forgets the other devices and who was watching, for when someone else signs in.
    func reset() { hang(); leave(); others = []; error = nil; me = nil; watchers = [:]; told = nil; moving = false; unsent = nil; retryAt = .distantPast }

    public func start() { Task { var last = Date.now; while true { let t = Date.now; tick(t, t.timeIntervalSince(last)); last = t; try? await Task.sleep(for: .seconds(0.5)) } } }
    private func tick(_ t: Date, _ passed: Double) {
        if let r = remote, r.playing { position = min(position + passed * 1000, (r.item?.ms ?? 0) > 0 ? r.item!.ms : .infinity) }
        if play.playing { busyAt = t }
        if let l = late, t.timeIntervalSince(volumeAt) > Self.settle { late = nil; if remote?.id == l.0 { remote?.volume = l.1 } }
        if !watchers.isEmpty, play.volume != toldVolume { tellAll() }
        let want = Store.shared.token != nil && (visible || t.timeIntervalSince(busyAt) < 60)
        if !want { if socket != nil { hang() }; if Store.shared.token == nil, remote != nil || !others.isEmpty { leave(); others = [] } }
        else if socket == nil { if t >= retryAt { dial() } }
        else if t.timeIntervalSince(lastBeat) > 25 { beat() }
        if want, socket != nil, let u = unsent, t >= u { tellSettings(ask: true) }
        if want, visible, t.timeIntervalSince(polledAt) >= (remote != nil || choosing ? 2 : 8) { look() }
    }

    // This phone, controlled by others
    private func dial() {
        retryAt = .now + 10; lastBeat = .now
        guard var c = URLComponents(url: Api.url("/socket", ["deviceId": Store.shared.deviceId]), resolvingAgainstBaseURL: false) else { return }
        guard c.host?.isEmpty == false else { return }; c.scheme = c.scheme == "https" ? "wss" : "ws"; guard let u = c.url else { return }
        let s = URLSession.shared.webSocketTask(with: Api.request(u)); socket = s; s.resume()
        Task {
            do {
                try await Api.controllable(); play.announce(); tellSettings(ask: true)
                while s === socket {
                    let m = try await s.receive(); let d: Data = switch m { case .data(let d): d; case .string(let t): Data(t.utf8); @unknown default: Data() }
                    if s === socket, let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] { try? await heard(o) }
                }
            } catch { if s === socket { hang(); retryAt = .now + 3 } }
        }
    }
    private func beat() { lastBeat = .now; socket?.send(.string(#"{"MessageType":"KeepAlive"}"#)) { _ in } }
    private func hang() { socket?.cancel(with: .normalClosure, reason: nil); socket = nil }
    /// Reconnects through the address in use now.
    public func redial() { hang(); retryAt = .distantPast }

    private func heard(_ m: [String: Any]) async throws {
        let d = m["Data"] as? [String: Any] ?? [:], a = d["Arguments"] as? [String: Any] ?? [:]
        // With control by other devices switched off, only news about the device this phone follows gets through.
        if !Store.shared.shared, ["Playstate", "Play", "GeneralCommand"].contains(m["MessageType"] as? String) { guard let t = a["String"] as? String, t.hasPrefix("kiku:"), let o = (try? JSONSerialization.jsonObject(with: Data(t.dropFirst(5).utf8))) as? [String: Any], o["do"] as? String == "state" else { return } }
        switch m["MessageType"] as? String {
        case "ForceKeepAlive": beat()
        case "Playstate": switch d["Command"] as? String {
            case "PlayPause": play.toggle("another device"); case "Pause", "Stop": play.pause("another device"); case "Unpause": play.resume(); case "NextTrack": play.next(); case "PreviousTrack": play.prev()
            case "Seek": play.seek((d["SeekPositionTicks"] as? Double ?? 0) / 10_000); default: break }
        case "Play":
            let who = Store.shared.userId, list = try await Api.byIds(d["ItemIds"] as? [String] ?? []).filter { $0.type == "Audio" }
            if who != Store.shared.userId { return }
            switch d["PlayCommand"] as? String { case "PlayNext": play.enqueue(list, next: true); case "PlayLast": play.enqueue(list, next: false); default: play.take(list, at: d["StartIndex"] as? Int ?? 0, ms: (d["StartPositionTicks"] as? Double ?? 0) / 10_000) }
        case "GeneralCommand": switch d["Name"] as? String {
            case "SetRepeatMode": play.loop = Device.loop(a["RepeatMode"] as? String)
            case "SetShuffleQueue": if (a["ShuffleMode"] as? String == "Shuffle") != play.shuffle { play.toggleShuffle() }
            case "SendString": if let t = a["String"] as? String, t.hasPrefix("kiku:"), let o = (try? JSONSerialization.jsonObject(with: Data(t.dropFirst(5).utf8))) as? [String: Any] { try await obey(o) }
            default: break }
        default: break }
    }
    /// What one Kiku asks of another, for the things Jellyfin has no command for.
    private func obey(_ o: [String: Any]) async throws {
        // A phone that was asleep gets its messages late. Music shouldn't start long after you asked for it.
        if let t = o["sent"] as? Double, Date.now.timeIntervalSince1970 * 1000 - t > 15_000 { return }
        let who = Store.shared.userId
        func at(_ k: String) -> Int? { play.queue.firstIndex { $0.uid == o[k] as? Int } }
        switch o["do"] as? String {
        case "play":
            let ids = o["ids"] as? [String] ?? [], mine = Set(o["mine"] as? [Int] ?? []), from = o["at"] as? Int ?? 0
            let got = Dictionary(try await Api.byIds(unique(ids)).map { ($0.id, $0) }) { a, _ in a }
            let list = ids.enumerated().compactMap { n, id in got[id].map { i in var i = i; i.manual = mine.contains(n); return (n, i) } }
            if who != Store.shared.userId { return }
            play.take(list.map(\.1), at: list.firstIndex { $0.0 >= from } ?? 0, ms: o["ms"] as? Double ?? 0, from: o["from"] as? String ?? "", mixed: o["shuffle"] as? Bool ?? false, go: o["go"] as? Bool ?? true, loop: Self.loop(o["loop"]))
        case "add": let l = try await Api.byIds(o["ids"] as? [String] ?? []); if who == Store.shared.userId { play.enqueue(l, next: o["next"] as? Bool ?? false) }
        case "pause": play.pause("another device"); case "resume": play.resume(); case "next": play.next(); case "prev": play.prev(); case "seek": play.seek(o["ms"] as? Double ?? 0)
        case "jump": if let n = at("uid") { play.jump(n) }
        case "remove": if let u = o["uid"] as? Int { play.remove(uid: u) }
        case "move": if let a = o["uid"] as? Int, let b = o["to"] as? Int { play.swap(a, b) }
        case "clear": play.clearPicked(); case "shuffle": play.toggleShuffle(); case "loop": play.loop = Self.loop(o["to"]); case "sleep": play.sleep(o["min"] as? Int)
        case "volume": if let v = Shared.volume(o["to"]) { play.volume = v }
        case "settings": adopt(o["settings"], ties: false); if o["ask"] as? Bool == true, let w = o["me"] as? String { let text = settings(nil), before = line; line = Task { await before?.value; try? await Api.tell(w, text) } }
        case "watch": if let w = o["me"] as? String { watchers[w] = .now + 50; told = nil; tellAll() }
        case "state": if o["from"] as? String == remote?.id { try await heardFrom(o) }
        default: break }
    }
    private static func loop(_ n: Any?) -> Playback.Loop { let i = n as? Int ?? 0; return Device.loops.indices.contains(i) ? Device.loops[i].1 : .off }
    private func unique(_ l: [String]) -> [String] { var s = Set<String>(); return l.filter { s.insert($0).inserted } }

    private var marks: [String: Any] { Store.shared.marks.mapValues { [$0.value, $0.at] } }
    private func settings(_ me: String?) -> String {
        var o: [String: Any] = ["do": "settings", "settings": marks]; if let me { o["ask"] = true; o["me"] = me }
        return "kiku:" + String(decoding: (try? JSONSerialization.data(withJSONObject: o)) ?? Data(), as: UTF8.self)
    }
    /// Sends the shared settings to your other devices. With `ask` they answer with theirs, to catch up on what changed while this one was away.
    func tellSettings(ask: Bool = false) {
        if Store.shared.token == nil { return }; unsent = nil; tellAll()
        let before = line, who = Store.shared.userId; line = Task { await before?.value; if who != Store.shared.userId { return }; do { let all = try await Api.sessions()
            let text = settings(ask ? all.first { $0.kiku && $0.id == Store.shared.deviceId }?.session : nil)
            for d in all where d.kiku && d.open && d.id != Store.shared.deviceId && d.user == Store.shared.userId {
                // A device that has just left asks for the settings when it is back.
                do { try await Api.tell(d.session, text) } catch let e as ApiError where e.code < 500 {} }
        } catch { if who == Store.shared.userId { unsent = .now + 10 } } }
    }
    private func adopt(_ theirs: Any?, ties: Bool) {
        guard let theirs = theirs as? [String: Any] else { return }
        let new = Shared.newer(Store.shared.marks, theirs, now: Int(Date.now.timeIntervalSince1970 * 1000), ties: ties); if !new.isEmpty { Store.shared.adopt(new) }
    }

    /// Tells the devices watching this one what plays here, and the queue whenever it has changed.
    public func tellAll() {
        if Store.shared.quiet { return } // Private listening: other devices can't see what plays.
        watchers = watchers.filter { $0.value > .now }; guard !watchers.isEmpty, let i = play.current else { return }
        let list = play.queue.dropFirst(max(0, play.index - 50)).prefix(500).map { $0.id + " " + Self.tag($0) }
        var o: [String: Any] = ["do": "state", "from": Store.shared.deviceId, "entry": Self.tag(i), "ms": Int(play.position), "playing": play.active, "loop": Device.number(play.loop), "shuffle": play.shuffle, "source": play.source, "settings": marks]
        toldVolume = play.volume; if Store.shared.shared { o["volume"] = toldVolume }
        if list != told { told = list; o["queue"] = list }
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }; let s = "kiku:" + String(decoding: d, as: UTF8.self)
        for w in watchers.keys { let before = line; line = Task { await before?.value; do { try await Api.tell(w, s) } catch { told = nil } } }
    }

    // Other devices, controlled from this phone
    private func heardFrom(_ o: [String: Any]) async throws {
        let id = o["from"] as? String, entry = o["entry"] as? String; if remote?.user == Store.shared.userId { adopt(o["settings"], ties: true) } // Only between devices of one account.
        if let q = (o["queue"] as? [String])?.map({ $0.components(separatedBy: " ") }) {
            var have = Dictionary(queue.map { ($0.id, $0) }) { a, _ in a }; for i in try await Api.byIds(unique(q.map { $0[0] }).filter { have[$0] == nil }) { have[i.id] = i }
            guard remote?.id == id else { return }
            queue = q.compactMap { e in guard e.count == 2, var i = have[e[0]] else { return nil }; i.manual = e[1].hasSuffix("m"); i.uid = Int(i.manual ? String(e[1].dropLast()) : e[1]) ?? 0; return i }
        }
        guard let n = queue.firstIndex(where: { Self.tag($0) == entry }), var r = remote else { watchedAt = .distantPast; return }
        index = n; position = o["ms"] as? Double ?? 0; source = o["source"] as? String ?? ""
        r.item = queue[n]; r.entry = entry; r.playing = o["playing"] as? Bool ?? false; r.loop = Self.loop(o["loop"]); r.shuffle = o["shuffle"] as? Bool ?? false; r.tunes = o["settings"] != nil
        let v = Shared.volume(o["volume"]); if Date.now.timeIntervalSince(volumeAt) > Self.settle { r.volume = v } else { late = v.map { (r.id, $0) } }
        remote = r
    }
    private func look() { if polling { return }; polling = true; polledAt = .now; Task { defer { polling = false }
        let asked = Date.now, who = Store.shared.userId; guard let all = try? await Api.sessions(), who == Store.shared.userId else { return }; me = all.first { $0.kiku && $0.id == Store.shared.deviceId }?.session; let list = all.filter { $0.id != Store.shared.deviceId }
        let shown = list.filter(\.open); if others != shown { others = shown }; if moving || asked < hold { return }
        if let r = remote { let n = list.first { $0.id == r.id }
            // Between two songs the server says nothing plays for a moment, so look twice.
            if let n, n.item != nil { empty = 0; follow(n) } else { empty += 1; if n == nil || empty > 1 { empty = 0; leave() } } }
        else if Store.shared.together, !play.active, let d = list.first(where: { $0.kiku && $0.open && !$0.alone && $0.playing && $0.item?.type == "Audio" }) { follow(d) }
    } }
    private func leave() { remote = nil; queue = []; index = 0; source = ""; watchedAt = .distantPast }
    /// Share stream: off means this device always plays its own music. What another device plays carries on there. Choosing a device yourself still works.
    public func together(_ on: Bool) { Store.shared.together = on; if !on, remote != nil, !moving { leave() }; redial(); polledAt = .distantPast }
    /// Music started on this phone itself, for example from the lock screen.
    public func playingHere() { if remote != nil, !moving { leave() } }
    private func follow(_ d: Device) {
        let old = remote, same = old?.id == d.id && old?.entry == d.entry && old?.item?.id == d.item?.id
        // Another Kiku says itself where it is; the server only knows roughly.
        if !same || !d.kiku && (!d.playing || abs(position - d.ms) > 2500) { position = d.ms }
        if old?.id != d.id { watchedAt = .distantPast }
        var d = d; if d.kiku, let old, old.id == d.id { d.volume = old.volume; d.tunes = old.tunes }; remote = d
        if let n = queue.firstIndex(where: { Self.tag($0) == d.entry }) ?? queue.firstIndex(where: { $0.id == d.item?.id }) { index = n } else { queue = d.item.map { [$0] } ?? []; index = 0; watchedAt = .distantPast }
        if d.kiku, let me, Date.now.timeIntervalSince(watchedAt) > 20 { watchedAt = .now; let before = line; line = Task { await before?.value; try? await Api.tell(d.session, #"kiku:{"do":"watch","me":"\#(me)"}"#) } }
    }
    /// A song's place in the queue as other devices see it, with an m when it was added by hand.
    public static func tag(_ i: Item) -> String { "\(i.uid)" + (i.manual ? "m" : "") }

    /// Commands go out one at a time, in the order they were given.
    private func act(_ d: Device, _ f: @escaping @MainActor () async throws -> Void) { hold = .now + 0.9; let before = line; line = Task { await before?.value
        do { try await f() } catch { self.error = "Couldn't reach \(d.name)." }; hold = .now + 0.5; polledAt = .now - 1.3 } }
    private func ask(_ d: Device, _ what: String, _ o: [String: Any] = [:]) { act(d) {
        let data = try JSONSerialization.data(withJSONObject: o.merging(["do": what, "sent": Int(Date.now.timeIntervalSince1970 * 1000)]) { a, _ in a }); try await Api.tell(d.session, "kiku:" + String(decoding: data, as: UTF8.self)) } }
    private func only(_ d: Device) -> Bool { if !d.kiku { error = "\(d.name) can't do that from Kiku." }; return d.kiku }
    public func toggle() { guard let d = remote else { return }; remote?.playing.toggle(); if d.kiku { ask(d, d.playing ? "pause" : "resume") } else { act(d) { try await Api.press(d.session, d.playing ? "Pause" : "Unpause") } } }
    public func next() { guard let d = remote else { return }; if d.kiku { ask(d, "next") } else { act(d) { try await Api.press(d.session, "NextTrack") } } }
    public func prev() { guard let d = remote else { return }; if d.kiku { ask(d, "prev") } else { act(d) { try await Api.press(d.session, "PreviousTrack") } } }
    /// Turns the other device up or down. While you drag, it hears four times a second at most, and always where you ended.
    public func volume(_ to: Int) { guard let d = remote, d.volume != nil else { return }
        remote?.volume = min(100, max(0, to)); volumeAt = .now; if turning != nil { return }
        turning = Task { var sent: Int?
            while let r = remote, r.id == d.id, let v = r.volume, v != sent {
                sent = v; if r.kiku { ask(r, "volume", ["to": v]) } else { act(r) { try await Api.volume(r.session, v) } }; try? await Task.sleep(for: .seconds(0.25)) }
            turning = nil } }
    public func seek(_ ms: Double) { guard let d = remote else { return }; position = ms; if d.kiku { ask(d, "seek", ["ms": Int(ms)]) } else { act(d) { try await Api.press(d.session, "Seek", ms) } } }
    public func jump(_ n: Int) { guard let d = remote, queue.indices.contains(n), only(d) else { return }; index = n; position = 0; ask(d, "jump", ["uid": queue[n].uid]) }
    public func shuffle() { guard let d = remote, only(d) else { return }; remote?.shuffle.toggle(); ask(d, "shuffle") }
    public func loop(_ l: Playback.Loop) { guard let d = remote, only(d) else { return }; remote?.loop = l; ask(d, "loop", ["to": Device.number(l)]) }
    public func remove(_ uid: Int) { guard let d = remote, let n = queue.firstIndex(where: { $0.uid == uid }), n > index, only(d) else { return }; queue.remove(at: n); ask(d, "remove", ["uid": uid]) }
    public func swap(_ a: Int, _ b: Int) { guard let d = remote, let x = queue.firstIndex(where: { $0.uid == a }), let y = queue.firstIndex(where: { $0.uid == b }), x > index, y > index, only(d) else { return }
        queue.insert(queue.remove(at: x), at: y); ask(d, "move", ["uid": a, "to": b]) }
    public func clearPicked() { if let d = remote, only(d) { ask(d, "clear") } }
    public func sleep(_ m: Int?) { if let d = remote, only(d) { ask(d, "sleep", m.map { ["min": $0] } ?? [:]) } }
    public func enqueue(_ items: [Item], next: Bool) { guard let d = remote else { return }; let ids = items.prefix(500).map(\.id)
        if d.kiku { ask(d, "add", ["ids": ids, "next": next]) } else { act(d) { try await Api.start(d.session, Array(ids.prefix(200)), next ? "PlayNext" : "PlayLast") } } }
    /// Puts a list on the device. Very long ones are cut to the 500 songs around the one that plays.
    public func play(_ d: Device, _ all: [Item], at: Int, ms: Double = 0, from: String = "", shuffle: Bool = false, go: Bool = true, loop: Playback.Loop = .off) {
        let most = d.kiku ? 500 : 200, first = all.count <= most ? 0 : min(max(0, at - 50), all.count - most), list = Array(all.dropFirst(first).prefix(most)), n = at - first
        queue = list.enumerated().map { k, i in var i = i; i.uid = -1 - k; return i }; index = n; position = ms
        var r = d; r.item = list[n]; r.playing = go; r.ms = ms; r.entry = Self.tag(queue[n]); r.shuffle = shuffle; r.loop = loop; remote = r; source = from; watchedAt = .distantPast
        if d.kiku { ask(d, "play", ["ids": list.map(\.id), "mine": list.indices.filter { list[$0].manual }, "at": n, "ms": Int(ms), "from": from, "shuffle": shuffle, "go": go, "loop": Device.number(loop)]) }
        else { act(d) { try await Api.start(d.session, list.map(\.id), "PlayNow", n, ms) } }
    }

    /// Moves the music to `d`, or to this phone when it is nil.
    public func move(to d: Device?) {
        if moving { return }; let deck = Deck.shared, was = remote, song = deck.current
        guard let d else { guard let was else { return }; let list = queue.isEmpty ? song.map { [$0] } ?? [] : queue, n = index, ms = position, from = source
            leave(); play.take(list, at: n, ms: ms, from: from, mixed: was.shuffle, go: was.playing, loop: was.loop); return halt(was) }
        if d.id == was?.id { return }
        // Nothing on here, but it is already playing: just take control of it.
        if !play.active, was == nil, d.item != nil, d.playing { return follow(d) }
        guard let song else { error = "Play a song first, then choose \(d.name)."; return }
        let list = deck.queue.isEmpty ? [song] : deck.queue, n = deck.index, ms = deck.position, go = deck.playing || deck.buffering, loop = deck.loop, mixed = deck.shuffle, from = deck.source
        moving = true; if let was { halt(was) } else { play.pause("moving to another device") }
        play(d, list, at: n, ms: ms, from: from, shuffle: mixed, go: go, loop: loop)
        Task {
            var ok = false; let end = Date.now + 9
            while !ok, .now < end { try? await Task.sleep(for: .seconds(0.7)); ok = (try? await Api.sessions().contains { $0.id == d.id && $0.item?.id == song.id && $0.playing == go }) ?? false }
            moving = false
            // It may still start late, so tell it not to before carrying on here.
            if ok { polledAt = .distantPast } else { leave(); let before = line; line = Task { await before?.value; if d.kiku { try? await Api.tell(d.session, #"kiku:{"do":"pause"}"#) } else { try? await Api.press(d.session, "Pause") } }; if was == nil, go { play.resume() }; error = "\(d.name) didn't answer. Open Kiku on it and try again." }
        }
    }
    private func halt(_ d: Device) { if d.kiku { ask(d, "pause") } else { act(d) { try await Api.press(d.session, "Pause") } } }
}

/// What the screens show and control: this phone's own music, or another device's when that is where it plays.
@MainActor public final class Deck {
    public static let shared = Deck()
    private var c: Connect { .shared }; private var p: Playback { .shared }; private var r: Device? { c.remote }
    public var queue: [Item] { r != nil ? c.queue : p.queue }; public var index: Int { r != nil ? c.index : p.index }
    public var current: Item? { r != nil ? (c.queue.indices.contains(c.index) ? c.queue[c.index] : r?.item) : p.current }
    public var playing: Bool { r?.playing ?? p.playing }; public var buffering: Bool { r == nil && p.buffering }; public var position: Double { r != nil ? c.position : p.position }; public var exact: Double { r != nil ? c.position : p.exact }; public var gliding: Bool { r != nil || p.gliding }; public var duration: Double { r != nil ? current?.ms ?? 0 : p.duration }
    public var shuffle: Bool { r?.shuffle ?? p.shuffle }; public var loop: Playback.Loop { r?.loop ?? p.loop }; public var source: String { r != nil ? c.source : p.source }
    public var picked: [Item] { Array(queue.dropFirst(index + 1).prefix { $0.manual }) }
    /// Everything has been played: the last song stopped at its end (or was put back to its start).
    public func over() -> Bool { !playing && !buffering && index >= queue.count - 1 && (position < 100 || position > duration - 500) }
    public func toggle() { r != nil ? c.toggle() : p.toggle() }
    public func next() { r != nil ? c.next() : p.next() }
    public func prev() { r != nil ? c.prev() : p.prev() }
    public func seek(_ ms: Double) { r != nil ? c.seek(ms) : p.seek(ms) }
    public func jump(_ n: Int) { r != nil ? c.jump(n) : p.jump(n) }
    public func cycleLoop() { let l: Playback.Loop = loop == .off ? .all : loop == .all ? .one : .off; if r != nil { c.loop(l) } else { p.loop = l } }
    public func toggleShuffle() { r != nil ? c.shuffle() : p.toggleShuffle() }
    public func clearPicked() { r != nil ? c.clearPicked() : p.clearPicked() }
    public func remove(uid: Int) { r != nil ? c.remove(uid) : p.remove(uid: uid) }
    public func swap(_ a: Int, _ b: Int) { r != nil ? c.swap(a, b) : p.swap(a, b) }
    public func sleep(_ m: Int?) { r != nil ? c.sleep(m) : p.sleep(m) }
    public var sleepAt: Date? { r != nil ? nil : p.sleepAt }; public var sleepAfterSong: Bool { r == nil && p.sleepAfterSong }
    public func enqueue(_ items: [Item], next: Bool) { r != nil ? c.enqueue(items, next: next) : p.enqueue(items, next: next) }
    public func play(_ items: [Item], at: Int = 0, from: String = "", shuffled: Bool = false) {
        guard let d = r else { return p.play(items, at: at, from: from, shuffled: shuffled) }; if items.isEmpty { return }
        let l = items.map { var i = $0; i.manual = false; return i }; c.play(d, shuffled ? l.shuffled() : l, at: shuffled ? 0 : min(max(0, at), l.count - 1), from: from, shuffle: shuffled)
    }
}
