import SwiftUI
@_exported import KikuEngine

/// The colours, sizes and fonts the music pages use. An app's own theme can be one.
public protocol Style {
    var light: Bool { get }
    var bg: Color { get }; var high: Color { get }; var card: Color { get }
    var ink: Color { get }; var sub: Color { get }; var acc: Color { get }
    /// Headings, and what is chosen or playing.
    var head: Color { get }; var sel: Color { get }; var onSel: Color { get }
    /// The most a corner may be rounded, the space beside a page, and the size of a round button.
    var radius: Double { get }; var side: Double { get }; var tap: Double { get }
    func h1(_ size: Double) -> Font
    var h2: Font { get }; var text: Font { get }; var label: Font { get }; var data: Font { get }
}

/// What the menus, likes and settings need from the app around them.
@MainActor public protocol Shell: AnyObject {
    /// What the texts call the app.
    var name: String { get }
    func say(_ text: String)
    /// Shows the page of an album, artist, playlist, mix or genre, such as a `MusicPage`.
    func go(_ i: Item)
}

/// What an app lends its music section, so it looks like the rest of that app and goes where that app goes.
/// What there is to see and do is decided here in the engine; how a button or a row looks is up to the app.
@MainActor public protocol Kit: Shell {
    var style: any Style { get }
    /// A playlist was deleted, so its page has to go too.
    func gone(_ i: Item)
    /// Opens the small player. Nil where there is none.
    var mini: (() -> Void)? { get }

    /// `main` is for the button a page is about, `on` for one that is chosen.
    func pill(_ text: String, icon: String?, main: Bool, on: Bool, run: @escaping () -> Void) -> AnyView
    /// How any other button answers being pressed.
    func press(_ label: AnyView, down: Bool) -> AnyView
    func heading(_ text: String, note: String?) -> AnyView
    /// A titled row of cards that scrolls sideways.
    func shelf(_ title: String, _ items: [Item], card: @escaping (Item) -> AnyView) -> AnyView
    /// A page that scrolls. Pulling it down should raise `MusicUi.version`.
    func page(_ content: AnyView) -> AnyView
    /// A picture that fills the space it gets.
    func picture(_ url: URL?) -> AnyView
    /// A cover on a card, for an app that moves it under the pointer.
    func lift(_ art: AnyView) -> AnyView
    /// What lies under the bar with the playing song.
    func float(_ bar: AnyView) -> AnyView
    /// The line you drag along the song. Times are in milliseconds.
    func seek(at: Double, long: Double, height: Double, to: @escaping (Double) -> Void) -> AnyView
    var airplay: AnyView { get }
    /// A volume slider. Nil where the device has buttons for it.
    var volume: AnyView? { get }
}

#if os(macOS)
public let TOUCH = false
let HOLD = "Right-click"
#else
public let TOUCH = true
let HOLD = "Hold"
#endif
@MainActor var kit: any Kit { MusicUi.kit }
@MainActor var T: any Style { kit.style }
@MainActor var EDGE: Double { T.side }
/// What the texts call the device you're holding.
public let ME = DEVICE == "iPhone" ? "phone" : DEVICE
let WALL = [GridItem(.adaptive(minimum: 136, maximum: 200), spacing: 18, alignment: .top)]

// The app's own pieces, under the names the pages use.
struct Pill: View { let text: String; var icon: String?; var main = false, on = false; let run: () -> Void; var body: some View { kit.pill(text, icon: icon, main: main, on: on, run: run) } }
struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { kit.press(AnyView(c.label), down: c.isPressed) } }
struct Head: View { let text: String; var note: String?; var body: some View { kit.heading(text, note: note) } }
struct Shelf<V: View>: View { let title: String, items: [Item]; @ViewBuilder let card: (Item) -> V; var body: some View { kit.shelf(title, items) { AnyView(card($0)) } } }
struct PageScroll<V: View>: View { @ViewBuilder let content: V; var body: some View { kit.page(AnyView(content)) } }
struct Pic: View { let url: URL?; var body: some View { kit.picture(url) } }
struct Scrub: View { let at: Double, long: Double, height: Double; let seek: (Double) -> Void; var body: some View { kit.seek(at: at, long: long, height: height, to: seek) } }
extension View { func lifted() -> some View { kit.lift(AnyView(self)) }; func floated() -> some View { kit.float(AnyView(self)) } }

/// Wraps chips onto as many lines as they need.
public struct Flow: Layout { let gap: Double; public init(gap: Double = 10) { self.gap = gap }
    private func place(_ s: Subviews, _ w: Double) -> ([CGPoint], Double) { var x = 0.0, y = 0.0, tall = 0.0, out: [CGPoint] = []; for v in s { let z = v.sizeThatFits(.unspecified); if x > 0, x + z.width > w { x = 0; y += tall + gap; tall = 0 }; out.append(CGPoint(x: x, y: y)); x += z.width + gap; tall = max(tall, z.height) }; return (out, y + tall) }
    public func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { let w = p.width ?? 700; return CGSize(width: w, height: place(subviews, w).1) }
    public func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { for (v, o) in zip(subviews, place(subviews, b.width).0) { v.place(at: CGPoint(x: b.minX + o.x, y: b.minY + o.y), proposal: .unspecified) } } }
public func clock(_ ms: Double) -> String { let s = Int(max(0, ms) / 1000); return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
public func length(_ ms: Double) -> String { let m = max(1, Int((ms / 60_000).rounded())); return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m" }

/// Loads something when it appears and again, quietly, when `key` changes.
struct Load<D, V: View>: View { let key: AnyHashable; let get: () async throws -> D; @ViewBuilder let show: (D) -> V
    @State private var data: D?; @State private var error: String?; @State private var tries = 0
    init(_ key: AnyHashable, _ get: @escaping () async throws -> D, @ViewBuilder show: @escaping (D) -> V) { self.key = key; self.get = get; self.show = show }
    var body: some View { Group { if let data { show(data) }
        else if let error { VStack(spacing: 16) { Text(error).font(T.text).foregroundStyle(T.sub).multilineTextAlignment(.center); Pill(text: "Try again", main: true) { tries += 1; self.error = nil } }.padding(40).frame(maxWidth: .infinity, minHeight: 300) }
        else { ProgressView().tint(T.acc).controlSize(.large).frame(maxWidth: .infinity, minHeight: 300) } }
        .task(id: [key, AnyHashable(tries)]) { do { let d = try await get(); if !Task.isCancelled { data = d } } catch { if !Task.isCancelled, data == nil { self.error = error.localizedDescription } } } } }
