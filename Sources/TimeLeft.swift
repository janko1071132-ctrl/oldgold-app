import Foundation

/// Guesses when an installation will be done: first from the size and the usual speed, then more and more from how it goes.
struct TimeLeft {
    private let bytes: Double, expected: TimeInterval
    private var start: (time: Date, done: Double)?

    /// `speed` is in bytes per second.
    init(bytes: Int, speed: Double) {
        self.bytes = Double(bytes)
        expected = Double(bytes) / speed
    }

    /// `done` goes from 0 to 1.
    mutating func finish(done: Double, now: Date = Date()) -> Date {
        if start == nil { start = (now, done) }
        return now.addingTimeInterval(whole(done, now) * (1 - done))
    }

    /// The speed of a finished installation, for guessing the next one. Small applications say nothing about large ones.
    func speed(now: Date = Date()) -> Double? { bytes < 100_000_000 ? nil : bytes / max(whole(1, now), 1) }

    private func whole(_ done: Double, _ now: Date) -> TimeInterval {
        guard let start = start else { return expected }
        let guess = 0.25 // counts as much as a quarter of the work, so what really happens soon outweighs it
        return (now.timeIntervalSince(start.time) + guess * expected) / (done - start.done + guess)
    }

    static func text(_ seconds: TimeInterval) -> String {
        if seconds < 5 { return "a few seconds left" }
        if seconds < 57.5 { return "about \(Int((seconds / 5).rounded()) * 5) sec left" }
        return "about \(max(Int((seconds / 60).rounded()), 1)) min left"
    }
}
