import Foundation

/// How one song fades into the next. In a file of its own so it can be tested.
/// Everything is in seconds. `left` is what remains of the song and `over` is how long the fade is.
public enum Fade {
    /// Time to load the next song. Well ahead, since a big file over the network can take a while to start.
    public static func prepares(left: Double, over: Double) -> Bool { left > shortest && left < over + 20 }
    /// Whether the next song may start now. With less than a second left a fade is pointless, so it simply follows.
    public static func starts(left: Double, over: Double) -> Bool { left >= shortest && left <= over }
    private static let shortest = 1.0
    /// How loud the new and the old song are, `t` from 0 to 1 through the fade. Curved, so the music doesn't dip in the middle.
    public static func rise(_ t: Double) -> Double { sin(t * .pi / 2) }
    public static func fall(_ t: Double) -> Double { cos(t * .pi / 2) }
}
