import SwiftUI

/// What is playing, along the bottom of the window.
struct MusicBar: View { let deck = Deck.shared, ui = MusicUi.shared
    var body: some View { if let c = deck.current { HStack(spacing: 18) {
        Button { ui.playerOpen = true } label: { HStack(spacing: 12) { Sleeve(item: c, size: 44, corner: 8); VStack(alignment: .leading, spacing: 1) { Text(c.name).font(T.label); Text(Connect.shared.remote.map { "Playing on \($0.name)" } ?? c.artist).font(T.data).foregroundStyle(Connect.shared.remote == nil ? T.sub : T.acc).marked(c.id) }.lineLimit(1) }.contentShape(Rectangle()) }.buttonStyle(Press()).accessibilityLabel("Open player, \(c.name)" + (Asian.marked.contains(c.id) ? ", Explicit" : "")).contextMenu { MusicMenu(item: c) }.frame(minWidth: 130, maxWidth: 230, alignment: .leading)
        VStack(spacing: 0) { Transport(size: 15); HStack(spacing: 8) { Text(clock(deck.position)); Scrub(at: deck.position, long: deck.duration, height: 4) { deck.seek($0) }; Text(clock(deck.duration)) }.font(T.data).foregroundStyle(T.sub) }.frame(maxWidth: .infinity)
        HStack(spacing: 2) { Tool(ui.liked(c) ? "heart.fill" : "heart", ui.liked(c) ? "Unlike" : "Like", ui.liked(c)) { ui.like(c) }; Tool("quote.bubble", "Lyrics and queue") { ui.playerOpen = true }
            if let mini = kit.mini { Tool("pip", "Mini player") { mini() } }; Outputs(); if let v = kit.volume { v.frame(width: 104) }
        }
    }.foregroundStyle(T.ink).padding(.horizontal, 14).padding(.vertical, 7).floated().frame(maxWidth: 1000).padding(.horizontal, EDGE).padding(.bottom, 12) } } }
/// A button that is only a picture. `name` says what it does.
public struct Tool: View { let icon: String, name: String, on: Bool, size: Double, run: () -> Void; public init(_ i: String, _ n: String, _ on: Bool = false, size: Double = 14, _ f: @escaping () -> Void) { icon = i; name = n; self.on = on; self.size = size; run = f }
    public var body: some View { Button(action: run) { Image(systemName: icon).font(.system(size: size, weight: .semibold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(on ? T.acc : T.ink).frame(width: max(size * 2.2, TOUCH ? 44 : 0), height: max(size * 2.1, TOUCH ? 44 : 0)).contentShape(Rectangle()) }.buttonStyle(Press()).help(name).accessibilityLabel(name) } }
struct Transport: View { var size = 15.0; let deck = Deck.shared
    var body: some View { let l = deck.loop; HStack(spacing: TOUCH ? 2 : size * 0.7) { Tool("shuffle", deck.shuffle ? "Shuffle is on" : "Shuffle is off", deck.shuffle, size: size * 0.9) { deck.toggleShuffle() }; Tool("backward.fill", "Previous", size: size) { deck.prev() }; Tool(deck.playing || deck.buffering ? "pause.fill" : "play.fill", deck.playing || deck.buffering ? "Pause" : "Play", size: size * 1.5) { deck.toggle() }; Tool("forward.fill", "Next", size: size) { deck.next() }; Tool(l == .one ? "repeat.1" : "repeat", l == .off ? "Repeat is off" : l == .all ? "Repeating everything" : "Repeating this song", l != .off, size: size * 0.9) { deck.cycleLoop() } } } }
/// Where the music plays: this device, a speaker, or another device with Kiku.
public struct DeviceMenu: View { public init() {}
    public var body: some View { let c = Connect.shared
    Menu("Play on", systemImage: "hifispeaker.and.homepod") { Toggle("This \(DEVICE)", isOn: Binding { c.remote == nil } set: { _ in c.move(to: nil) }); ForEach(c.others) { d in Toggle(d.name, isOn: Binding { c.remote?.id == d.id } set: { _ in c.move(to: d) }) }; if c.others.isEmpty { Text("Open Kiku on another device to see it here") } } } }
struct Outputs: View { var body: some View { HStack(spacing: 0) { kit.airplay.frame(width: TOUCH ? 44 : 30, height: TOUCH ? 44 : 30).help("AirPlay"); DeviceMenu().labelStyle(.iconOnly).menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).foregroundStyle(Connect.shared.remote == nil ? T.ink : T.acc).frame(width: TOUCH ? 44 : 32, height: TOUCH ? 44 : 30).help("Play on another device").onHover { Connect.shared.choosing = $0 } } } }
public struct SleepMenu: View { let deck = Deck.shared; public init() {}
    public var body: some View { Menu("Sleep timer", systemImage: "moon") { if let t = deck.sleepAt { Text("Stops at \(t.formatted(date: .omitted, time: .shortened))") } else if deck.sleepAfterSong { Text("Stops after this song") }; ForEach(SLEEPS, id: \.1) { t, m in Button(m == 0 ? "After this song" : "In \(t)") { deck.sleep(m) } }; if deck.sleepAt != nil || deck.sleepAfterSong { Button("Turn off") { deck.sleep(nil) } } } } }

/// The player: the cover and controls on one side, words, queue or credits on the other.
struct NowPage: View { let deck = Deck.shared, ui = MusicUi.shared; @State private var side = "words"
    var body: some View { ZStack { if let c = deck.current {
        T.bg.overlay { Pic(url: c.art(480)).blur(radius: 90).opacity(T.light ? 0.35 : 0.5).scaleEffect(1.3).id(c.imageId).transition(.opacity) }.clipped().animation(.easeInOut(duration: 0.8), value: c.imageId).ignoresSafeArea().accessibilityHidden(true)
        VStack(spacing: 0) {
            HStack(spacing: 8) { Pill(text: "", icon: "chevron.down") { ui.playerOpen = false }.help("Close player").accessibilityLabel("Close player")
                if let mini = kit.mini { Pill(text: "Mini player", icon: "pip", run: mini) }
                Spacer(); ForEach([("words", "Lyrics"), ("queue", "Queue"), ("credits", "Credits")], id: \.0) { k, n in Pill(text: n, on: side == k) { side = k } } }.padding(.horizontal, EDGE).padding(.top, 10)
            GeometryReader { g in let slim = g.size.width < 640, l = slim ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 44)); l { deckView(c, slim ? 180 : min(g.size.height - 230, g.size.width * 0.4, 460)).frame(width: slim ? nil : g.size.width * 0.42, height: slim ? 440 : nil); Group { switch side { case "queue": QueueList(); case "credits": CreditList(song: c).id(c.id); default: Words(song: c).id(c.id) } }.frame(maxWidth: .infinity, maxHeight: .infinity) }.padding(.horizontal, EDGE) } }
    } else { Color.clear.onAppear { ui.playerOpen = false } } }.foregroundStyle(T.ink).tint(T.acc) }
    private func deckView(_ c: Item, _ size: Double) -> some View { VStack(spacing: 14) { Spacer(minLength: 0)
        Sleeve(item: c, size: max(140, size), corner: 16).shadow(color: .black.opacity(0.35), radius: 28, y: 12).scaleEffect(deck.playing || deck.buffering ? 1 : 0.94).animation(.spring(duration: 0.5), value: deck.playing)
        HStack(alignment: .top, spacing: 10) { VStack(alignment: .leading, spacing: 2) { Text(c.name).font(T.h1(26)).lineLimit(2); Button { ui.openArtist(c) } label: { Text(c.artist).font(T.text).foregroundStyle(T.sub).lineLimit(1) }.buttonStyle(Press()).help("Go to artist").marked(c.id); if !deck.source.isEmpty { Text("From \(deck.source)").font(T.data).foregroundStyle(T.sub).lineLimit(1) } }; Spacer(minLength: 0)
            Tool(ui.liked(c) ? "heart.fill" : "heart", ui.liked(c) ? "Unlike" : "Like", ui.liked(c), size: 18) { ui.like(c) }; Menu { MusicMenu(item: c) } label: { Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).frame(width: 36, height: 38).contentShape(Rectangle()) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("More") }.padding(.top, 6)
        VStack(spacing: 0) { Scrub(at: deck.position, long: deck.duration, height: 5) { deck.seek($0) }; HStack { Text(clock(deck.position)); Spacer(); Text("-" + clock(deck.duration - deck.position)) }.font(T.data).foregroundStyle(T.sub) }
        Transport(size: 21)
        HStack(spacing: 6) { SleepMenu().labelStyle(.iconOnly).menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).foregroundStyle(deck.sleepAt != nil || deck.sleepAfterSong ? T.acc : T.ink).frame(width: TOUCH ? 44 : 32, height: TOUCH ? 44 : 30).help("Sleep timer"); Outputs()
            if let v = kit.volume { v.frame(maxWidth: 170) } else if Connect.shared.remote == nil { OwnVolume().frame(maxWidth: 170) } }
        if let r = Connect.shared.remote { Text("Playing on \(r.name)").font(T.data).foregroundStyle(T.acc) } else if Store.shared.quiet { Text("Private session").font(T.data).foregroundStyle(T.acc) }
        Spacer(minLength: 0) } }
}
/// The music's own volume, shown from when another device turned it down: an iPad's buttons can't bring that back.
struct OwnVolume: View { let play = Playback.shared; @State private var shown = false
    var body: some View { HStack(spacing: 6) { if shown || play.volume < 100 {
        Image(systemName: "speaker.wave.2.fill").foregroundStyle(T.sub).accessibilityHidden(true)
        Slider(value: Binding { Double(play.volume) } set: { play.volume = Int($0.rounded()) }, in: 0...100).accessibilityLabel("Volume of the music on this \(DEVICE)") } }
        .onChange(of: play.volume, initial: true) { if play.volume < 100 { shown = true } } } } // It stays at 100, or it would go from under your finger.
/// The line being sung at `ms`, or -1 before the first.
public func sung(_ l: [LyricLine], _ ms: Double) -> Int { l.lastIndex { $0.ms.map { $0 <= ms + 150 } ?? false } ?? -1 }
struct Words: View { let song: Item; var size = 27.0; let deck = Deck.shared; @State private var lines: [LyricLine]?; @State private var at = -1; @State private var over = false
    var body: some View { let synced = lines?.contains { $0.ms != nil } ?? false
        ScrollViewReader { p in ScrollView { VStack(alignment: .leading, spacing: 4) {
            if let lines { if lines.isEmpty { Text("No lyrics for this song.").font(T.h2).foregroundStyle(T.sub) } else if !synced { Text("These lyrics aren't timed to the song.").font(T.data).foregroundStyle(T.sub).padding(.bottom, 8) }
                ForEach(lines.indices, id: \.self) { n in let l = lines[n]; Button { if let ms = l.ms { deck.seek(ms) } } label: { Text(l.text.isEmpty ? (synced ? "♪" : " ") : l.text).font(T.h1(synced ? size : min(size, 20))).multilineTextAlignment(.leading).opacity(!synced || n == at ? 1 : 0.38).animation(.easeOut(duration: 0.3), value: at).padding(.vertical, synced ? 7 : 1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(n == at ? .isSelected : []).id(n) } }
            else { ProgressView().frame(maxWidth: .infinity, minHeight: 200) }
        }.padding(.top, size * 2).padding(.bottom, size * 11) }.scrollIndicators(.never).onHover { over = $0 }
            .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.09), .init(color: .black, location: 0.85), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            .onChange(of: at) { was, _ in if at >= 0 { withAnimation(was < 0 ? nil : .smooth(duration: 0.5)) { p.scrollTo(at, anchor: UnitPoint(x: 0, y: 0.32)) } } } }
        .task { do { lines = try await Api.lyrics(song) { lines = $0 } } catch { if lines == nil { lines = [] } } }
        .task(id: synced) { while synced, !Task.isCancelled { let n = sung(lines ?? [], deck.exact); if n != at { at = n }; try? await Task.sleep(for: .milliseconds(100)) } } } }
struct QueueList: View { let deck = Deck.shared; @State private var target: Int?
    var body: some View { let q = deck.queue, now = deck.index, picked = deck.picked.count
        ScrollView { LazyVStack(alignment: .leading, spacing: 2) {
            if now + 1 >= q.count { Text(Store.shared.endless ? "Similar songs carry on after this one." : "Nothing after this song.").font(T.text).foregroundStyle(T.sub).padding(10) }
            ForEach(Array(q.enumerated().dropFirst(now + 1)), id: \.element.uid) { n, s in
                if n == now + 1, picked > 0 { HStack { Text("Next in queue").font(T.h2).foregroundStyle(T.head); Spacer(); Button("Clear") { deck.clearPicked() }.buttonStyle(Press()).font(T.label).foregroundStyle(T.acc) }.padding(10) }
                if n == now + 1 + picked { Text(deck.source.isEmpty ? "Next up" : "Next from \(deck.source)").font(T.h2).foregroundStyle(T.head).lineLimit(1).padding(10) }
                SongLine(songs: q, n: n, uid: s.uid, play: { deck.jump(n) }).overlay(alignment: .top) { if target == s.uid { T.acc.frame(height: 2) } }.draggable("\(s.uid)").dropDestination(for: String.self) { l, _ in guard let u = l.first.flatMap({ Int($0) }) else { return false }; deck.swap(u, s.uid); return true } isTargeted: { target = $0 ? s.uid : target == s.uid ? nil : target } }
        }.padding(.vertical, 24) }.scrollIndicators(.never) } }
struct CreditList: View { let song: Item; let ui = MusicUi.shared; @State private var all: [Credit]?
    var body: some View { ScrollView { VStack(alignment: .leading, spacing: 4) { if let all { if all.isEmpty { Text("This song's file doesn't say who made it.").font(T.text).foregroundStyle(T.sub) }
        ForEach(all, id: \.self) { c in Button { if let id = c.id { ui.credits = nil; ui.open(Item(id: id, name: c.name, type: "MusicArtist", imageId: id)) } } label: { VStack(alignment: .leading, spacing: 1) { Text(c.name).font(T.h2); Text(c.roles.joined(separator: ", ")).font(T.data).foregroundStyle(T.sub) }.padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(Press()).disabled(c.id == nil) } } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
        if let a = song.artistId { AboutArtist(id: a, title: "About the artist", name: song.main).padding(.top, 28) } }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 24) }.scrollIndicators(.never).task { all = Api.keptCredits(song.id); if let l = try? await Api.credits(song.id) { all = l } else if all == nil { all = [] } } } }
