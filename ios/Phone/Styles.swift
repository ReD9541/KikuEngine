#if os(iOS)
import KikuMusic
import SwiftUI

// What makes each theme more than its colours: Contract is a signed page, Haruki a postcard, Neutral a record shelf.
// It goes by the theme's id, so it stays when a page takes a cover's colours.

extension Look {
    /// The line drawn round things: Contract's gold, or the cover's colour once a page is repainted.
    var rule: Color { trim ?? accent.opacity(0.75) }
    /// Haruki's tape, petals and stitching: its own pink, or the accent once repainted, where the pink would sink into the page.
    var bloom: Color { hue == bg ? accent.opacity(0.6) : likedTop }
    var serif: Font.Design { id == "neutral" ? .default : .serif }
}

/// A page with two corners cut off.
struct Cut: Shape { var c = 14.0
    func path(in r: CGRect) -> Path { Path { p in p.addLines([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX - c, y: r.minY), CGPoint(x: r.maxX, y: r.minY + c), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX + c, y: r.maxY), CGPoint(x: r.minX, y: r.maxY - c)]); p.closeSubpath() } }
}
private struct Slant: Shape {
    func path(in r: CGRect) -> Path { Path { p in p.addLines([CGPoint(x: r.minX + 7, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX - 7, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]); p.closeSubpath() } }
}
@MainActor func chipShape(_ l: Look) -> AnyShape { l.id == "contract" ? AnyShape(Slant()) : AnyShape(Capsule()) }

/// A record, its label in the accent.
private struct Disc: View { let label: Color
    var body: some View { GeometryReader { g in let d = g.size.width
        ZStack {
            Circle().fill(Color(hex: 0x0B0B0D))
            ForEach([0.86, 0.72, 0.58], id: \.self) { Circle().strokeBorder(.white.opacity(0.09), lineWidth: 1).frame(width: d * $0, height: d * $0) }
            Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1)
            Circle().fill(label).frame(width: d * 0.3, height: d * 0.3)
            Circle().fill(Color(hex: 0x0B0B0D)).frame(width: d * 0.05, height: d * 0.05)
        } } }
}
/// A sleeve with its record slid part of the way out, all inside the room it's given.
struct Record<V: View>: View { let label: Color; @ViewBuilder let cover: V
    var body: some View { Color.clear.aspectRatio(1.24, contentMode: .fit).overlay { GeometryReader { g in let s = g.size.height
        ZStack(alignment: .topLeading) {
            Disc(label: label).frame(width: s * 0.94, height: s * 0.94).offset(x: g.size.width - s * 0.94, y: s * 0.03)
            cover.frame(width: s, height: s).shadow(color: .black.opacity(0.35), radius: 5, x: 3)
        } } } }
}
/// The strip of tape that holds a postcard.
private struct Tape: View { let color: Color
    var body: some View { Rectangle().fill(color.opacity(0.65)).frame(width: 50, height: 15).rotationEffect(.degrees(-5)).offset(y: -7).accessibilityHidden(true) }
}

extension View {
    /// A card in a row or a grid.
    @MainActor @ViewBuilder func carded(_ l: Look, _ key: String) -> some View {
        switch l.id {
        case "contract": padding(7).background(l.card).clipShape(Cut()).overlay { Cut().stroke(l.rule, lineWidth: 1); Cut(c: 11).stroke(l.rule.opacity(0.45), lineWidth: 0.5).padding(3.5) }
        // The same tilt every time for the same thing, so a card doesn't jump as the page redraws.
        case "haruki": padding(7).background(l.card).shadow(color: .black.opacity(0.18), radius: 5, y: 3).overlay(alignment: .top) { Tape(color: l.bloom) }.rotationEffect(.degrees(Double(key.utf8.reduce(0) { $0 &+ Int($1) } % 3 - 1) * 1.8))
        default: self
        }
    }
    /// One of the quick picks at the top of Home.
    @MainActor @ViewBuilder func tiled(_ l: Look) -> some View {
        switch l.id {
        case "contract": background(l.card).clipShape(Cut(c: 10)).overlay(alignment: .top) { l.rule.frame(height: 1.5).padding(.trailing, 10) }
        case "haruki": padding(.horizontal, 2).background(l.card).overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(l.bloom, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 6])) }
        default: background(l.card).overlay(alignment: .leading) { l.accent.frame(width: 5) }.clipShape(.rect(cornerRadius: 3))
        }
    }
    /// A row of the library: a clause, a slip of paper, or a place on the shelf.
    @MainActor @ViewBuilder func slip(_ l: Look) -> some View {
        switch l.id {
        case "contract": background(l.card).clipShape(Cut(c: 12)).overlay(alignment: .top) { l.rule.opacity(0.6).frame(height: 1).padding(.trailing, 12) }.padding(.horizontal, 12).padding(.vertical, 4)
        case "haruki": background(l.card, in: .rect(cornerRadius: 3)).shadow(color: .black.opacity(0.12), radius: 4, y: 2).padding(.horizontal, 12).padding(.vertical, 4)
        default: overlay(alignment: .bottom) { l.high.frame(height: 5).padding(.horizontal, 16) }
        }
    }
    /// The big cover at the top of an album or playlist.
    @MainActor @ViewBuilder func framed(_ l: Look, _ caption: String) -> some View {
        switch l.id {
        case "contract": frame(width: 226, height: 226).padding(9).background(l.card).clipShape(Cut()).overlay { Cut().stroke(l.rule, lineWidth: 1.2) }
        case "haruki": VStack(spacing: 10) { frame(width: 220, height: 220); Text(caption).font(.system(size: 15, design: .serif).italic()).foregroundStyle(l.sub).lineLimit(1).frame(width: 220).accessibilityHidden(true) }
            .padding(11).background(l.card).shadow(color: .black.opacity(0.25), radius: 10, y: 6).rotationEffect(.degrees(-2))
        default: Record(label: l.accent) { self }.frame(height: 236)
        }
    }
    /// Round the big play button: a wax seal, or the edge of a record.
    @MainActor @ViewBuilder func sealed(_ l: Look) -> some View {
        switch l.id {
        case "contract": padding(3).overlay { Circle().strokeBorder(l.rule, lineWidth: 2) }
        case "neutral": padding(4).background(Color(hex: 0x0B0B0D), in: Circle()).overlay { Circle().strokeBorder(.white.opacity(0.22)) }
        default: self
        }
    }
    /// The play strip at the bottom.
    @MainActor @ViewBuilder func stripped(_ l: Look, covered: Bool, ink: Color) -> some View {
        let shape: AnyShape = l.id == "contract" ? AnyShape(Cut(c: 12)) : AnyShape(RoundedRectangle(cornerRadius: l.id == "haruki" ? 4 : 8))
        overlay(alignment: .top) { if l.id == "contract" { l.rule.frame(height: 2) } }
            .overlay(alignment: .leading) { if l.id == "neutral" { l.miniAccent.frame(width: 5) } }
            .clipShape(shape)
            .overlay { if l.id == "haruki" { shape.stroke(l.bloom, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 6])) } else if covered { shape.stroke(ink.opacity(0.18)) } }
    }
}
#endif
