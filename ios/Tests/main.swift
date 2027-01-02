// Run with: sh ios/Tests/run.sh
import Foundation
var bad = 0
func check(_ what: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", what); if !ok { bad += 1 } }
check("not before its time", !Fade.starts(left: 6.05, over: 6))
check("on time", Fade.starts(left: 6, over: 6))
check("late still fades", Fade.starts(left: 2.5, over: 6))
check("at the very end the next song just follows", !Fade.starts(left: 0.9, over: 6))
check("loads ahead", Fade.prepares(left: 25, over: 6))
check("not too early", !Fade.prepares(left: 26, over: 6))
check("not at the very end", !Fade.prepares(left: 0.9, over: 6))
check("starts and ends exactly", abs(Fade.rise(0)) < 0.001 && abs(Fade.fall(0) - 1) < 0.001 && abs(Fade.rise(1) - 1) < 0.001 && abs(Fade.fall(1)) < 0.001)
check("never dips", (0...100).allSatisfy { let t = Double($0) / 100, a = Fade.rise(t), b = Fade.fall(t); return abs(a * a + b * b - 1) < 0.001 })
func json(_ s: String) -> [String: Any] { try! JSONSerialization.jsonObject(with: Data(s.utf8)) as! [String: Any] }
let mine = ["home": Shared.Mark(value: 0, at: 100), "crossfade": Shared.Mark(value: 6, at: 0), "level": Shared.Mark(value: true, at: 100)]
func newer(_ s: String, ties: Bool = false) -> [String: Shared.Mark] { Shared.newer(mine, json(s), now: 1000, ties: ties) }
check("volume stays within range", Shared.volume(-5) == 0 && Shared.volume(1e300) == 100 && Shared.volume(46.6) == 47)
check("volume ignores junk", Shared.volume(nil) == nil && Shared.volume("50") == nil && Shared.volume(json(#"{"v":true}"#)["v"]) == nil)
check("the last change wins", newer(#"{"home":[160,200],"level":[false,50]}"#) == ["home": .init(value: 160, at: 200)] && newer(#"{"home":[160,100]}"#).isEmpty)
check("qualities of older versions count too", [192, 128].allSatisfy { newer("{\"home\":[\($0),200]}") == ["home": .init(value: $0 as NSNumber, at: 200)] })
check("the device you control wins a tie", newer(#"{"crossfade":[2,0]}"#).isEmpty && newer(#"{"crossfade":[2,0],"level":[true,100]}"#, ties: true) == ["crossfade": .init(value: 2, at: 0)])
check("settings ignore junk", newer(#"{"home":[123,200],"level":[1,200],"crossfade":["6",200],"away":[96,200]}"#).isEmpty && newer(#"{"home":[160],"level":[],"crossfade":[4,9e18]}"#).isEmpty && newer(#"{"home":[160,-1],"level":[false,"200"]}"#).isEmpty)
check("crossfade stays within range", newer(#"{"crossfade":[99,200]}"#) == ["crossfade": .init(value: 12, at: 200)])
let whole = ["a", "hidden", "b", "c"]
check("a moved song lands next to what is shown around it", placeIn(whole, ["c", "a", "b"], 0) == 0 && placeIn(whole, ["a", "c", "b"], 1) == 1 && placeIn(whole, ["b", "c", "a"], 2) == 3 && placeIn(["hidden", "a", "b"], ["b", "a"], 0) == 1)
let ranks = Array(0..<24)
check("the mixes are others the next day", (0..<60).allSatisfy { Set(daily(ranks, $0, 4)).isDisjoint(with: daily(ranks, $0 + 1, 4)) })
check("everyone you play most gets a turn", Set((0..<6).flatMap { daily(ranks, $0, 4) }) == Set(ranks))
check("never the same one twice in a day", (5...24).allSatisfy { n in (0..<n).allSatisfy { Set(daily(Array(0..<n), 20_000 + $0, 4)).count == 4 } })
check("a short list still changes", (5...7).allSatisfy { Set(daily(Array(0..<$0), 10, 4)) != Set(daily(Array(0..<$0), 11, 4)) })
check("with four or fewer all are shown", daily([1, 2], 7, 4) == [1, 2] && daily([Int](), 7, 4).isEmpty)
if bad > 0 { fatalError("\(bad) failed") }

// Colours taken from a cover stay readable, whatever the cover: pale, black, one flat colour, grey, or pale above dark.
let shades = [RGB(1, 1, 1), RGB(0, 0, 0), RGB(1, 0, 0), RGB(0, 1, 0), RGB(0, 0, 1), RGB(1, 1, 0), RGB(0.5, 0.5, 0.5), RGB(0.62, 0.6, 0.58), RGB(0.45, 0.05, 0.02)]
for top in shades { for bottom in shades { for vivid in shades {
    let c = CoverColours(top: top, bottom: bottom, vivid: vivid), card = c.bottom.mix(c.ink, 0.08)
    precondition(c.ink.contrast(c.bottom) >= 5.9 && c.sub.contrast(card) >= 4.5 && c.accent.contrast(card) >= 4.5, "unreadable on \(bottom)")
    precondition((c.topLight ? RGB.black : .white).contrast(c.top) >= 5.9, "unreadable top \(top)")
} } }
let red = RGB(0.9, 0.1, 0.1), blue = RGB(0.1, 0.2, 0.9)
let most = CoverColours.strongest([RGB](repeating: red, count: 6) + [RGB](repeating: blue, count: 4) + [RGB](repeating: .black, count: 20))
precondition(most.r > most.b + 0.3, "red beside blue stays red")
precondition(CoverColours.strongest([.black, .white, RGB(0.5, 0.5, 0.5)]).chroma == 0, "a grey cover has no colour")
for edge in [RGB.black, .white, RGB(0.5, 0.5, 0.5)] {
    let c = CoverColours(top: edge, bottom: edge, vivid: most)
    precondition(c.top.chroma >= 0.1 && c.bottom.chroma >= 0.1 && c.bottom.r > c.bottom.b, "a plain edge takes the cover's colour \(edge) \(c.bottom)")
    precondition(CoverColours(top: edge, bottom: edge, vivid: .white).bottom.chroma == 0, "black and white covers stay so")
}
precondition(CoverColours(top: blue, bottom: blue, vivid: most).bottom.b > 0.3, "a coloured edge is kept")
print("cover colours ok")
