import Foundation

/// A colour as plain numbers, so its contrast can be worked out and tested anywhere.
struct RGB: Equatable, Sendable { var r, g, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    static let white = RGB(1, 1, 1), black = RGB(0.06, 0.06, 0.06)
    func mix(_ o: RGB, _ by: Double) -> RGB { RGB(r + (o.r - r) * by, g + (o.g - g) * by, b + (o.b - b) * by) }
    var luminance: Double { func l(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }; return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b) }
    func contrast(_ o: RGB) -> Double { let a = luminance, b = o.luminance; return (max(a, b) + 0.05) / (min(a, b) + 0.05) }
    /// Moved towards `end` only as far as it takes to stand out from `on` by `want` to one.
    func readable(on: RGB, _ want: Double, towards end: RGB) -> RGB { var k = 0.0; while k < 1, mix(end, k).contrast(on) < want { k += 0.04 }; return mix(end, min(1, k)) }
}

/// The colours a player takes from a cover.
struct CoverColours: Equatable, Sendable {
    /// The cover's own top and bottom edges, only pushed far enough for words to be read on them.
    let top, bottom: RGB
    let topLight, light: Bool
    /// Words, quieter words and the colour for what is on or pressed, all for the bottom colour.
    let ink, sub, accent: RGB
    let vivid: RGB
    /// `vivid` is the cover's strongest colour, nearly grey when the cover has none.
    init(top: RGB, bottom: RGB, vivid: RGB) {
        self.vivid = vivid
        func ground(_ c: RGB) -> (RGB, Bool) { let light = c.luminance > 0.35; return (c.readable(on: light ? .black : .white, 6, towards: light ? .white : .black), light) }
        (self.top, topLight) = ground(top); (self.bottom, light) = ground(bottom)
        ink = light ? .black : .white
        // Checked against a raised card too, which is a little nearer the words than the page.
        let card = self.bottom.mix(ink, 0.08)
        sub = self.bottom.mix(ink, 0.72).readable(on: card, 4.5, towards: ink)
        accent = vivid.readable(on: card, 4.5, towards: ink)
    }
}
