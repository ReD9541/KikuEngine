// Run with: sh ios/Tests/run.sh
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
if bad > 0 { fatalError("\(bad) failed") }
