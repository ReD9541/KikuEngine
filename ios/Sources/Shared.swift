import Foundation

/// Where the song now at `to` of `shown` goes in `all`, the whole playlist, which can hold songs a setting hides. All are entry ids.
public func placeIn(_ all: [String], _ shown: [String], _ to: Int) -> Int {
    let rest = all.filter { $0 != shown[to] }
    return to > 0 ? (rest.lastIndex(of: shown[to - 1]) ?? -1) + 1 : shown.count > 1 ? rest.firstIndex(of: shown[1]) ?? 0 : 0
}

/// Volume and stream settings as devices send them to each other. On its own so it can be tested.
enum Shared {
    /// A setting and when it was last changed, in milliseconds. 0 means never.
    struct Mark: Equatable { let value: NSNumber, at: Int }
    private static func number(_ v: Any?) -> Double? { guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }; return n.doubleValue }
    /// 0 to 100, or nil for anything that isn't a number.
    static func volume(_ v: Any?) -> Int? { number(v).map { Int(min(100, max(0, $0)).rounded()) } }
    private static func clean(_ name: String, _ v: Any?) -> NSNumber? {
        switch name {
        // 192 and 128 were choices in older versions, and may still be set.
        case "home": return number(v).flatMap { [0, 320, 256, 192, 160, 128, 96].contains($0) ? NSNumber(value: Int($0)) : nil }
        case "crossfade": return number(v).map { NSNumber(value: Int(min(12, max(0, $0)))) }
        default: guard let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return nil }; return n
        }
    }
    /// What to take over from another device: whatever was changed later there. With `ties`, also what differs without one being later.
    /// `theirs` holds a value and its time per setting. Times over a day ahead are junk.
    static func newer(_ mine: [String: Mark], _ theirs: [String: Any], now: Int, ties: Bool) -> [String: Mark] {
        var out: [String: Mark] = [:]
        for (name, m) in mine {
            guard let t = theirs[name] as? [Any], t.count > 1, let v = clean(name, t[0]), let time = number(t[1]), time >= 0, time <= Double(now + 86_400_000) else { continue }
            let at = Int(time); if at > m.at || ties && at == m.at && v != m.value { out[name] = Mark(value: v, at: at) }
        }
        return out
    }
}
/// `n` of a ranked list for one day: spread from top to bottom, and moved one place on the next day.
func daily<T>(_ l: [T], _ day: Int, _ n: Int) -> [T] { l.count <= n ? l : (0..<n).map { l[(day + $0 * l.count / n) % l.count] } }
