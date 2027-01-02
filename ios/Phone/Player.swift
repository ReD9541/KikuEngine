#if os(iOS)
import KikuMusic
import SwiftUI
import AVKit

/// Apple's own button for picking speakers, headphones and TVs, with nothing drawn, laid over a row so a tap on the row is a tap on it.
struct AirPlay: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView { let v = AVRoutePickerView(); v.tintColor = .clear; v.activeTintColor = .clear; return v }
    func updateUIView(_ v: AVRoutePickerView, context: Context) {}
}

struct BigPlay: View { let size: Double, bg: Color, fg: Color; let play = Deck.shared
    var body: some View { Button { play.toggle() } label: { ZStack { Circle().fill(bg); if play.buffering { ProgressView().tint(fg) } else { Ic(play.playing ? "pause" : "play", size * 0.42).foregroundStyle(fg) } }.frame(width: size, height: size) }.buttonStyle(.plain).accessibilityLabel(play.buffering ? "Loading" : play.playing ? "Pause" : "Play") } }
@MainActor private var looping: String { let l = Deck.shared.loop; return l == .one ? "Repeating this song" : l == .all ? "Repeating everything" : "Repeat is off" }
@MainActor private var timing: Bool { Deck.shared.sleepAt != nil || Deck.shared.sleepAfterSong }
struct Controls: View { @Themed var L; let play = Deck.shared, ui = Ui.shared
    var body: some View { let off = L.light ? L.sub : L.text; HStack {
        ShuffleBtn(on: play.shuffle, label: play.shuffle ? "Shuffle is on" : "Shuffle is off", off: off, size: 22) { play.toggleShuffle() }; Spacer()
        Btn(icon: "previous", label: "Previous", tint: L.knob, size: 29) { play.prev() }; Spacer(); BigPlay(size: 64, bg: L.knob, fg: L.knobInk); Spacer(); Btn(icon: "next", label: "Next", tint: L.knob, size: 29) { play.next() }; Spacer()
        ShuffleBtn(on: timing, label: timing ? "Sleep timer is on" : "Sleep timer", off: off, size: 22, icon: "timer") { ui.sheet = Sheet(kind: "Sleep") }
    }.padding(.horizontal, 14).padding(.vertical, 4) } }
/// The song and its play button, at the top once the player's own controls have scrolled away. Tapping it goes back up to them.
private struct StuckBar: View { @Themed var L; let now: Item, bg: Color, up: () -> Void; let ui = Ui.shared, play = Deck.shared
    var body: some View { let ink = L.light ? L.text : Color.white
        VStack(spacing: 0) { HStack(spacing: 0) {
            Button(action: up) { VStack(alignment: .leading, spacing: 1) { Text(now.name).font(.k(16, .medium)); Text(now.artist).font(.k(13)).opacity(0.75).marked(now.id, ink.opacity(0.75)) }.lineLimit(1).foregroundStyle(ink).frame(maxWidth: .infinity, minHeight: 58, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHint("Back to the controls")
            SaveBtn(item: now, tint: ink, size: 21); Btn(icon: play.playing || play.buffering ? "pause" : "play", label: play.playing ? "Pause" : "Play", tint: L.light ? L.accent : ink, size: 24) { play.toggle() } }.padding(.leading, 16).padding(.trailing, 6)
            MiniBar(color: L.light ? L.accent : .white) }.background { bg.ignoresSafeArea(edges: .top) }.pullDown { ui.back() } } }

struct PlayerView: View { @Themed var L; private var away: Device? { Connect.shared.remote }; let ui = Ui.shared, play = Deck.shared; @State private var lines: [LyricLine] = []; @State private var linesOf = ""; @State private var end = 9999.0; @State private var stuck = false; @State private var list = Held(); @State private var art = CGRect.zero
    @Environment(\.coverLook) private var painted
    /// The cover's own colours, when the player is wearing them.
    private var cast: CoverColours? { painted == nil ? nil : ui.cast }
    private func top(_ now: Item) -> some View { let ink = cast.map { Color($0.topLight ? .black : .white) } ?? L.text; return HStack(spacing: 0) { Btn(icon: "down", label: "Close player", tint: ink) { ui.back() }
        Text(away.map { "Playing on \($0.name)" } ?? (play.source.isEmpty ? "Your library" : play.source)).font(.k(14, .bold)).lineLimit(1).frame(maxWidth: .infinity); Btn(icon: "more", label: "More", tint: ink) { ui.show(now) } }.foregroundStyle(ink).padding(.horizontal, 6).padding(.vertical, 4).pullDown { ui.back() } }
    private func title(_ now: Item, _ soft: Color) -> some View { HStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 0) { Marquee(text: now.name, font: .k(24, .heavy)).accessibilityAddTraits(.isHeader); Button { ui.openArtist(now) } label: { Text(now.artist).font(.k(16, .medium)).foregroundStyle(soft).lineLimit(1).padding(.vertical, 3).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHint("Go to artist").marked(now.id, soft) }
        SaveBtn(item: now, size: 25) }.padding(.leading, 24).padding(.trailing, 12) }
    /// The devices button, with the name of wherever the music plays when that isn't the phone's own speaker.
    private var deviceButton: some View { let out = Playback.shared.output, name = away?.name ?? out?.name
        return Button { ui.sheet = Sheet(kind: "Devices") } label: { HStack(spacing: 7) { Ic(away == nil ? out?.icon ?? "cast" : "cast", 20); if let name { Text(name).font(.k(13, .bold)).lineLimit(1) } }.foregroundStyle(name != nil ? L.accent : L.text).padding(.horizontal, 10).frame(minWidth: 46, minHeight: 46).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(name.map { "Devices, playing on \($0)" } ?? "Devices") }
    private var tools: some View { HStack(spacing: 0) { deviceButton; Spacer(); Btn(icon: "queue", label: "Queue", size: 20) { ui.cover("Queue") } }.padding(.horizontal, 14) }
    @ViewBuilder private func song(_ now: Item, _ soft: Color, _ size: Double) -> some View {
        Cover(item: now, px: 1000, corner: 8).frame(maxWidth: size).padding(.horizontal, 24).padding(.vertical, ui.wide || size > 350 ? 28 : 14)
            .pullDown(from: 25, side: { $0 < 0 ? play.next() : play.prev() }) { ui.back() }
        rest(now, soft)
    }
    /// `spread` shares any room left over between the rows.
    @ViewBuilder private func rest(_ now: Item, _ soft: Color, spread: Bool = false) -> some View {
        title(now, soft); SeekBar(sub: soft).padding(.horizontal, 24).padding(.vertical, 4); if spread { Spacer(minLength: 0) }
        Controls().onGeometryChange(for: Double.self) { $0.frame(in: .named("player")).maxY } action: { end = $0 }; if spread { Spacer(minLength: 0) }; tools
    }
    var body: some View { if let now = play.current { let soft = cast == nil ? L.text.opacity(0.8) : L.sub
        Tinted(item: now) { tint in let mid = L.mid
            GeometryReader { g in let two = g.size.width > 900 && g.size.width > g.size.height // On a wide screen the song stays on the left and its words and story scroll on the right.
                HStack(spacing: 0) {
                if two { VStack(spacing: 0) { top(now); Spacer(minLength: 0); song(now, soft, min(460, g.size.height * 0.5)); Spacer(minLength: 0) }.frame(width: g.size.width * 0.5) }
                ScrollView { VStack(spacing: 0) {
                if two { Color.clear.frame(height: 44) }
                else if Prefs.shared.fullArt, !ui.wide { let foot = g.safeAreaInsets.bottom // The first screen reaches the very bottom, so no card peeks up beside the home line.
                    VStack(spacing: 0) { top(now); WideCover(item: now).pullDown(from: 25, side: { $0 < 0 ? play.next() : play.prev() }) { ui.back() }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("front")) } action: { art = $0 }
                        // A short phone has no room for the whole cover and the controls, so the title sits on the part that fades away.
                        .padding(.bottom, -max(0, 310 - (g.size.height - g.size.width)))
                    Spacer(minLength: 0); rest(now, soft, spread: true) }.padding(.bottom, max(0, foot - 14)).frame(minHeight: g.size.height + foot - 14) /* 14 is the gap above the lyrics card. */.coordinateSpace(.named("front"))
                    // The top colour turns into the bottom one behind the cover, clear of the parts of it that fade into them.
                    .background { if let c = cast { GeometryReader { p in LinearGradient(colors: [Color(c.top), L.bg], startPoint: UnitPoint(x: 0.5, y: (art.minY + art.height * 0.1) / max(1, p.size.height)), endPoint: UnitPoint(x: 0.5, y: (art.maxY - art.height * 0.14) / max(1, p.size.height))) } } } }
                else { top(now); song(now, soft, min(ui.wide ? 560 : 420, g.size.height * 0.5)) }
                if Prefs.shared.lyrics, !lines.isEmpty { let l = linesOf == now.id ? lines : [], bg = L.lyrics ?? wordsColor(tint); LyricsCard(lines: l, bg: bg) { ui.openLyrics(now, l, bg) }.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { ui.slot = $0 }.padding(.horizontal, 16).padding(.top, 14) }
                if let id = now.artistId { AboutCard(id: id, name: now.main, title: "About the artist"); MoreCard(now: now) }
                CreditsView(now: now); Color.clear.frame(height: 24)
            }.readable(680).coordinateSpace(.named("player")).background(cast == nil ? .clear : L.bg).background { ScrollTap(moved: { s in let v = s.contentOffset.y + s.adjustedContentInset.top > end - 60 && !two; if v != stuck { Task { withAnimation(.snappy(duration: 0.18)) { stuck = v } } } },
                // Pulled well past the top, which the page itself takes before the cover can.
                released: { s in if s.contentOffset.y + s.adjustedContentInset.top < -70 { ui.back() } }, found: { list.view = $0 }) } }
                .overlay(alignment: .top) { if stuck, !two { StuckBar(now: now, bg: L.light ? L.hue! : L.mini ?? tint.blend(.black, 0.15)) { if let v = list.view { v.setContentOffset(CGPoint(x: 0, y: -v.adjustedContentInset.top), animated: true) } }.transition(.move(edge: .top).combined(with: .opacity)) } }
                .scrollIndicators(.hidden).plainEdge()
                } }.background { LinearGradient(stops: cast.map { [.init(color: Color($0.top), location: 0.4), .init(color: L.bg, location: 0.4)] } ?? [.init(color: tint, location: 0), .init(color: mid, location: 0.62), .init(color: L.bg, location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
                .onChange(of: stuck) { ui.scrolledPast = stuck }.onDisappear { ui.scrolledPast = false }
        }
        // The last song's card stays, emptied, until the new words arrive. Taking it away would make the page shorter, and it would jump.
        .task(id: now.id) { func put(_ l: [LyricLine]) { if !Task.isCancelled { withAnimation(.snappy(duration: 0.3)) { lines = l; linesOf = now.id } } }; put((try? await Api.lyrics(now, first: put)) ?? []) }
    } }
}

/// The cover across the whole width, its top and foot melting into the page. Scrolling up turns it back into the framed block.
private struct WideCover: View { let item: Item; @State private var block = 0.0; @State private var width = 400.0
    var body: some View { let scale = 1 - block * 48 / width, edge = Color.black.opacity(block)
        Cover(item: item, px: 1000, corner: 0)
            .mask { LinearGradient(stops: [.init(color: edge, location: 0), .init(color: .black, location: 0.1), .init(color: .black, location: 0.86), .init(color: edge, location: 1)], startPoint: .top, endPoint: .bottom) }
            .clipShape(.rect(cornerRadius: 8 * block / scale)).scaleEffect(scale) // Only drawn smaller, so the page doesn't move under the finger.
            // How far the page has scrolled: where the cover is on the page, less where it is on the screen. The change takes 130 points.
            .onGeometryChange(for: CGSize.self) { CGSize(width: $0.size.width, height: $0.frame(in: .named("player")).minY - $0.frame(in: .scrollView).minY) } action: { width = max(1, $0.width); block = min(1, max(0, $0.height / 130)) }
    }
}
/// A scroll view kept without redrawing anything.
@MainActor final class Held { weak var view: UIScrollView?; var busy: Bool { view.map { $0.isTracking || $0.isDragging || $0.isDecelerating } ?? false } }
struct LyricsView: View { @Themed var L; let close: () -> Void; let ui = Ui.shared, play = Deck.shared
    var body: some View { if let now = play.current { Tinted(item: now) { tint in VStack(spacing: 0) {
        LyricsTop(now: now, close: close).pullDown { ui.back() }
        Load { part in try await Api.lyrics(now, first: part) } show: { l in if l.isEmpty { Text("Your server has no lyrics for this song.").font(.k(27, .heavy)).padding(.horizontal, 24).padding(.top, 34).frame(maxWidth: .infinity, alignment: .leading) } else { Words(lines: l) } }.id(now.id).frame(maxHeight: .infinity, alignment: .top)
            .overlay(alignment: .bottom) { let bg = L.lyrics ?? wordsColor(tint); LinearGradient(colors: [bg.opacity(0), bg], startPoint: .top, endPoint: .bottom).frame(height: 64).allowsHitTesting(false) }
        LyricsEnd()
    }.foregroundStyle(.white).background { (L.lyrics ?? wordsColor(tint)).ignoresSafeArea() }.onAppear { UIApplication.shared.isIdleTimerDisabled = Prefs.shared.awake }.onDisappear { UIApplication.shared.isIdleTimerDisabled = false } } } }
}
struct LyricsTop: View { let now: Item; let close: () -> Void
    var body: some View { HStack(spacing: 0) { Btn(icon: "down", label: "Close lyrics", tint: .white, run: close); VStack(spacing: 1) { Text(now.name).font(.k(15, .bold)); Text(now.artist).font(.k(13)).marked(now.id, .white) }.lineLimit(1).frame(maxWidth: .infinity); Color.clear.frame(width: 46, height: 1) }.padding(.horizontal, 6).padding(.vertical, 4) } }
struct LyricsEnd: View { @Themed var L; var body: some View { SeekBar(color: .white, sub: .white).padding(.horizontal, 24); BigPlay(size: 62, bg: .white, fg: L.light ? L.accent : Color(hex: 0x0B0B0B)).padding(.vertical, 10) } }
private struct Words: View { let lines: [LyricLine]; private var synced: Bool { lines.contains { $0.ms != nil } }; let play = Deck.shared; @State private var list = Held(); @State private var at = -1
    // Every line is laid out from the start: a lazy list guesses the heights of lines it hasn't drawn, and jumps when it guessed wrong.
    var body: some View { ScrollViewReader { p in ScrollView { VStack(alignment: .leading, spacing: 0) {
        if !synced { Text("These lyrics aren't synced to the song yet.").font(.k(15, .bold)).opacity(0.75).padding(.horizontal, 24).padding(.bottom, 14) }
        ForEach(lines.indices, id: \.self) { n in let l = lines[n]; if l.text.isEmpty, !synced { Color.clear.frame(height: 22) } else {
        Button { if let ms = l.ms { play.seek(ms) } } label: { Text(l.text.isEmpty ? "♪" : l.text).font(.k(27, .heavy)).multilineTextAlignment(.leading).opacity(l.ms == nil || n == at ? 1 : DIM).animation(.easeOut(duration: 0.3), value: at).padding(.horizontal, 24).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(n == at ? .isSelected : []).id(n)
    } } }.padding(.top, 26).padding(.bottom, 200).background { ScrollTap(found: { list.view = $0 }) } }.scrollIndicators(.hidden).onChange(of: at) { was, _ in if at >= 0, !list.busy { withAnimation(was < 0 ? nil : .smooth(duration: 0.5)) { p.scrollTo(at, anchor: UnitPoint(x: 0, y: 0.3)) } } } }.sings(lines, $at) }
}
/// The next few lines, on the player. Only its button opens the lyrics page.
private struct LyricsCard: View { @Themed var L; let lines: [LyricLine], bg: Color; let open: () -> Void; @State private var at = -1
    private var words: AttributedString { var all = AttributedString(); let said = lines.indices.filter { !lines[$0].text.trimmingCharacters(in: .whitespaces).isEmpty }
        // At the end the last five lines stay, so the card never runs empty while the song plays out.
        for (k, n) in said.dropFirst(min(said.firstIndex { $0 >= at } ?? said.count, max(0, said.count - 5))).prefix(5).enumerated() { var t = AttributedString((k == 0 ? "" : "\n") + lines[n].text); t.foregroundColor = .white.opacity(lines[n].ms == nil || n == at ? 1 : DIM); all += t }; return all }
    var body: some View { VStack(alignment: .leading, spacing: 12) { Text(" ").font(.k(15, .bold)).accessibilityHidden(true)
        Text(" \n \n \n \n ").hidden().frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .topLeading) { Text(words).lineLimit(5).multilineTextAlignment(.leading) }.font(.k(22, .heavy)).lineSpacing(5)
        Button(action: open) { Text("Show lyrics").font(.k(14, .bold)).foregroundStyle(L.light ? L.accent : Color(hex: 0x0B0B0B)).padding(.horizontal, 18).frame(minHeight: 38).background(.white, in: Capsule()).padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(.plain)
    }.foregroundStyle(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading).panel(bg).sings(lines, $at) }
}
/// A clear colour from the cover, dark enough for white words. Covers that are nearly grey stay grey.
func wordsColor(_ t: Color) -> Color { var h: CGFloat = 0, s: CGFloat = 0; UIColor(t).getHue(&h, saturation: &s, brightness: nil, alpha: nil); let sat = min(max(s, 0.75), s * 5); var v = 0.92
    func light(_ v: Double) -> Double { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0; UIColor(hue: h, saturation: sat, brightness: v, alpha: 1).getRed(&r, green: &g, blue: &b, alpha: nil); func l(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }; return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b) }
    while light(v) > 0.17 { v -= 0.02 }; return Color(hue: h, saturation: sat, brightness: v) }
/// How see-through the lines before and after the one being sung are.
let DIM = 0.6
private extension View {
    /// Keeps `at` on the line being sung. The page is redrawn when the line changes, not every time the clock moves. It sleeps until the next line, but looks up twice a second in case the song was moved.
    func sings(_ lines: [LyricLine], _ at: Binding<Int>) -> some View { task(id: lines) { let timed = lines.contains { $0.ms != nil }; repeat { let ms = Deck.shared.exact, n = sung(lines, ms); if n != at.wrappedValue { at.wrappedValue = n }
        let next = lines.first { ($0.ms ?? -1) > ms + 150 }?.ms ?? .infinity; try? await Task.sleep(for: .milliseconds(min(500, max(30, next - ms - 150)))) } while timed && !Task.isCancelled } }
}

/// One flat list of headings and songs, so a song can be dragged from one part to the other.
private enum Row: Identifiable { case head(String), song(Item); var id: AnyHashable { switch self { case .head(let t): t; case .song(let i): i.uid } }; var slot: Slot { switch self { case .head(let t): Slot(key: t, height: 44, moves: false); case .song(let i): Slot(key: i.uid, height: 64) } } }
/// How much of the screen the queue covers when it opens. Pulling it up shows more.
private let HALF = 0.64
/// The queue, in a panel over the player.
struct QueueView: View { @Themed var L; let ui = Ui.shared, play = Deck.shared; @State private var drag = Reorder(); @State private var full = false; @State private var dy = 0.0; @GestureState private var held = false
    private var from: String { play.source.isEmpty ? "Your library" : play.source }
    private var rows: [Row] { let mine = play.picked, rest = play.queue.dropFirst(play.index + 1 + mine.count); return (mine.isEmpty ? [] : [.head("Next in queue")] + mine.map { .song($0) }) + (rest.isEmpty ? [] : [.head(Connect.shared.remote == nil && Playback.shared.isSimilar(rest.first) ? SIMILAR : (play.shuffle ? "Shuffling from: " : "Next from: ") + from)] + rest.map { .song($0) }) }
    private func head(_ t: String) -> some View { HStack(spacing: 8) { if t.hasPrefix("Shuffling") { Ic("shuffle", 14) }; Text(t).lineLimit(1).accessibilityAddTraits(.isHeader); Spacer(); if t == "Next in queue", play.picked.contains(where: \.manual) { Button("Clear queue") { play.clearPicked() }.buttonStyle(.plain).font(.k(13, .bold)).frame(minHeight: 44) } }.font(.k(14)).foregroundStyle(L.sub).padding(.horizontal, 16).frame(height: 44) }
    private func top(_ now: Item, _ tall: Double) -> some View { VStack(alignment: .leading, spacing: 0) {
        (L.trim ?? .clear).frame(height: 2); Capsule().fill(L.line).frame(width: 38, height: 4).frame(maxWidth: .infinity).padding(.top, 8)
        Text("Queue").font(.k(19, .heavy)).padding(.horizontal, 16).padding(.top, 10).accessibilityAddTraits(.isHeader)
        (Text("Playing ").foregroundStyle(L.sub) + Text(from)).font(.k(14)).lineLimit(1).padding(.horizontal, 16).padding(.top, 3).padding(.bottom, 4)
        SongRow(item: now, end: AnyView(BigPlay(size: 38, bg: L.knob, fg: L.knobInk).padding(.trailing, 12))) {}
    }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global).updating($held) { _, s, _ in s = true }.onChanged { dy = $0.translation.height }.onEnded { g in
        let at = (full ? tall : tall * HALF) - g.translation.height, soon = g.predictedEndTranslation.height
        if at < tall * (HALF - 0.14) || !full && soon > 300 && g.translation.height > 20 { ui.back() } else { withAnimation(.snappy(duration: 0.25)) { full = at > tall * (1 + HALF) / 2 || !full && soon < -300; dy = 0 } } }) }
    private func tool(_ name: String, _ icon: String, _ on: Bool, _ says: String, _ run: @escaping () -> Void) -> some View { Button(action: run) { VStack(spacing: 3) { Ic(icon, 21); Text(name).font(.k(13, .medium)) }.foregroundStyle(on ? L.accent : L.text).frame(maxWidth: .infinity, minHeight: 62).background(L.light ? L.high : .white.opacity(0.1), in: .rect(cornerRadius: 10)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(says) }
    var body: some View { if let now = play.current { Tinted(item: now) { tint in GeometryReader { g in
        let tall = g.size.height, bg = L.light ? L.bg : L.hue != nil ? L.card : Color(hex: 0x1C1C1C).blend(tint, 0.45), want = (full ? tall : tall * HALF) - dy, r = L.trim != nil ? 0.0 : 24
        VStack(spacing: 0) {
            top(now, tall)
            ScrollView { LazyVStack(spacing: 0) {
                if rows.isEmpty { Text("Nothing comes after this song.").font(.k(14)).foregroundStyle(L.sub).padding(16).frame(maxWidth: .infinity, alignment: .leading) }
                ForEach(rows) { r in switch r { case .head(let t): head(t); case .song(let i):
                    Swipe(label: "Remove", bg: bg) { play.remove(uid: i.uid) } content: { SongRow(item: i, menu: { ui.show(i, uid: i.uid) }, end: AnyView(Handle(r: drag, key: i.uid, name: i.name, rows: { rows.map(\.slot) }, swap: { play.swap($0 as! Int, $1 as! Int) }))) { if let n = play.queue.firstIndex(where: { $0.uid == i.uid }) { play.jump(n) } } }.dragged(drag, i.uid)
                } } }.padding(.bottom, 12).reorderRows(drag) }.reorders(drag)
            HStack(spacing: 8) {
                tool("Shuffle", "shuffle", play.shuffle, play.shuffle ? "Shuffle is on" : "Shuffle is off") { play.toggleShuffle() }
                tool("Repeat", play.loop == .one ? "repeatOne" : "repeat", play.loop != .off, looping) { play.cycleLoop() }
                tool("Timer", "timer", timing, timing ? "Sleep timer is on" : "Sleep timer") { ui.sheet = Sheet(kind: "Sleep") }
            }.padding(.horizontal, 16).padding(.vertical, 8)
        }.frame(height: min(tall, max(tall * HALF, want))).background { ZStack { bg; if L.light, ui.coverLook == nil { Scenery(whole: false) } }.clipShape(UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r)).ignoresSafeArea(edges: .bottom) }
            .offset(y: max(0, tall * HALF - want)).frame(maxHeight: .infinity, alignment: .bottom).accessibilityAction(.escape) { ui.back() }
            .onChange(of: held) { if !held { withAnimation(.snappy(duration: 0.25)) { dy = 0 } } }
    } } } }
}
/// Slides a row left to remove it.
struct Swipe<V: View>: View { @Themed var L; let label: String; var bg: Color?; let run: () -> Void; @ViewBuilder let content: V; @State private var x = 0.0
    var body: some View { content.background(x < 0 ? bg ?? L.bg : .clear).offset(x: x).background(alignment: .trailing) { if x < 0 { L.danger.opacity(0.25).overlay(alignment: .trailing) { Text(label).font(.k(16, .bold)).padding(.trailing, 20) } } }
        .gesture(DragGesture(minimumDistance: 22).onChanged { g in if abs(g.translation.width) > abs(g.translation.height) || x < 0 { x = min(0, g.translation.width) } }.onEnded { _ in if x < -120 { run() }; withAnimation(.snappy) { x = 0 } }).accessibilityAction(named: label, run) } }

/// Kiku's picture for each line of the engine's menu, and the one for when it is so already.
private let LINES = [("like", ["addCircle", "checkOn"]), ("likeall", ["addCircle", "addCircle"]), ("playlist", ["plus", "plus"]), ("remove", ["minusCircle", "minusCircle"]), ("unqueue", ["minusCircle", "minusCircle"]), ("next", ["next", "next"]), ("queue", ["queue", "queue"]), ("download", ["download", "downloadOn"]), ("mix", ["mix", "mix"]), ("album", ["album", "album"]), ("artist", ["person", "person"])]
/// On the page itself, on the player, or in Edit playlist.
private let ELSEWHERE = ["play", "shuffle", "credits", "rename", "delete"]
struct BottomSheet: View { let sheet: Sheet; let ui = Ui.shared, play = Deck.shared; @State private var up = false; @State private var dy = 0.0; @State private var tall = 300.0
    private func close() { withAnimation(.snappy(duration: 0.22)) { up = false }; let id = sheet.id; Task { try? await Task.sleep(for: .seconds(0.22)); if ui.sheet?.id == id { ui.sheet = nil } } }
    private func row(_ t: String, _ icon: String, _ sub: String? = nil, _ color: Color? = nil, _ f: @escaping () -> Void) -> MenuRow { MenuRow(text: t, icon: icon, sub: sub, color: color) { close(); f() } }
    private var shape: UnevenRoundedRectangle { let r = L.trim != nil ? 0.0 : L.light ? 24 : 14; return UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r) }
    @ViewBuilder private var sleep: some View {
        Text("Stop the music in").font(.k(19, .heavy)).frame(maxWidth: .infinity).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
        ForEach(SLEEPS, id: \.0) { t, m in row(t, "timer") { play.sleep(m); ui.say(m == 0 ? "Stopping after this song" : "Stopping in \(t)") } }
        if away != nil { row("Turn off timer", "close") { play.sleep(nil) } } else if play.sleepAt != nil || play.sleepAfterSong { row("Turn off timer", "close", play.sleepAt.map { "\(max(0, Int($0.timeIntervalSinceNow / 60)) + 1) minutes left" } ?? "On until this song ends") { play.sleep(nil) } }
    }
    private var away: Device? { Connect.shared.remote }
    private func device(_ t: String, _ icon: String, _ on: Bool, _ sub: String?, _ f: @escaping () -> Void) -> some View {
        row(t, icon, sub, on ? L.accent : nil, f).overlay(alignment: .trailing) { if on { Ic("check", 18).foregroundStyle(L.accent).padding(.trailing, 20).allowsHitTesting(false) } }.accessibilityAddTraits(on ? .isSelected : []) }
    /// Where the music plays: this phone, or anything else signed in to your server that can play.
    @ViewBuilder private var devices: some View { let c = Connect.shared
        Text("Where the music plays").font(.k(19, .heavy)).frame(maxWidth: .infinity).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
        // iOS only tells an app about the headphones or speaker in use. The others are in Apple's own list, behind the last row.
        let out = Playback.shared.output
        device(out?.name ?? "This \(ME)", out?.icon ?? "phone", away == nil, out == nil ? nil : "Connected to this \(ME)") { c.move(to: nil) }
        if away == nil { VolumeBar(name: "Kiku's volume on this \(ME)", volume: Playback.shared.volume) { Playback.shared.volume = $0 } }
        ForEach(c.others) { d in device(d.name, d.kiku ? "phone" : "speaker", d.id == away?.id, d.item.map { (d.playing ? "Playing " : "Paused on ") + $0.name }) { c.move(to: d) }; if let away, away.id == d.id, let v = away.volume { VolumeBar(name: "Volume of \(d.name)", volume: v) { c.volume($0) } } }
        if c.others.isEmpty { Text("Open Kiku on another device and it shows up here.").font(.k(13)).foregroundStyle(L.sub).padding(.horizontal, 20).padding(.vertical, 10) }
        L.track.frame(height: 1).padding(.vertical, 8)
        if let away, away.tunes {
            row("Playback settings", "volume", "Crossfade and more, also for \(away.name)") { ui.push("Set", Item(id: "Playback", name: "Playback", type: "Set")) }
            row("Streaming quality", "bars", "On Wi-Fi, also for \(away.name)") { ui.push("Set", Item(id: "Media quality", name: "Media quality", type: "Set")) }
        }
        MenuRow(text: "Speakers and headphones", icon: "speaker", sub: "AirPlay and Bluetooth for this \(ME)", color: nil) {}.accessibilityHidden(true).overlay { AirPlay().accessibilityLabel("Speakers and headphones") }
            .onAppear { c.choosing = true; Playback.shared.findOutput() }.onDisappear { c.choosing = false }
    }
    @ViewBuilder private var create: some View {
        row("Playlist", "note", "Start empty and add songs") { ui.cover("NewPlaylist") }
        row("Surprise mix", "mix", "100 random songs from your library") { ui.surprise() }
        row("Mix from Liked Songs", "heart", "Songs that go with what you love") { ui.run { let l = try await Api.items("Audio", sort: "Random", limit: 3, filters: "IsFavorite"); if l.isEmpty { return ui.say("Like a few songs first.") }; var all: [Item] = []; for i in l { all += try await Api.mix(i.id) }; play.play(unique(all).shuffled(), from: "Mix from Liked Songs") } }
    }
    @ViewBuilder private var pick: some View {
        Text(sheet.title).font(.k(15, .bold)).padding(.horizontal, 20).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
        ForEach(sheet.options) { o in Button { close(); o.run() } label: { HStack { Text(o.id).font(.k(16, .medium)); Spacer(); if o.on { Ic("check", 18) } }.foregroundStyle(o.on ? L.accent : L.text).padding(.horizontal, 20).frame(minHeight: 52).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(o.on ? .isSelected : []) }
    }
    /// The engine's menu in Kiku's order. What Kiku has a place of its own for is left out, and what is new comes last.
    private func lines(_ i: Item) -> [Act] { let all = MusicUi.shared.acts(i, list: sheet.list, uid: sheet.uid).flatMap { $0 }.filter { a in !ELSEWHERE.contains(a.id) && !(i.type == "Playlist" && a.id == "like") && !(sheet.uid != nil && ["next", "queue"].contains(a.id)) }
        return LINES.compactMap { l in all.first { $0.id == l.0 } } + all.filter { a in !LINES.contains { $0.0 == a.id } } }
    private func act(_ a: Act, _ i: Item) {
        if a.id == "playlist" { ui.run { let t = try await Api.tracks(i); ui.cover("AddTo", nil, t) } } else if a.more.isEmpty { a.run() }
        else { Task { try? await Task.sleep(for: .seconds(0.24)); ui.sheet = Sheet(kind: "Pick", title: a.name, options: a.more.flatMap { $0 }.map { Choice(id: $0.name, on: $0.on, run: $0.run) }) } } }
    @ViewBuilder private func menu(_ i: Item) -> some View { let song = i.type == "Audio"
        HStack(spacing: 14) { Cover(item: i, px: 180).frame(width: 50); Two(title: i.name, sub: song ? [i.artist, i.album].filter { !$0.isEmpty }.joined(separator: " • ") : i.tagged) }.padding(.horizontal, 20)
        L.track.frame(height: 1).padding(.top, 12).padding(.bottom, 8)
        ForEach(lines(i)) { a in row(a.name, LINES.first { $0.0 == a.id }?.1[a.on ? 1 : 0] ?? a.icon, nil, a.danger ? L.danger : a.on && a.id == "like" ? L.accent : nil) { act(a, i) } }
        if song, play.current?.id == i.id { MenuRow(text: "Repeat", icon: play.loop == .one ? "repeatOne" : "repeat", sub: looping, color: play.loop == .off ? nil : L.accent) { play.cycleLoop() }; row("Sleep timer", "timer") { Task { try? await Task.sleep(for: .seconds(0.24)); ui.sheet = Sheet(kind: "Sleep") } } }
    }
    var body: some View { ZStack(alignment: .bottom) {
        Color.black.opacity(up ? 0.55 : 0).ignoresSafeArea().onTapGesture { close() }.allowsHitTesting(up).accessibilityElement().accessibilityLabel("Close").accessibilityAddTraits(.isButton).accessibilityAction { close() }
        if up { VStack(spacing: 0) {
            VStack(spacing: 0) { (L.trim ?? .clear).frame(height: 2); Capsule().fill(L.line).frame(width: 38, height: 4).padding(.top, 9).padding(.bottom, 14) }.frame(maxWidth: .infinity).contentShape(Rectangle()).gesture(DragGesture(coordinateSpace: .global).onChanged { dy = max(0, $0.translation.height) }.onEnded { _ in if dy > 80 { close() } else { withAnimation(.snappy) { dy = 0 } } })
            ScrollView { VStack(alignment: .leading, spacing: 0) { switch sheet.kind { case "Menu": menu(sheet.item!); case "Sleep": sleep; case "Devices": devices; case "Create": create; case "Credits": Text("Credits").font(.k(19, .heavy)).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader); Text(sheet.item!.name).font(.k(14)).foregroundStyle(L.sub).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 6); CreditsView(now: sheet.item!, whole: true, done: close); default: pick } }.padding(.bottom, 12).onGeometryChange(for: Double.self) { $0.size.height } action: { tall = $0 } }.scrollBounceBehavior(.basedOnSize).frame(height: min(tall, UIScreen.main.bounds.height * 0.76))
        }.frame(maxWidth: Ui.shared.wide ? 560 : .infinity).background { L.card.clipShape(shape).ignoresSafeArea() }.offset(y: dy).transition(.rise).accessibilityAddTraits(.isModal) }
    }.onAppear { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil); withAnimation(.snappy(duration: 0.28)) { up = true } }.accessibilityAction(.escape) { close() } }
}

struct NameLine: View { @Binding var name: String; let size: Double; var focus = false; @FocusState private var on: Bool
    var body: some View { VStack(spacing: 8) { TextField("", text: $name).font(.k(size, .heavy)).multilineTextAlignment(.center).focused($on).submitLabel(.done).accessibilityLabel("Playlist name"); L.line.frame(height: 1) }.onAppear { if focus { on = true } } } }
struct NewPlaylistView: View { let songs: [Item]; let ui = Ui.shared; @State private var name = ""
    var body: some View { VStack(spacing: 30) { Spacer(); Text("Give your playlist a name").font(.k(22, .heavy)); NameLine(name: $name, size: 32, focus: true)
        HStack(spacing: 14) { Pill(text: "Cancel", kind: "line") { ui.back() }; Pill(text: "Create") { let n = name.trimmingCharacters(in: .whitespaces); ui.back(); ui.run { let id = try await Api.createPlaylist(n, songs.map(\.id)); ui.version += 1; if songs.isEmpty { ui.open(Item(id: id, name: n, type: "Playlist")) } else { ui.over.removeAll { $0.kind == "AddTo" }; ui.say("Added to \(n)") } } }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }; Spacer() }.padding(28).background { LinearGradient(colors: [L.hue ?? Color(hex: 0x4D4D4D), L.bg], startPoint: .top, endPoint: .bottom).ignoresSafeArea() } } }

/// What the message says after songs were put in and taken out of lists. Nil when nothing changed.
func moved(_ put: [String], _ out: [String]) -> String? { func say(_ l: [String]) -> String { l.count == 1 ? l[0] : "\(l.count) playlists" }
    return put.isEmpty && out.isEmpty ? nil : out.isEmpty ? "Added to \(say(put))" : put.isEmpty ? "Removed from \(say(out))" : "Added to \(say(put)), removed from \(say(out))" }
struct AddToView: View { let songs: [Item]; let ui = Ui.shared; @State private var find = ""
    /// What you ticked or unticked here; anything else is left as it is. `inside` holds the song's place in each playlist it's already in.
    @State private var picks: [String: Bool] = [:]; @State private var inside: [String: String] = [:]; @State private var names = [LIKED.id: LIKED.name]
    private var one: Item? { songs.count == 1 ? songs[0] : nil }
    private func tick(_ on: Bool) -> AnyView { AnyView(ZStack { if on { Circle().fill(L.accent); Ic("check", 12).foregroundStyle(L.onAccent) } else { Circle().strokeBorder(L.line, lineWidth: 2) } }.frame(width: 25, height: 25).padding(.trailing, 8).allowsHitTesting(false).accessibilityLabel(on ? "In this playlist" : "")) }
    private func row(_ p: Item) -> some View { let on = picks[p.id] ?? (inside[p.id] != nil); return Line(item: p, sub: tally(p.count), art: 54, menu: false, end: tick(on)) { picks[p.id] = !on; names[p.id] = p.name }.accessibilityAddTraits(on ? .isSelected : []).task { if let one, inside[p.id] == nil { inside[p.id] = try? await Api.tracks(p).first { $0.id == one.id }?.entryId } } }
    private func save() { ui.back(); let todo = picks, inside = inside, names = names; if todo.isEmpty { return }
        ui.run { var put: [String] = [], out: [String] = [], twice = false; for (p, on) in todo {
            if p == LIKED.id { if let one, on != ui.liked(one) { try await MusicUi.shared.set(one, on); if on { put.append(LIKED.name) } else { out.append(LIKED.name) } } } else if on, inside[p] == nil { var had = Set(try await Api.tracks(Item(id: p, name: "", type: "Playlist"), every: true).map(\.id)); let new = songs.map(\.id).filter { had.insert($0).inserted }; if !new.isEmpty { try await Api.add(new, to: p); put.append(names[p]!) } } else if !on, let e = inside[p] { if try await Api.tracks(Item(id: p, name: "", type: "Playlist"), every: true).count(where: { $0.id == one?.id }) > 1 { twice = true } else { try await Api.remove(e, from: p); out.append(names[p]!) } } }; ui.version += 1
            let kept = todo.filter(\.value).keys; if twice { ui.say(TWICE) } else if let s = moved(put, out) { ui.say(s) } else if !kept.isEmpty { ui.say("Already in \(kept.count == 1 ? names[kept.first!]! : "these playlists")") }
            if put.contains(LIKED.name) { try? await Downloads.shared.syncLiked() } } }
    var body: some View { VStack(spacing: 0) {
        TopBar(title: "Add to playlist") { ui.back() }; Pill(text: "New playlist", kind: "solid") { ui.cover("NewPlaylist", nil, songs) }.padding(.vertical, 10); SearchBox(text: $find, hint: "Find a playlist").padding(.horizontal, 16).padding(.vertical, 4)
        ScrollView { LazyVStack(spacing: 0) {
            if let one, find.isEmpty { let on = picks[LIKED.id] ?? ui.liked(one); Line(item: LIKED, art: 54, menu: false, end: tick(on)) { picks[LIKED.id] = !on } }
            Load(key: ui.version) { _ in try await Api.items("Playlist", sort: "DateCreated", desc: true, limit: 300) } show: { all in ForEach(all.filter { find.isEmpty || $0.name.localizedCaseInsensitiveContains(find) }) { row($0) } }
        }.padding(.vertical, 8) }
        Pill(text: "Done") { save() }.padding(12)
    } }
}
struct AddSongsView: View { let list: Item; let ui = Ui.shared; @State private var text = ""; @State private var added: Set<String> = []
    private func add(_ s: Item) { guard added.insert(s.id).inserted else { return }; ui.run { do { try await Api.add([s.id], to: list.id); ui.say("Added to \(list.name)") } catch { added.remove(s.id); throw error } } }
    var body: some View { let q = text.trimmingCharacters(in: .whitespaces); VStack(spacing: 0) {
        TopBar(title: "Add to \(list.name)", icon: "close", label: "Done") { ui.back(); if !added.isEmpty { ui.version += 1 } }; SearchBox(text: $text, hint: "Search for songs", focus: true).padding(.horizontal, 16).padding(.vertical, 4).task { added.formUnion(((try? await Api.tracks(list, every: true)) ?? []).map(\.id)) }
        ScrollView { LazyVStack(spacing: 0) { Load(key: q, wait: 0.3, words: q) { _ in q.isEmpty ? try await Api.items("Audio", sort: "DatePlayed", desc: true, limit: 40, filters: "IsPlayed") : try await Api.items("Audio", limit: 60, search: q) } show: { songs in
            if songs.isEmpty { Notice(text: q.isEmpty ? "Search your library for songs to add." : "Nothing matches “\(q)”.") }
            ForEach(songs) { s in let on = added.contains(s.id); Line(item: s, sub: s.artist, menu: false, end: AnyView(Btn(icon: on ? "checkOn" : "addCircle", label: on ? "Added" : "Add \(s.name)", tint: on ? L.accent : nil, size: 24) { add(s) })) { add(s) } }
        } } }.scrollDismissesKeyboard(.immediately)
    } }
}
struct EditPlaylistView: View { let list: Item; let songs: [Item]; let ui = Ui.shared; @State private var name: String; @State private var rows: [Item]; @State private var asking = false; @State private var saving = false; @State private var drag = Reorder()
    init(list: Item, songs: [Item]) { self.list = list; self.songs = songs; _name = State(initialValue: list.name); _rows = State(initialValue: songs.filter { $0.entryId != nil }.enumerated().map { n, s in var s = s; s.uid = n + 1; return s }) } // A song that is in the playlist twice has the same entry both times, so rows go by a number of their own.
    private func swap(_ a: AnyHashable, _ b: AnyHashable) { guard let x = rows.firstIndex(where: { $0.uid == a as! Int }), let y = rows.firstIndex(where: { $0.uid == b as! Int }) else { return }; rows.insert(rows.remove(at: x), at: y) }
    private func save() { saving = true; Task { do {
        let n = name.trimmingCharacters(in: .whitespaces); if n != list.name, !n.isEmpty { try await Api.rename(list.id, n) }
        var now = songs.compactMap(\.entryId); let want = rows.map { $0.entryId! }, keep = Set(want)
        for e in now where !keep.contains(e) { try await Api.remove(e, from: list.id) }; now.removeAll { !keep.contains($0) }
        // With repeated songs the server may move the other copy, so look at what it made of it and go over it again.
        for _ in 1...8 {
            for (i, e) in want.enumerated() where now[i] != e { try await Api.move(e, in: list.id, to: i); now.remove(at: now.firstIndex(of: e)!); now.insert(e, at: i) }
            if keep.count == want.count { break }
            now = try await Api.tracks(Item(id: list.id, name: "", type: "Playlist"), every: true).compactMap(\.entryId); if now == want || now.count != want.count { break }
        }
        ui.version += 1; withAnimation(.snappy(duration: 0.3)) { ui.over.removeAll { $0.kind == "Edit" && $0.item?.id == list.id } } } catch { ui.version += 1; ui.say("Couldn't save everything. Check the connection and try again.") }; saving = false } }
    var body: some View { VStack(spacing: 0) {
        TopBar(title: "Edit playlist", icon: "close", label: "Cancel") { ui.back() } end: { Button(saving ? "Saving" : "Save") { save() }.buttonStyle(.plain).font(.k(15, .bold)).foregroundStyle(L.accent).frame(minHeight: 46).padding(.horizontal, 12).disabled(saving) }
        ScrollView { VStack(spacing: 0) {
            VStack(spacing: 20) { Group { if list.imageId == nil, !rows.isEmpty { Quad(songs: rows) } else { Cover(item: list) } }.frame(width: 150, height: 150); NameLine(name: $name, size: 24) }.padding(.horizontal, 28).padding(.vertical, 12)
            LazyVStack(spacing: 0) { ForEach(rows, id: \.uid) { s in let k = s.uid; HStack(spacing: 4) {
                Btn(icon: "minusCircle", label: "Remove \(s.name)") { if rows.count(where: { $0.id == s.id }) > 1 { ui.say(TWICE) } else { rows.removeAll { $0.uid == k } } }; Two(title: s.name, sub: s.artist)
                Handle(r: drag, key: k, name: s.name, rows: { rows.map { Slot(key: $0.uid, height: 64) } }, swap: swap) }.padding(.horizontal, 6).frame(height: 64).dragged(drag, k) } }
            MenuRow(text: "Delete playlist", icon: "trash", color: L.danger) { asking = true }.padding(.vertical, 12)
        } .reorderRows(drag) }.scrollDismissesKeyboard(.immediately).reorders(drag)
    }.alert("Delete “\(list.name)”?", isPresented: $asking) { Button("Delete", role: .destructive) { ui.run("Playlist deleted") { try await Api.deletePlaylist(list.id); Store.shared.forget(list.id); Downloads.shared.forget(list.id); ui.close(); if ui.path.last?.item?.id == list.id { ui.path.removeLast() }; ui.version += 1 } }; Button("Keep", role: .cancel) {} } message: { Text("This removes the playlist from your server for good. The songs stay.") } }
}
#endif
