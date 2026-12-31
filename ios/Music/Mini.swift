#if os(macOS)
import SwiftUI

/// The player screen in a small window that stays above other apps: cover, controls, then words or queue.
@available(macOS 15, *) public struct MiniPlayer<V: View>: View { let other: String?, back: () -> Void, main: () -> Void; @ViewBuilder let instead: (CGSize) -> V
    let deck = Deck.shared, ui = MusicUi.shared; @AppStorage("miniSide") private var side = "words"
    /// `back` returns to the main window, `main` only brings it up beside this one. While something else in the app has the sound, `other` is its title and `instead` is drawn in place of the song.
    public init(other: String? = nil, back: @escaping () -> Void, main: @escaping () -> Void, @ViewBuilder instead: @escaping (CGSize) -> V) { self.other = other; self.back = back; self.main = main; self.instead = instead }
    public var body: some View { GeometryReader { g in VStack(spacing: 0) {
        if let other { bar(other) { EmptyView() }; instead(g.size) }
        else if let c = deck.current { song(c, g.size) }
        else { bar("") { EmptyView() }; Spacer(); Text("Nothing playing").font(T.h2); Text("Pick a song in \(kit.name).").font(T.data).foregroundStyle(T.sub).padding(.top, 4); Pill(text: "Open \(kit.name)", main: true, run: back).padding(.top, 14); Spacer() }
    }.frame(width: g.size.width, height: g.size.height).background { backdrop } }
        .ignoresSafeArea().frame(minWidth: 320, maxWidth: .infinity, minHeight: 540, maxHeight: .infinity).foregroundStyle(T.ink).tint(T.acc).preferredColorScheme(T.light ? .light : .dark)
        // Menus that ask something need the main window, which the mini player hid.
        .onChange(of: ui.credits?.id) { if ui.credits != nil { main() } }.onChange(of: ui.naming?.count) { if ui.naming != nil { main() } } }
    /// The cover's colours fading into the theme's background.
    private var backdrop: some View { T.bg.overlay { if other == nil, let c = deck.current { Pic(url: c.art(480)).blur(radius: 60).scaleEffect(1.4).opacity(T.light ? 0.4 : 0.55).mask { LinearGradient(colors: [.black, .black.opacity(0.25)], startPoint: .top, endPoint: .bottom) }.id(c.imageId) } }.clipped().accessibilityHidden(true) }
    /// Sits beside the window's own close buttons.
    private func bar<M: View>(_ text: String, @ViewBuilder more: () -> M) -> some View { HStack(spacing: 4) { Text(text).font(T.data).foregroundStyle(Connect.shared.remote == nil ? T.sub : T.acc).lineLimit(1).frame(maxWidth: .infinity); more(); Tool("arrow.up.left.and.arrow.down.right", "Back to the main window", size: 12, back) }
        .padding(.leading, 78).padding(.trailing, 8).frame(height: 32).contentShape(Rectangle()).gesture(WindowDragGesture()) }
    private func words(_ c: Item) -> some View { VStack(alignment: .leading, spacing: 2) { Text(c.name).font(T.h2).lineLimit(1).help(c.name); Text(c.artist).font(T.data).foregroundStyle(T.sub).lineLimit(1).marked(c.id) } }
    @ViewBuilder private func song(_ c: Item, _ s: CGSize) -> some View { let away = Connect.shared.remote, art = min(s.width - 48, s.height - 500), big = art >= 180
        bar(away.map { "Playing on \($0.name)" } ?? (Store.shared.quiet ? "Private session" : deck.source.isEmpty ? "Your library" : "From \(deck.source)")) {
            Menu { MusicMenu(item: c); SleepMenu() } label: { Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).frame(width: 28, height: 26).contentShape(Rectangle()) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("More") }
        if big { Sleeve(item: c, size: art, corner: 12).shadow(color: .black.opacity(0.3), radius: 14, y: 6).padding(.vertical, 8).gesture(WindowDragGesture()) }
        VStack(spacing: 6) {
            HStack(spacing: 10) { if !big { Sleeve(item: c, size: 56, corner: 8) }; words(c).frame(maxWidth: .infinity, alignment: .leading); Tool(ui.liked(c) ? "heart.fill" : "heart", ui.liked(c) ? "Unlike" : "Like", ui.liked(c), size: 16) { ui.like(c) } }
            VStack(spacing: 0) { Scrub(at: deck.position, long: deck.duration, height: 4) { deck.seek($0) }; HStack { Text(clock(deck.position)); Spacer(); Text("-" + clock(deck.duration - deck.position)) }.font(T.data).foregroundStyle(T.sub) }
            controls
            HStack(spacing: 6) {
                if let away { Outputs(); if let v = away.volume { Image(systemName: "speaker.wave.2.fill").foregroundStyle(T.sub).accessibilityHidden(true); Slider(value: Binding { Double(v) } set: { Connect.shared.volume(Int($0.rounded())) }, in: 0...100).controlSize(.mini).accessibilityLabel("Volume of \(away.name)") } else { Spacer() } }
                else { Outputs(); kit.volume } }
            HStack(spacing: 8) { ForEach([("words", "Lyrics"), ("queue", "Queue")], id: \.0) { k, n in Pill(text: n, on: side == k) { side = k } } }.padding(.top, 2)
        }.padding(.horizontal, 16).padding(.top, 4)
        Group { if side == "queue" { QueueList() } else { Words(song: c, size: 18).id(c.id) } }.padding(.horizontal, 8).frame(maxWidth: .infinity, maxHeight: .infinity).clipped() }
    private var controls: some View { let l = deck.loop, on = deck.playing || deck.buffering; return HStack(spacing: 0) {
        Tool("shuffle", deck.shuffle ? "Shuffle is on" : "Shuffle is off", deck.shuffle, size: 15) { deck.toggleShuffle() }; Spacer()
        Tool("backward.fill", "Previous", size: 19) { deck.prev() }; Spacer()
        Button { deck.toggle() } label: { Image(systemName: on ? "pause.fill" : "play.fill").font(.system(size: 20, weight: .bold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(T.bg).frame(width: 48, height: 48).background(T.ink, in: Circle()).contentShape(Circle()) }.buttonStyle(Press()).help(on ? "Pause" : "Play").accessibilityLabel(on ? "Pause" : "Play"); Spacer()
        Tool("forward.fill", "Next", size: 19) { deck.next() }; Spacer()
        Tool(l == .one ? "repeat.1" : "repeat", l == .off ? "Repeat is off" : l == .all ? "Repeating everything" : "Repeating this song", l != .off, size: 15) { deck.cycleLoop() } } }
}
#endif
