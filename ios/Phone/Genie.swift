#if os(iOS)
import KikuMusic
import SwiftUI

/// A page poured out of a small card, or back into it, the way windows leave the Dock on a Mac. `p` is 0 inside the card and 1 when the page fills the screen.
struct Genie: View, Animatable { var p: Double; let image: UIImage; let slot: CGRect
    var animatableData: Double { get { p } set { p = newValue } }
    var body: some View { Canvas { c, size in let W = size.width, H = size.height, back = 1 - p, rows = 150
        func soft(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
        let pinch = soft(back / 0.55), drop = soft((back - 0.2) / 0.8)
        func y(_ v: Double) -> Double { v * H + (slot.minY + v * slot.height - v * H) * drop }
        func sides(_ y: Double) -> (Double, Double) { let s = soft(y / max(1, slot.minY)) * pinch; return (slot.minX * s, W + (slot.maxX - W) * s) }
        var edge = Path(); for n in 0...rows { let a = y(Double(n) / Double(rows)); edge.n(sides(a).0, a) }; for n in (0...rows).reversed() { let a = y(Double(n) / Double(rows)); edge.n(sides(a).1, a) }; edge.closeSubpath()
        c.clip(to: edge); c.opacity = min(1, p / 0.12); let pic = c.resolve(Image(uiImage: image))
        for n in 0..<rows { let v = Double(n) / Double(rows), a = y(v), b = y(v + 1 / Double(rows)), (l, r) = sides((a + b) / 2), tall = (b - a) * Double(rows)
            var row = c; row.clip(to: Path(CGRect(x: 0, y: a, width: W, height: b - a + 0.6))); row.draw(pic, in: CGRect(x: l, y: a - v * tall, width: r - l, height: tall)) }
    }.ignoresSafeArea().accessibilityHidden(true) }
}
private extension Path { mutating func n(_ x: Double, _ y: Double) { let p = CGPoint(x: x, y: y); if isEmpty { move(to: p) } else { addLine(to: p) } } }

/// The lyrics page with its way in and out. A picture of the page does the moving, then the page itself takes over.
struct LyricsOver: View { let id: UUID; let ui = Ui.shared; @State private var p = 0.0; @State private var image: UIImage?; @State private var live = false
    /// The page itself is only made once the picture has landed: making it takes long enough to be seen as a stutter.
    @State private var built = false
    private func leave() {
        guard live, !UIAccessibility.isReduceMotionEnabled, let w = Self.window else { return ui.back() }
        image = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: false) }; p = 1; live = false
        withAnimation(.easeIn(duration: 0.36)) { p = 0 } completion: { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { ui.over.removeAll { $0.id == id } } }
    }
    static var window: UIWindow? { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first }
    var body: some View { ZStack { if built { LyricsView(close: leave).opacity(live ? 1 : 0).allowsHitTesting(live) }; if let image { Genie(p: p, image: image, slot: ui.slot).allowsHitTesting(false) } }
        .onAppear { guard let s = ui.still else { built = true; live = true; return }; ui.still = nil; image = s
            Task { try? await Task.sleep(for: .seconds(0.03))
                withAnimation(.timingCurve(0.35, 0, 0.25, 1, duration: 0.44)) { p = 1 } completion: { built = true; live = true; Task { try? await Task.sleep(for: .seconds(0.2)); withAnimation(.easeOut(duration: 0.12)) { image = nil } } } } } }
}
/// The lyrics page as it is about to look, for the picture it opens with.
struct LyricsStill: View { let now: Item, lines: [LyricLine], at: Int, bg: Color, safe: EdgeInsets
    private func text(_ r: Range<Int>) -> some View { VStack(alignment: .leading, spacing: 0) { ForEach(r, id: \.self) { n in Text(lines[n].text.isEmpty ? "♪" : lines[n].text).font(.k(27, .heavy)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).opacity(lines[n].ms == nil || n == at ? 1 : DIM).padding(.horizontal, 24).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading) } } }
    var body: some View { VStack(spacing: 0) {
        LyricsTop(now: now) {}
        GeometryReader { g in let spot = g.size.height * 0.3 - 15
            if Double(at) * 50 + 26 < spot { text(0..<min(lines.count, 16)).padding(.top, 26) }
            else { ZStack(alignment: .topLeading) { Color.clear.frame(height: spot).overlay(alignment: .bottom) { text(max(0, at - 6)..<at) }; text(at..<min(lines.count, at + 14)).offset(y: spot) } }
        }.clipped().overlay(alignment: .bottom) { LinearGradient(colors: [bg.opacity(0), bg], startPoint: .top, endPoint: .bottom).frame(height: 64) }
        LyricsEnd()
    }.padding(safe).foregroundStyle(.white).background(bg) }
}
extension Ui {
    /// Opens the lyrics out of their card on the player.
    func openLyrics(_ now: Item, _ lines: [LyricLine], _ bg: Color) {
        guard over.last?.kind != "Lyrics" else { return } // A second tap while it is still opening.
        guard !UIAccessibility.isReduceMotionEnabled, slot.height > 0, !lines.isEmpty, let w = LyricsOver.window else { return cover("Lyrics") }
        let i = w.safeAreaInsets, r = ImageRenderer(content: LyricsStill(now: now, lines: lines, at: max(0, sung(lines, Deck.shared.exact)), bg: bg, safe: EdgeInsets(top: i.top, leading: 0, bottom: i.bottom, trailing: 0)).frame(width: w.bounds.width, height: w.bounds.height).environment(\.coverLook, coverLook)); r.scale = 2
        still = r.uiImage; if still == nil { return cover("Lyrics") }
        var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { over.append(Over(kind: "Lyrics")) }
    }
}
#endif
