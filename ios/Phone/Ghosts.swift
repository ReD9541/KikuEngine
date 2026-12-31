#if os(iOS)
import KikuMusic
import SwiftUI

/// Grey stand-ins for rows that are on their way. They wait a moment, so quick pages never flash them.
struct Ghosts: View { var rows = 8; var art: Double? = 48; @State private var on = false; @State private var bright = false; @Environment(\.accessibilityReduceMotion) private var still
    var body: some View { VStack(spacing: 0) { ForEach(0..<rows, id: \.self) { n in HStack(spacing: 12) {
        if let art { RoundedRectangle(cornerRadius: 4).fill(L.high).frame(width: art, height: art) }
        VStack(alignment: .leading, spacing: 9) { Capsule().fill(L.high).frame(width: [210, 160, 235, 185][n % 4], height: 12); Capsule().fill(L.high).frame(width: [115, 135, 95][n % 3], height: 10) }; Spacer(minLength: 0)
    }.frame(height: art ?? 0 > 48 ? art! + 16 : 64).padding(.horizontal, 16) } }.modifier(Pulse(on: on, bright: bright)).task { try? await Task.sleep(for: .seconds(0.18)); on = true; if !still { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { bright = true } } else { bright = true } } }
}
private struct Pulse: ViewModifier { let on: Bool, bright: Bool
    func body(content: Content) -> some View { content.opacity(!on ? 0 : bright ? 1 : 0.45).accessibilityElement().accessibilityLabel("Loading") } }
/// The same for Home: two columns of tiles and rows of covers.
struct HomeGhost: View { @State private var on = false
    private func box(_ w: CGFloat?, _ h: CGFloat) -> some View { RoundedRectangle(cornerRadius: 4).fill(L.high).frame(width: w, height: h) }
    var body: some View { VStack(alignment: .leading, spacing: 0) { VStack(spacing: 8) { ForEach(0..<4, id: \.self) { _ in HStack(spacing: 8) { box(nil, 48); box(nil, 48) } } }.padding(.horizontal, 16).padding(.vertical, 6)
        ForEach([CGFloat(146), 112], id: \.self) { w in Capsule().fill(L.high).frame(width: 150, height: 16).padding(.top, 32).padding(.leading, 16); HStack(spacing: 20) { ForEach(0..<4, id: \.self) { _ in box(w, w) } }.padding(.top, 14).padding(.leading, 16).frame(width: 0, alignment: .leading) }
    }.modifier(Pulse(on: on, bright: true)).task { try? await Task.sleep(for: .seconds(0.18)); on = true } } }
#endif
