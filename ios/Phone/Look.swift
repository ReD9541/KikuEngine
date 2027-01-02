#if os(iOS)
import KikuMusic
import SwiftUI

extension Color {
    init(hex: UInt) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}
extension Font {
    /// Kiku's text size, following the phone's text size setting up to a point.
    static func k(_ size: Double, _ weight: Font.Weight = .regular, _ design: Font.Design = .default) -> Font { .system(size: min(size * 1.35, UIFontMetrics.default.scaledValue(for: size)), weight: weight, design: design) }
}

/// One look for the whole app. `hue` tints page tops and the player; without one they take the cover's colour.
public struct Look: Identifiable {
    public let id: String; let name: String, about: String; var light = false
    public let bg: Color, card: Color, high: Color, text: Color, sub: Color; let accent: Color, onAccent: Color, good: Color
    var mini: Color?; let miniAccent: Color; var hue: Color?; var lyrics: Color?; let liked: Color, likedTop: Color, line: Color, track: Color, danger: Color; var trim: Color?; let mid: Color
}
/// The same three themes as Yomu, ReadMuch, RedHUD and the homepage. Colours come from RedServer Console, the shared design system. Contract is always night.
let LOOKS = [
    Look(id: "contract", name: "Contract", about: "Violet night with gold trim", bg: Color(hex: 0x110C1B), card: Color(hex: 0x1C1529), high: Color(hex: 0x2E2147), text: Color(hex: 0xF3F5FC), sub: Color(hex: 0xB4BDD6), accent: Color(hex: 0xB69BFF), onAccent: Color(hex: 0x1A1030), good: Color(hex: 0xA8D94A),
         mini: Color(hex: 0x2E2147), miniAccent: Color(hex: 0xB69BFF), hue: Color(hex: 0x3E2C6B), lyrics: Color(hex: 0x3E2C6B), liked: Color(hex: 0x6544B0), likedTop: Color(hex: 0x4A3485), line: Color(hex: 0x8F99B8), track: Color(hex: 0x3B2F55), danger: Color(hex: 0xFF5A5F), trim: Color(hex: 0xC9A43A), mid: Color(hex: 0x1F1733)),
    Look(id: "haruki", name: "Haruki", about: "Cherry blossom: blush paper and plum ink", light: true, bg: Color(hex: 0xFFF5F7), card: .white, high: Color(hex: 0xFBE0E8), text: Color(hex: 0x2E1E24), sub: Color(hex: 0x6F5660), accent: Color(hex: 0x8C3A5E), onAccent: .white, good: Color(hex: 0x55723F),
         mini: Color(hex: 0x8C3A5E), miniAccent: Color(hex: 0xF4A6BE), hue: Color(hex: 0xF4B3C7), lyrics: Color(hex: 0x8C3A5E), liked: Color(hex: 0xD9577F), likedTop: Color(hex: 0xF4A6BE), line: Color(hex: 0xA87788), track: Color(hex: 0xEFCFD9), danger: Color(hex: 0xB3261E), mid: Color(hex: 0xFDE3EA)),
    Look(id: "neutral", name: "Neutral", about: "Quiet greys with one steel blue", light: true, bg: Color(hex: 0xF3F4F6), card: .white, high: Color(hex: 0xE6E8EC), text: Color(hex: 0x1D2024), sub: Color(hex: 0x4A4F57), accent: Color(hex: 0x3D5A80), onAccent: .white, good: Color(hex: 0x275B41),
         mini: Color(hex: 0x3D5A80), miniAccent: Color(hex: 0xDBE7F5), hue: Color(hex: 0xC9D6E6), lyrics: Color(hex: 0x3D5A80), liked: Color(hex: 0x5B7BA3), likedTop: Color(hex: 0xB9CADF), line: Color(hex: 0x868C96), track: Color(hex: 0xDADDE2), danger: Color(hex: 0xA01F18), mid: Color(hex: 0xE3E9F1)),
]
private let NIGHT = [
    Look(id: "haruki", name: "Haruki", about: "Cherry blossom: blush paper and plum ink", bg: Color(hex: 0x1A1114), card: Color(hex: 0x271A20), high: Color(hex: 0x3A2A31), text: Color(hex: 0xEEDFE4), sub: Color(hex: 0xD2BFC6), accent: Color(hex: 0xF2A7C3), onAccent: Color(hex: 0x4A1028), good: Color(hex: 0xA9C99A),
         mini: Color(hex: 0x5C2440), miniAccent: Color(hex: 0xFFD9E4), hue: Color(hex: 0x5C2440), lyrics: Color(hex: 0x5C2440), liked: Color(hex: 0xD9577F), likedTop: Color(hex: 0x7A3252), line: Color(hex: 0x9C8790), track: Color(hex: 0x4A3840), danger: Color(hex: 0xFF7B8A), mid: Color(hex: 0x331B27)),
    Look(id: "neutral", name: "Neutral", about: "Quiet greys with one steel blue", bg: Color(hex: 0x141517), card: Color(hex: 0x1E2023), high: Color(hex: 0x2A2D31), text: Color(hex: 0xECEEF0), sub: Color(hex: 0xBCC0C6), accent: Color(hex: 0x9DB7D6), onAccent: Color(hex: 0x14263D), good: Color(hex: 0x8FC3A3),
         mini: Color(hex: 0x2A2D31), miniAccent: Color(hex: 0x9DB7D6), hue: Color(hex: 0x34445A), lyrics: Color(hex: 0x34445A), liked: Color(hex: 0x4F6F97), likedTop: Color(hex: 0x34445A), line: Color(hex: 0x8B9097), track: Color(hex: 0x3A3E44), danger: Color(hex: 0xFF8A80), mid: Color(hex: 0x1F2732)),
]
/// The look you chose in Settings. Reading it in a page redraws that page when it changes.
/// Neutral, with the full-width cover on and Appearance on Auto, takes the playing cover's colours on every page. Contract and Haruki are their own colours.
public var L: Look { let own = chosenLook; return own.id == "neutral" && Prefs.shared.tone == "auto" ? MainActor.assumeIsolated { Ui.shared.coverLook } ?? own : own }
/// The theme in its own colours.
var chosenLook: Look { (LOOKS.first { $0.id == Prefs.shared.lookId } ?? LOOKS[0]).now }

extension Look {
    /// What you press on the player. By day it takes the accent; the dark looks leave it the colour of the words.
    var knob: Color { light ? accent : text }
    var knobInk: Color { light ? onAccent : bg }
    /// The theme in the brightness you chose.
    var now: Look { let s = Prefs.shared; return s.tone == "night" || s.tone == "auto" && (s.fullArt ? s.coverDark ?? s.phoneDark : s.phoneDark) ? NIGHT.first { $0.id == id } ?? self : self }
}
/// A cherry blossom, five petals round the middle.
struct Blossom: Shape {
    static let petal = Path { p in p.move(to: .zero); p.addCurve(to: pt(-5.3, -7.2), control1: pt(-2.2, -2.2), control2: pt(-5.5, -5.2)); p.addCurve(to: pt(-1.6, -10), control1: pt(-5.2, -9.4), control2: pt(-3, -10.4)); p.addLine(to: pt(0, -8.2)); p.addLine(to: pt(1.6, -10)); p.addCurve(to: pt(5.3, -7.2), control1: pt(3, -10.4), control2: pt(5.2, -9.4)); p.addCurve(to: .zero, control1: pt(5.5, -5.2), control2: pt(2.2, -2.2)); p.closeSubpath() }
    func path(in r: CGRect) -> Path { var all = Path(); for i in 0..<5 { all.addPath(Self.petal, transform: CGAffineTransform(translationX: r.midX, y: r.midY).rotated(by: Double(i) * 0.4 * .pi).scaledBy(x: r.width / 20 * 0.84, y: r.width / 20)) }; return all }
}
private func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
/// Kiku's mark: the kanji 菊 (kiku, chrysanthemum) in round, bowed strokes on a flat disc.
struct Logo: View {
    var size = 40.0; var disc: Color?; var ink: Color?
    private static let strokes: [(Path, Double)] = [
        (Path { p in p.move(to: pt(25, 27.5)); p.addQuadCurve(to: pt(75, 27.5), control: pt(50, 20.5)); p.move(to: pt(40, 15.5)); p.addLine(to: pt(40, 31.5)); p.move(to: pt(60, 15.5)); p.addLine(to: pt(60, 31.5)) }, 6.4),
        (Path { p in p.move(to: pt(35, 38)); p.addQuadCurve(to: pt(22, 56), control: pt(31.5, 48.5)); p.move(to: pt(33.5, 43.5)); p.addQuadCurve(to: pt(79, 43.5), control: pt(56, 38.5)); p.addLine(to: pt(79, 69)); p.addQuadCurve(to: pt(69, 80), control: pt(79, 81.5)) }, 6.4),
        (Path { p in p.move(to: pt(35.5, 64)); p.addQuadCurve(to: pt(64.5, 64), control: pt(50, 60)); p.move(to: pt(50, 51)); p.addLine(to: pt(50, 82)) }, 5.2),
        (Path { p in for (a, b) in [(pt(39.5, 53), pt(42.5, 57)), (pt(60.5, 53), pt(57.5, 57)), (pt(43.5, 70.5), pt(35.5, 78)), (pt(56.5, 70.5), pt(63, 76.5))] { p.move(to: a); p.addLine(to: b) } }, 5)]
    var body: some View { Canvas { c, s in
        c.scaleBy(x: s.width / 100, y: s.width / 100); c.fill(Path(ellipseIn: CGRect(x: 2, y: 2, width: 96, height: 96)), with: .color(disc ?? L.accent))
        for (p, w) in Self.strokes { c.stroke(p, with: .color(ink ?? L.onAccent), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round)) }
    }.frame(width: size, height: size).accessibilityElement().accessibilityLabel("Kiku") }
}

/// What sits behind the main pages: Contract's diagonal cut, or Haruki's cherry branch.
struct Scenery: View { var whole = true
    var body: some View { let id = L.id, trim = L.rule; return L.bg.overlay { Canvas { c, s in
        if id == "contract" {
            let w = s.width * 0.92, h = 620.0, e = pt(w - h * 0.466, h)
            c.fill(Path { p in p.move(to: .zero); p.addLine(to: pt(w, 0)); p.addLine(to: e); p.addLine(to: pt(0, h)); p.closeSubpath() }, with: .linearGradient(Gradient(colors: [L.high.opacity(0.7), L.high.opacity(0)]), startPoint: .zero, endPoint: pt(0, 520)))
            c.stroke(Path { p in p.move(to: pt(w, 0)); p.addLine(to: e) }, with: .linearGradient(Gradient(colors: [trim.opacity(0.6), trim.opacity(0)]), startPoint: .zero, endPoint: pt(0, 420)), lineWidth: 1)
        }
        if id == "haruki" {
            c.translateBy(x: s.width - 190, y: 30); let bark = GraphicsContext.Shading.color(Color(hex: 0x6B4A4F).opacity(0.22))
            c.stroke(Path { p in p.move(to: pt(200, 70)); p.addCurve(to: pt(20, 38), control1: pt(150, 40), control2: pt(110, 60)) }, with: bark, style: StrokeStyle(lineWidth: 5, lineCap: .round))
            c.stroke(Path { p in p.move(to: pt(120, 52)); p.addQuadCurve(to: pt(118, 104), control: pt(128, 78)) }, with: bark, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            for (x, y, r) in [(118.0, 104.0, 16.0), (160, 56, 20), (66, 46, 13), (24, 38, 10), (98, 74, 7)] {
                for i in 0..<5 { var g = c; g.translateBy(x: x, y: y); g.rotate(by: .degrees(Double(i) * 72)); g.scaleBy(x: r / 10, y: r / 10); g.fill(Blossom.petal, with: .color(Color(hex: 0xF4A6BE).opacity(0.5))) }
                c.fill(Path(ellipseIn: CGRect(x: x - r * 0.22, y: y - r * 0.22, width: r * 0.44, height: r * 0.44)), with: .color(Color(hex: 0xD9577F).opacity(0.45)))
            }
        }
    } }.ignoresSafeArea(edges: whole ? .all : []).accessibilityHidden(true) }
}
extension View {
    /// A raised card. Contract gives it a gold top edge; Haruki a soft outline.
    func panel(_ color: Color? = nil) -> some View { modifier(Panel(color: color)) }
    /// Tap to open, hold for the menu. Unlike a button, a hold or a swipe never counts as a tap too.
    func press(_ run: @escaping () -> Void, hold: @escaping () -> Void) -> some View { contentShape(Rectangle()).onTapGesture(perform: run).onLongPressGesture(minimumDuration: 0.45, perform: hold).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction(.default, run).accessibilityAction(named: "More", hold) }
    /// Closes a full page by pulling its top bar down.
    func pullDown(from: Double = 12, side: ((Double) -> Void)? = nil, _ close: @escaping () -> Void) -> some View { modifier(PullDown(from: from, side: side, close: close)) }
}

private struct Panel: ViewModifier { let color: Color?; @Themed var L
    @ViewBuilder func body(content: Content) -> some View {
        switch L.id {
        case "contract": content.background(color ?? L.card).clipShape(Cut()).overlay { Cut().stroke(L.rule.opacity(0.7), lineWidth: 1) }
        case "haruki": content.background(color ?? L.card).clipShape(.rect(cornerRadius: 4)).shadow(color: .black.opacity(0.14), radius: 6, y: 3)
        default: content.background(color ?? L.card).clipShape(.rect(cornerRadius: 8)).overlay { if L.light, color == nil { RoundedRectangle(cornerRadius: 8).strokeBorder(L.track) } }
        }
    }
}

/// Lets a page over the tabs be pulled down to close it. `side` hears about swipes to the left or right instead.
private struct PullDown: ViewModifier { let from: Double; let side: ((Double) -> Void)?; let close: () -> Void; let ui = Ui.shared; @GestureState private var held = false; @State private var down = false
    func body(content: Content) -> some View { content.contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: from, coordinateSpace: .global).updating($held) { _, s, _ in s = true }
            .onChanged { let t = $0.translation; if !down, t.height > abs(t.width) { down = true; ui.pulled = ui.over.last?.id }; if down { ui.pull = max(0, t.height) } }
            .onEnded { let t = $0.translation; if down { if t.height > 110 || t.height > 30 && $0.predictedEndTranslation.height > 350 { close() } } else if abs(t.width) > 70 { side?(t.width) } })
        .onChange(of: held) { if !held { down = false; if ui.pull > 0, ui.over.contains(where: { $0.id == ui.pulled }) { withAnimation(.snappy(duration: 0.25)) { ui.pull = 0 } } } } } }
/// Slides a page up from below the screen, and back down all the way. Only the picture moves: `.move` would leave the strips at the top and bottom of the screen out, so the bar showed through at one end and a piece of the page stayed behind at the other.
/// `down` is in pages, or in points when there is no `more`.
private struct Rise: GeometryEffect { var down: Double; var more: Double?
    var animatableData: Double { get { down } set { down = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: 0, y: more.map { down * (size.height + $0) } ?? down)) } }
/// A page on its way out lets taps through, because to iOS it's still where it was.
private struct Away: ViewModifier { let gone: Bool
    func body(content: Content) -> some View { content.modifier(Rise(down: gone ? 1 : 0, more: Ui.shared.top + Ui.shared.foot).ignoredByLayout()).allowsHitTesting(!gone) } }
extension AnyTransition { static var rise: AnyTransition { .modifier(active: Away(gone: true), identity: Away(gone: false)) } }
struct Pulled: ViewModifier { let id: UUID; let ui = Ui.shared
    func body(content: Content) -> some View { let y = ui.pull; content.modifier(Rise(down: ui.pulled == id ? y : 0).ignoredByLayout()) } }

extension Covers {
    private static var tints: [String: Color] = [:]
    static func known(_ i: Item?) -> Color? { i?.imageId.flatMap { tints[$0] } }
    /// The strongest colour in a cover, darkened so white text stays readable on it.
    static func tint(_ i: Item?) async -> Color {
        guard let i, let id = i.imageId else { return Color(hex: 0x2A2A2A) }; if let t = tints[id] { return t }
        guard let g = await load(i, 240)?.cgImage else { return Color(hex: 0x2A2A2A) }
        let (h, sat) = strongest(g); let t = Color(hue: h, saturation: min(0.6, sat), brightness: 0.38); tints[id] = t; return t
    }
    /// A picture shrunk to `side` dots each way, as red, green, blue and an unused byte.
    private static func dots(_ g: CGImage, _ side: Int) -> [UInt8] {
        var px = [UInt8](repeating: 0, count: side * side * 4)
        CGContext(data: &px, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(g, in: CGRect(x: 0, y: 0, width: side, height: side))
        return px
    }
    /// The hue and saturation that stand out most in a cover.
    private static func strongest(_ g: CGImage) -> (Double, Double) {
        let px = dots(g, 24); var x = 0.0, y = 0.0, sat = 0.0, w = 0.0
        for n in stride(from: 0, to: px.count, by: 4) {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0
            UIColor(red: CGFloat(px[n]) / 255, green: CGFloat(px[n + 1]) / 255, blue: CGFloat(px[n + 2]) / 255, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: nil)
            let k = s * b + 0.001; x += cos(h * 2 * .pi) * k; y += sin(h * 2 * .pi) * k; sat += s * k; w += k
        }
        let h = atan2(y, x) / (2 * .pi); return (h < 0 ? h + 1 : h, sat / w)
    }
    private static var colourings: [String: CoverColours] = [:]
    static func colours(_ i: Item) async -> CoverColours? {
        guard let id = i.imageId else { return nil }; if let c = colourings[id] { return c }
        guard let g = await load(i, 240)?.cgImage else { return nil }
        // A strip along an edge shrunk to one dot is the colour the page has to carry on with.
        func edge(_ from: Double) -> RGB? { g.cropping(to: CGRect(x: 0, y: Double(g.height) * from, width: Double(g.width), height: Double(g.height) * 0.06)).map { let p = dots($0, 1); return RGB(Double(p[0]) / 255, Double(p[1]) / 255, Double(p[2]) / 255) } }
        guard let top = edge(0), let bottom = edge(0.94) else { return nil }
        let px = dots(g, 24), all = stride(from: 0, to: px.count, by: 4).map { RGB(Double(px[$0]) / 255, Double(px[$0 + 1]) / 255, Double(px[$0 + 2]) / 255) }
        let c = CoverColours(top: top, bottom: bottom, vivid: CoverColours.strongest(all)); colourings[id] = c; return c
    }
}
extension Color { init(_ c: RGB) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b) } }
extension Look {
    /// The chosen theme repainted in a cover's colours, without Contract's gold trim.
    func painted(_ c: CoverColours) -> Look {
        func step(_ by: Double) -> Color { Color(c.bottom.mix(c.ink, by)) }
        let bg = Color(c.bottom), accent = Color(c.accent), text = Color(c.ink)
        return Look(id: id, name: name, about: about, light: c.light, bg: bg, card: step(0.08), high: step(0.14), text: text, sub: Color(c.sub), accent: accent, onAccent: bg, good: good,
                    mini: bg, miniAccent: accent, hue: bg, lyrics: wordsColor(Color(c.vivid)), liked: liked, likedTop: likedTop, line: step(0.4), track: step(0.2), danger: danger, trim: nil, mid: bg)
    }
}
private struct CoverLook: EnvironmentKey { static var defaultValue: Look? { nil } }
extension EnvironmentValues { var coverLook: Look? { get { self[CoverLook.self] } set { self[CoverLook.self] = newValue } } }
/// `@Themed private var L` gives a view the playing cover's colours on the player, and the chosen theme everywhere else.
@MainActor @propertyWrapper struct Themed: DynamicProperty { @Environment(\.coverLook) private var cover; var wrappedValue: Look { cover ?? L } }

/// Violet into sea green, for the Liked Songs cover.
struct Cover: View { @Themed var L;
    let item: Item?; var px = 400; var corner = 4.0; var square = true; @State private var image: UIImage?; @State private var shown: String?
    private var key: String { "\(item?.imageId ?? "")-\(item?.tag ?? "")" }
    private var icon: String { switch item?.type { case "MusicArtist": "person"; case "Playlist": "queue"; case "Saved": "downArrow"; case "Liked": "heartOn"; default: "note" } }
    var body: some View {
        let liked = item?.type == "Liked", pic = shown == key ? image : Covers.ready(item, px)
        let art = Group { liked ? L.liked : L.high }.overlay { GeometryReader { g in ZStack { if let pic, !liked { Image(uiImage: pic).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() } else { Ic(icon, min(g.size.width, g.size.height) * 0.34).foregroundStyle(liked ? .white : L.sub) } }.frame(width: g.size.width, height: g.size.height) } }
        return Group { if square { art.aspectRatio(1, contentMode: .fit) } else { art } }.clipShape(item?.type == "MusicArtist" ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: corner))).accessibilityHidden(true)
            .task(id: key + Store.shared.base + (Store.shared.online == nil ? "" : "+")) { guard let item, item.imageId != nil, !liked, shown != key || image == nil else { return }; let i = await Covers.load(item, px); if !Task.isCancelled, let i { image = i; shown = key } }
    }
}
/// Four covers from the songs, for a playlist that has no picture of its own yet.
struct Quad: View { let songs: [Item]
    var body: some View { var seen = Set<String?>(); let d = songs.filter { seen.insert($0.imageId).inserted }; let four = (0..<4).map { d[d.count < 4 ? $0 % d.count : $0] }
        return VStack(spacing: 0) { ForEach(0..<2, id: \.self) { r in HStack(spacing: 0) { ForEach(0..<2, id: \.self) { Cover(item: four[r * 2 + $0], px: 240, corner: 0) } } } }.clipShape(.rect(cornerRadius: 4)) } }
/// Gives its content the tint of a song or album, or the look's own.
struct Tinted<V: View>: View { let item: Item?; @ViewBuilder let content: (Color) -> V; @State private var c: Color?
    var body: some View { content(L.hue ?? c ?? Covers.known(item) ?? Color(hex: 0x2A2A2A)).task(id: item?.imageId) { let t = await Covers.tint(item); withAnimation { c = t } } } }

struct SeekBar: View { @Themed var L;
    let play = Deck.shared; var color: Color?; var sub: Color?; @State private var drag: Double?
    var body: some View {
        let at = drag ?? (play.duration > 0 ? min(1, play.position / play.duration) : 0), c = color ?? L.knob
        VStack(spacing: 0) {
            Slide(at: at, color: c, glides: drag == nil && play.playing && play.gliding, moved: { drag = $0 }) { if let d = drag { play.seek(d * play.duration) }; drag = nil }
            HStack { Text(clock(at * play.duration)); Spacer(); Text("-" + clock(play.duration - at * play.duration)) }.font(.k(13)).monospacedDigit().foregroundStyle(sub ?? L.sub)
        }.accessibilityElement().accessibilityLabel("Position").accessibilityValue(clock(at * play.duration)).accessibilityAdjustableAction { play.seek(max(0, min(play.duration - 500, play.position + ($0 == .increment ? 15_000 : -15_000)))) }
    }
}
/// A line with a knob to drag, for the place in the song and the volume.
private struct Slide: View { @Themed var L; let at: Double, color: Color; var glides = false; let moved: (Double) -> Void; var done: () -> Void = {}
    var body: some View { GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(color.opacity(0.3)).frame(height: 4); Capsule().fill(color).frame(width: max(4, g.size.width * at), height: 4); Group { if L.id == "haruki" { Blossom().fill(color).overlay { Circle().fill(L.miniAccent).frame(width: 4) }.frame(width: 20, height: 20) } else { Circle().fill(color).frame(width: 12) } }.frame(width: 12, height: 20).offset(x: g.size.width * at - 6) }.frame(maxHeight: .infinity).contentShape(Rectangle()).animation(glides ? .linear(duration: 0.5) : nil, value: at).geometryGroup()
            .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { moved(min(1, max(0, $0.location.x / g.size.width))) }.onEnded { _ in done() }) }.frame(height: 32) }
}
/// The volume of the device you control, or Kiku's own on this one.
struct VolumeBar: View { @Themed var L; let name: String, volume: Int; let set: (Int) -> Void
    var body: some View { HStack(spacing: 14) { Ic("volume", 19).foregroundStyle(L.sub); Slide(at: Double(volume) / 100, color: L.accent, moved: { set(Int(($0 * 100).rounded())) }); Text("\(volume)").font(.k(13)).monospacedDigit().foregroundStyle(L.sub).frame(minWidth: 28, alignment: .trailing) }.padding(.horizontal, 20).padding(.vertical, 4)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue("\(volume) percent").accessibilityAdjustableAction { set(min(100, max(0, volume + ($0 == .increment ? 5 : -5)))) } }
}
/// One of Kiku's own icons, the same drawings as in the Android app, or Apple's for something new.
struct Ic: View { let name: String, size: Double
    init(_ name: String, _ size: Double) { self.name = name; self.size = size }
    /// Which icons are Kiku's own. Looked up once each, because asking on every redraw is slow enough to make screens stutter.
    private static var own: [String: Bool] = [:]
    private var mine: Bool { if let m = Self.own[name] { return m }; let m = UIImage(named: name, in: .module, with: nil) != nil; Self.own[name] = m; return m }
    var body: some View { (mine ? Image(name, bundle: .module) : Image(systemName: name)).resizable().frame(width: size * 1.25, height: size * 1.25).accessibilityHidden(true) } }
struct Btn: View { @Themed var L; let icon: String, label: String; var tint: Color?; var size = 21.0; let run: () -> Void
    var body: some View { Button(action: run) { Ic(icon, size).foregroundStyle(tint ?? L.text).frame(minWidth: 46, minHeight: 46).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(label) } }
/// Saves with one tap. Once it's saved the tick opens the playlists, where a song can go in or out of any of them.
struct SaveBtn: View { @Themed var L; let item: Item; var tint: Color?; var size = 24.0; var on: Color?; let ui = Ui.shared
    var body: some View { let saved = ui.liked(item), song = item.type == "Audio"
        Btn(icon: saved ? "checkOn" : "addCircle", label: !saved ? (song ? "Add to Liked Songs" : "Save") : song ? "In Liked Songs. Change playlists" : "Remove from saved", tint: saved ? on ?? L.accent : tint, size: size) { if saved, song { ui.cover("AddTo", nil, [item]) } else { ui.like(item) } } } }
/// Shuffle, repeat or the sleep timer, with a dot under it while it's on.
struct ShuffleBtn: View { @Themed var L; let on: Bool, label: String; var off: Color?; let size: Double; var icon = "shuffle"; let run: () -> Void
    var body: some View { Btn(icon: icon, label: label, tint: on ? L.accent : off, size: size, run: run).overlay(alignment: .bottom) { if on { Circle().fill(L.accent).frame(width: 4, height: 4).padding(.bottom, 4).allowsHitTesting(false) } } } }
/// Back, in a see-through circle.
struct BackBtn: View { var photo = false; var icon = "back", label = "Back"; let run: () -> Void
    var body: some View { Button(action: run) { Ic(icon, 19).foregroundStyle(photo ? .white : L.text).frame(width: 44, height: 44).background(photo ? .black.opacity(0.5) : L.light ? .white.opacity(0.6) : .black.opacity(0.32), in: Circle()).contentShape(Circle()) }.buttonStyle(.plain).accessibilityLabel(label).padding(.leading, 8) } }
/// One line that slides past when it's too long to fit. With Reduce Motion on, it is cut off instead.
struct Marquee: View { let text: String, font: Font; @State private var full = 0.0; @State private var room = 0.0; @State private var x = 0.0; @Environment(\.accessibilityReduceMotion) private var still; private let gap = 40.0
    var body: some View { let long = !still && room > 0 && full > room + 1
        Text(text).font(font).lineLimit(1).opacity(long ? 0 : 1).frame(maxWidth: .infinity, alignment: .leading).onGeometryChange(for: Double.self) { $0.size.width } action: { room = $0 }
            .background { Text(text).font(font).lineLimit(1).fixedSize().hidden().onGeometryChange(for: Double.self) { $0.size.width } action: { full = $0 } }
            .overlay(alignment: .leading) { if long { HStack(spacing: gap) { Text(text); Text(text) }.font(font).lineLimit(1).fixedSize().offset(x: x).accessibilityHidden(true) } }.clipped()
            .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(.isStaticText)
            .task(id: [text, "\(full)", "\(long)"]) { x = 0; while long, !Task.isCancelled { try? await Task.sleep(for: .seconds(3)); if Task.isCancelled { break }; let far = full + gap, time = far / 34; withAnimation(.linear(duration: time)) { x = -far }; try? await Task.sleep(for: .seconds(time)); if Task.isCancelled { break }; var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { x = 0 } } } } }
/// The big play button of a page. While the page's music is on, it pauses and resumes it instead of starting over. `songs` are the ones on show, when the page is filtered.
struct RoundPlay: View { let d: Detail; var songs: [Item]?; let run: () -> Void; let play = Deck.shared
    var body: some View { let now = play.current, here = now != nil && play.source == d.item.name && (!d.ready || now!.manual || (songs ?? d.songs).contains { $0.id == now!.id }), on = here && (play.playing || play.buffering)
        Button { if here, !play.over() { play.toggle() } else { run() } } label: { Ic(on ? "pause" : "play", 22).foregroundStyle(L.onAccent).frame(width: 48, height: 48).background(L.accent, in: Circle()).sealed(L) }.buttonStyle(.plain).accessibilityLabel(on ? "Pause" : "Play") } }
struct PillLabel: View { @Themed var L; let text: String; var kind = "accent", wide = false
    var body: some View { Text(text).font(.k(16, .bold)).lineLimit(1).foregroundStyle(kind == "accent" ? L.onAccent : kind == "solid" ? L.bg : L.text).padding(.horizontal, wide ? 12 : 26).frame(maxWidth: wide ? .infinity : nil, minHeight: 50).background(kind == "accent" ? L.accent : kind == "solid" ? L.text : .clear, in: Capsule()).overlay { if kind == "line" { Capsule().strokeBorder(L.line) } }.contentShape(Capsule()) } }
struct Pill: View { let text: String; var kind = "accent", wide = false; let run: () -> Void; @Environment(\.isEnabled) private var on
    var body: some View { Button(action: run) { PillLabel(text: text, kind: kind, wide: wide) }.buttonStyle(.plain).opacity(on ? 1 : 0.5) } }
struct Chip: View { let text: String; var on = false; let run: () -> Void
    var body: some View { Button(action: run) { Text(text).font(.k(14, .medium)).lineLimit(1).foregroundStyle(on ? L.onAccent : L.text).padding(.horizontal, 15).frame(minHeight: 34).background(on ? L.accent : L.high, in: chipShape(L)).padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []) } }
/// When `picked` changes, the row slides back to its start, where the picked chip goes.
struct Chips<V: View>: View { var picked = ""; @ViewBuilder let content: V
    var body: some View { ScrollViewReader { p in ScrollView(.horizontal) { HStack(spacing: 8) { content }.padding(.horizontal, 16).id("row") }.scrollIndicators(.hidden).onChange(of: picked) { withAnimation(.snappy(duration: 0.32)) { p.scrollTo("row", anchor: .leading) } } } } }
/// The person's initial, which opens Settings.
struct Avatar: View { var size = 34.0
    var body: some View { Text(Store.shared.userName.isEmpty ? "K" : Store.shared.userName.prefix(1).uppercased()).font(.system(size: size * 0.44, weight: .bold)).foregroundStyle(L.onAccent).frame(width: size, height: size).background(L.accent, in: Circle()) } }

struct H2: View { @Themed var L; let text: String; var top = 28.0, size = 21.0; var number: String?; var more: (() -> Void)?
    var body: some View { HStack(spacing: 8) {
        if L.id == "contract" { if let number { Text(number).font(.system(size: 16, design: .serif).italic()).foregroundStyle(L.rule).accessibilityHidden(true) } else { Rectangle().fill(L.rule).frame(width: 7, height: 7).rotationEffect(.degrees(45)).accessibilityHidden(true) } }
        Group { if L.id == "contract" { Text(text).font(.k(size + 1, .heavy, .serif).smallCaps()).padding(.bottom, 3).overlay(alignment: .bottom) { L.rule.opacity(0.5).frame(height: 1) } } else { Text(text).font(L.id == "haruki" ? .k(size + 2, .medium, .serif).italic() : .k(size, .heavy)) } }.lineLimit(2).accessibilityAddTraits(.isHeader)
        if L.id == "haruki" { Blossom().fill(L.bloom).frame(width: 14, height: 14).accessibilityHidden(true) }
        Spacer(minLength: 0)
        if let more { Button("Show all", action: more).buttonStyle(.plain).font(.k(13, .bold)).foregroundStyle(L.sub).frame(minHeight: 32) }
    }.padding(.horizontal, 16).padding(.top, top).padding(.bottom, 10) } }
struct ExplicitBadge: View { @Themed var L; var color: Color?
    var body: some View { let c = color ?? L.sub; Text("E").font(.k(9, .heavy)).foregroundStyle(c).frame(width: 14, height: 14).overlay(RoundedRectangle(cornerRadius: 3).stroke(c)).accessibilityLabel("Explicit") } }
extension View { /// A player's line with the E in front of it when the song is marked.
    func marked(_ id: String, _ color: Color? = nil) -> some View { HStack(spacing: 5) { if Asian.marked.contains(id) { ExplicitBadge(color: color) }; self } } }
struct Two: View { @Themed var L; let title: String, sub: String; var color: Color?; var saved = false; var explicit = false
    var body: some View { VStack(alignment: .leading, spacing: 2) { Text(title).font(.k(16, .medium, L.id == "haruki" ? .serif : .default)).foregroundStyle(color ?? L.text)
        HStack(spacing: 5) { if saved { Ic("downArrow", 8).foregroundStyle(L.light ? .white : Color(hex: 0x0B0B0B)).frame(width: 14, height: 14).background(L.good, in: Circle()).accessibilityLabel("Downloaded") }; if explicit { ExplicitBadge() }; Text(sub).font(.k(13)).foregroundStyle(L.sub) } }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) } }
struct SongRow: View { @Themed var L;
    let item: Item; var number: Int?; var art = true; var sub: String?; var menu: (() -> Void)?; var end: AnyView?; var tick = true; let run: () -> Void
    var body: some View {
        let now = Deck.shared.current?.id == item.id, open = menu ?? { Ui.shared.show(item) }
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                if let number { Text(L.id == "contract" ? "§ \(number)" : "\(number)").font(L.id == "contract" ? .system(size: 15, design: .serif).italic() : .k(15, .medium)).foregroundStyle(now ? L.accent : L.id == "contract" ? L.rule : L.sub).lineLimit(1).frame(width: 40, alignment: .leading) }
                if art { Cover(item: item, px: 160).frame(width: 48).padding(.trailing, 12) }
                Two(title: item.name, sub: sub ?? item.artist, color: now ? L.accent : nil, saved: Downloads.shared.songs[item.id] != nil, explicit: Asian.marked.contains(item.id))
            }.padding(.leading, 16).frame(height: 64).press(run, hold: open)
            if let end { end } else { if tick, Ui.shared.liked(item) { Ic("checkOn", 14.5).foregroundStyle(L.accent).accessibilityHidden(false).accessibilityLabel("In Liked Songs").padding(.leading, 8) }; Btn(icon: "more", label: "More for \(item.name)", tint: L.sub, size: 17, run: open) }
        }.padding(.trailing, 4).overlay(alignment: .bottom) { (L.id == "contract" ? L.rule.opacity(0.3) : L.line.opacity(0.25)).frame(height: 1).padding(.horizontal, 16) }
    }
}
/// A row for anything that isn't a song: cover, two lines, and an optional end piece.
struct Line: View { @Themed var L; let item: Item; var sub: String?; var art = 48.0; var saved = false; var menu = true; var end: AnyView?; let run: () -> Void
    var body: some View { HStack(spacing: 0) {
        HStack(spacing: 12) { Cover(item: item, px: 180).frame(width: art); Two(title: item.name, sub: sub ?? item.tagged, saved: saved) }.padding(.leading, L.id == "neutral" ? 16 : 8).padding(.vertical, L.id == "neutral" ? 10 : 8).press(run) { if menu { Ui.shared.show(item) } }
        end
    }.padding(.trailing, 8).slip(L) } }
struct CardView: View { @Themed var L; let item: Item; var width: Double?
    var body: some View { let artist = item.type == "MusicArtist"
        let middle = artist || L.id != "neutral"
        VStack(alignment: middle ? .center : .leading, spacing: 0) { Group { if L.id == "neutral", !artist { Record(label: L.accent) { Cover(item: item, corner: 2) } } else { Cover(item: item) } }.padding(.bottom, 8); let type = ["MusicAlbum": "Album", "Mix": "Mix", "Playlist": "Playlist", "Liked": "Playlist", "Saved": "Playlist"][item.type], sub = type == "Playlist" ? (item.count > 0 ? tally(item.count) : "") : type != nil ? item.artist : item.kind
            if let type { Text(type).font(.k(13)).foregroundStyle(L.sub).padding(.bottom, 2) }; Text(item.name).font(.k(14, .bold, L.serif)).lineLimit(2).multilineTextAlignment(middle ? .center : .leading).fixedSize(horizontal: false, vertical: true); if !sub.isEmpty { Text(sub).font(.k(13)).foregroundStyle(L.sub).padding(.top, 2) } }.lineLimit(1).frame(maxWidth: width == nil ? .infinity : nil, alignment: middle ? .center : .leading).frame(width: width.map { CGFloat($0) * (L.id == "neutral" && !artist ? 1.16 : 1) - (L.id == "neutral" ? 0 : 14) }, alignment: middle ? .center : .leading).carded(L, item.id).press { Ui.shared.open(item) } hold: { Ui.shared.show(item) } } }
struct Shelf: View { @Themed var L; let title: String, items: [Item]; var width = 146.0; var number: String?; var more: (() -> Void)?
    var body: some View { if !items.isEmpty { VStack(spacing: 0) { H2(text: title, number: number, more: more); ScrollView(.horizontal) { Group {
        // A lazy row is only as tall as its first card, which shrinks the cover of one with a longer name.
        if items.count <= 20 { HStack(alignment: .top, spacing: 20) { cards } } else { LazyHStack(alignment: .top, spacing: 20) { cards } } }.padding(.horizontal, 16).padding(.vertical, L.id == "haruki" ? 8 : 0).overlay(alignment: .bottom) { if L.id == "neutral" { L.high.frame(height: 5).offset(y: 10) } }.padding(.bottom, L.id == "neutral" ? 10 : 0) }.scrollIndicators(.hidden) } } }
    private var cards: some View { ForEach(items) { CardView(item: $0, width: Ui.shared.wide ? width * 1.2 : width) } } }
struct Notice: View { let text: String; var action: String?; var run: () -> Void = {}
    var body: some View { VStack(spacing: 14) { Text(text).font(.k(16, .medium)).foregroundStyle(L.sub).multilineTextAlignment(.center); if let action { Pill(text: action, kind: "solid", run: run) } }.padding(40).frame(maxWidth: .infinity) } }
struct MenuRow: View { let text: String, icon: String; var sub: String?; var color: Color?; let run: () -> Void
    var body: some View { Button(action: run) { HStack(spacing: 18) { Ic(icon, 20).foregroundStyle(color ?? L.sub).frame(width: 26); VStack(alignment: .leading, spacing: 1) { Text(text).font(.k(16, .medium)).foregroundStyle(color ?? L.text); if let sub { Text(sub).font(.k(13)).foregroundStyle(L.sub) } }; Spacer(minLength: 0) }.padding(.horizontal, 20).padding(.vertical, 6).frame(minHeight: 50).contentShape(Rectangle()) }.buttonStyle(.plain) } }
struct SwitchRow: View { let title: String, sub: String; @Binding var on: Bool
    var body: some View { Toggle(isOn: $on) { VStack(alignment: .leading, spacing: 2) { Text(title).font(.k(16, .medium)); Text(sub).font(.k(13)).foregroundStyle(L.sub) } }.tint(L.accent).padding(.horizontal, 16).padding(.vertical, 9) } }
struct TopBar<End: View>: View { let title: String, icon: String, label: String, back: () -> Void, end: End
    init(title: String, icon: String = "back", label: String = "Back", back: @escaping () -> Void, @ViewBuilder end: () -> End = { EmptyView() }) { self.title = title; self.icon = icon; self.label = label; self.back = back; self.end = end() }
    var body: some View { ZStack { Text(title).font(.k(17, .bold)).lineLimit(1).padding(.horizontal, 64).accessibilityAddTraits(.isHeader); HStack { Btn(icon: icon, label: label, run: back); Spacer(); end } }.padding(4).pullDown { if icon != "back" { back() } } } }
struct Bar: View { let at: Double
    var body: some View { GeometryReader { g in Capsule().fill(L.track).overlay(alignment: .leading) { Capsule().fill(L.accent).frame(width: g.size.width * min(1, max(0, at))) } }.frame(height: 4) } }

/// Drag-to-reorder for rows of known height. `swap` trades places with a neighbour, by key.
struct Slot { let key: AnyHashable; let height: Double; var moves = true }
@Observable @MainActor final class Reorder {
    var key: AnyHashable?; var dy = 0.0; @ObservationIgnored weak var list: UIScrollView?
    @ObservationIgnored var last = 0.0; @ObservationIgnored var finger = 0.0; @ObservationIgnored var frame = CGRect.zero; @ObservationIgnored var offset = 0.0; @ObservationIgnored var limit = 0.0; @ObservationIgnored private var timer: Task<Void, Never>?
    private func top(_ k: AnyHashable, _ s: [Slot]) -> Double? { var y = 0.0; for r in s { if r.key == k { return y }; y += r.height }; return nil }
    func start(_ k: AnyHashable, _ rows: @escaping () -> [Slot], _ swap: @escaping (AnyHashable, AnyHashable) -> Void) {
        key = k; dy = 0; last = 0; timer?.cancel()
        timer = Task { while key != nil, !Task.isCancelled { // Scrolls while a row is held near the top or bottom edge.
            let step = finger < frame.minY + 50 ? -9.0 : finger > frame.maxY - 50 ? 9 : 0, to = min(max(0, offset + step), limit)
            if step != 0, frame.height > 0, to != offset { let by = to - offset; offset = to; list?.contentOffset.y = to - (list?.adjustedContentInset.top ?? 0); drag(by, rows, swap) }
            try? await Task.sleep(for: .milliseconds(16))
        } }
    }
    func drag(_ by: Double, _ rows: () -> [Slot], _ swap: (AnyHashable, AnyHashable) -> Void) {
        dy += by
        for _ in 0..<20 {
            guard let key else { return }; let s = rows(); guard let me = top(key, s), let h = s.first(where: { $0.key == key })?.height else { return }
            var y = 0.0; let mid = me + dy + h / 2; var over: AnyHashable?
            for r in s { if r.moves, r.key != key, mid > y, mid < y + r.height { over = r.key }; y += r.height }
            guard let over else { return }
            swap(key, over); guard let now = top(key, rows()), now != me else { return }; dy -= now - me
        }
    }
    func stop() { key = nil; dy = 0; timer?.cancel() }
}
struct Handle: View { @Themed var L; let r: Reorder; let key: AnyHashable; let name: String; let rows: () -> [Slot]; let swap: (AnyHashable, AnyHashable) -> Void; var done: () -> Void = {}; @GestureState private var held = false
    private func step(_ by: Int) { let s = rows().filter(\.moves); if let n = s.firstIndex(where: { $0.key == key }), s.indices.contains(n + by) { swap(key, s[n + by].key); done() } }
    var body: some View { Ic("drag", 18).foregroundStyle(L.sub).frame(width: 48, height: 48).contentShape(Rectangle())
        .highPriorityGesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).updating($held) { _, s, _ in s = true }.onChanged { g in if r.key != key { r.start(key, rows, swap) }; r.finger = g.location.y; let by = g.translation.height - r.last; r.last = g.translation.height; r.drag(by, rows, swap) })
        .onChange(of: held) { if !held, r.key == key { withAnimation(.snappy(duration: 0.15)) { r.stop() }; done() } }
        .accessibilityElement().accessibilityLabel("Drag to move \(name)").accessibilityAction(named: "Move up") { step(-1) }.accessibilityAction(named: "Move down") { step(1) } } }
extension View {
    func dragged(_ r: Reorder, _ key: AnyHashable) -> some View { background(r.key == key ? L.high : .clear).offset(y: r.key == key ? r.dy : 0).zIndex(r.key == key ? 1 : 0) }
    /// Goes on the list's content; `reorders` on the list itself.
    func reorderRows(_ r: Reorder) -> some View { background { ScrollTap(moved: { s in let i = s.adjustedContentInset; r.offset = s.contentOffset.y + i.top; r.limit = max(0, s.contentSize.height + i.top + i.bottom - s.bounds.height) }, found: { r.list = $0 }) } }
    func reorders(_ r: Reorder) -> some View { onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r.frame = $0 } }
}
#endif
