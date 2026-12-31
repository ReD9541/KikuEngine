#if os(iOS)
import KikuMusic
import SwiftUI

extension View {
    /// Keeps lists and forms to a comfortable width in the middle of a wide screen.
    @MainActor func readable(_ w: Double = 720) -> some View { frame(maxWidth: Ui.shared.wide ? w : .infinity).frame(maxWidth: .infinity) }
}

// What iPadOS 17 (the last one for the 2017 iPad Pro) doesn't have. Newer systems use Apple's own.
/// Reaches the scroll view its content sits in, for its position and whether a finger is on it.
struct ScrollTap: UIViewRepresentable { var moved: (UIScrollView) -> Void = { _ in }; var released: (UIScrollView) -> Void = { _ in }; var found: (UIScrollView) -> Void = { _ in }
    final class Probe: UIView { var tap: ScrollTap; private var seen: NSKeyValueObservation?, sized: NSKeyValueObservation?; private weak var on: UIScrollView?
        init(_ t: ScrollTap) { tap = t; super.init(frame: .zero); isUserInteractionEnabled = false }; required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() { super.didMoveToWindow(); guard window != nil else { return }; var v = superview; while let u = v, !(u is UIScrollView) { v = u.superview }
            guard let s = v as? UIScrollView, s !== on else { return }; on?.panGestureRecognizer.removeTarget(self, action: nil); on = s; tap.found(s)
            seen = s.observe(\.contentOffset, options: [.initial, .new]) { [weak self] s, _ in MainActor.assumeIsolated { self?.tap.moved(s) } }
            sized = s.observe(\.contentSize) { [weak self] s, _ in MainActor.assumeIsolated { self?.tap.moved(s) } }
            s.panGestureRecognizer.addTarget(self, action: #selector(pan)) }
        @objc func pan(_ g: UIPanGestureRecognizer) { if g.state == .ended, let on { tap.released(on) } } }
    func makeUIView(context: Context) -> Probe { Probe(self) }
    func updateUIView(_ v: Probe, context: Context) { v.tap = self } }

extension Color {
    func blend(_ o: Color, _ by: Double) -> Color { if #available(iOS 18, *) { return mix(with: o, by: by) }
        func parts(_ c: Color) -> [CGFloat] { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a); return [r, g, b, a] }
        let m = zip(parts(self), parts(o)).map { $0 + ($1 - $0) * by }; return Color(.sRGB, red: m[0], green: m[1], blue: m[2], opacity: m[3]) }
}
extension View {
    @ViewBuilder func plainEdge(_ on: Bool = true) -> some View { if #available(iOS 26, *) { scrollEdgeEffectHidden(on) } else { self } }
}
#endif
