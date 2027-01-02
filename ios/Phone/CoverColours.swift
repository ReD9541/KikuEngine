import Foundation

/// A colour as plain numbers, so its contrast can be worked out and tested anywhere.
struct RGB: Equatable, Sendable { var r, g, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    static let white = RGB(1, 1, 1), black = RGB(0.06, 0.06, 0.06)
    func mix(_ o: RGB, _ by: Double) -> RGB { RGB(r + (o.r - r) * by, g + (o.g - g) * by, b + (o.b - b) * by) }
    /// How much colour there is: none for black, white and grey.
    var chroma: Double { max(r, g, b) - min(r, g, b) }
    var luminance: Double { func l(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }; return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b) }
    func contrast(_ o: RGB) -> Double { let a = luminance, b = o.luminance; return (max(a, b) + 0.05) / (min(a, b) + 0.05) }
    /// Moved towards `end` only as far as it takes to stand out from `on` by `want` to one.
    func readable(on: RGB, _ want: Double, towards end: RGB) -> RGB { var k = 0.0; while k < 1, mix(end, k).contrast(on) < want { k += 0.04 }; return mix(end, min(1, k)) }
}

/// The colours a player takes from a cover.
struct CoverColours: Equatable, Sendable {
    /// The cover's own top and bottom edges, or a shade of its strongest colour where an edge has none,
    /// pushed far enough for words to be read on them.
    let top, bottom: RGB
    let topLight, light: Bool
    /// Words, quieter words and the colour for what is on or pressed, all for the bottom colour.
    let ink, sub, accent: RGB
    let vivid: RGB
    /// `vivid` is the cover's strongest colour, white when the cover has none.
    init(top: RGB, bottom: RGB, vivid: RGB) {
        self.vivid = vivid
        func ground(_ edge: RGB) -> (RGB, Bool) {
            let light = edge.luminance > 0.35
            // A black, white or grey edge takes the colour of the cover, deep or pale as the edge was; the art fades into it.
            let c = edge.chroma >= 0.15 || vivid.chroma < 0.08 ? edge : light ? RGB(1, 1, 1).mix(vivid, 0.4) : RGB.black.mix(vivid, 0.45)
            return (c.readable(on: light ? .black : .white, 6, towards: light ? .white : .black), light)
        }
        (self.top, topLight) = ground(top); (self.bottom, light) = ground(bottom)
        ink = light ? .black : .white
        // Checked against a raised card too, which is a little nearer the words than the page.
        let card = self.bottom.mix(ink, 0.08)
        sub = self.bottom.mix(ink, 0.72).readable(on: card, 4.5, towards: ink)
        accent = vivid.readable(on: card, 4.5, towards: ink)
    }
    /// The colour that stands out most among a cover's dots, at full brightness. White when the cover has next to none.
    static func strongest(_ dots: [RGB]) -> RGB {
        // Twelve slices of the colour wheel. Averaging all hues instead would turn red beside blue into a purple that isn't there.
        var slice = [(r: Double, g: Double, b: Double, w: Double)](repeating: (0, 0, 0, 0), count: 12)
        for c in dots where c.chroma > 0.05 {
            let top = max(c.r, c.g, c.b), d = c.chroma
            let hue = top == c.r ? (c.g - c.b) / d : top == c.g ? 2 + (c.b - c.r) / d : 4 + (c.r - c.g) / d
            let n = Int(((hue + 6.25) * 2)) % 12, w = d * d
            slice[n] = (slice[n].r + c.r * w, slice[n].g + c.g * w, slice[n].b + c.b * w, slice[n].w + w)
        }
        guard dots.reduce(0, { $0 + $1.chroma }) / Double(max(1, dots.count)) >= 0.03,
              let best = slice.max(by: { $0.w < $1.w }), best.w > 0 else { return RGB(1, 1, 1) }
        var c = RGB(best.r / best.w, best.g / best.w, best.b / best.w)
        let top = max(c.r, c.g, c.b); c = RGB(c.r / top, c.g / top, c.b / top)
        // No brighter a colour than 65% saturation.
        return c.chroma > 0.65 ? c.mix(RGB(1, 1, 1), 1 - 0.65 / c.chroma) : c
    }
}
