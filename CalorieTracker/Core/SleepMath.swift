import Foundation

enum SleepMath {
    /// Hours asleep per day. An iPhone, a Watch and other apps can all record the same night,
    /// so overlapping stretches are merged before adding up. Sleep ending after 6 pm counts
    /// towards the next morning.
    static func hoursByDay(_ intervals: [DateInterval], calendar: Calendar = .current) -> [Date: Double] {
        var merged: [DateInterval] = []
        for next in intervals.sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, next.start <= last.end {
                merged[merged.count - 1].end = max(last.end, next.end)
            } else {
                merged.append(next)
            }
        }
        return merged.reduce(into: [:]) { days, stretch in
            let day = calendar.startOfDay(for: stretch.end.addingTimeInterval(6 * 3600))
            days[day, default: 0] += stretch.duration / 3600
        }
    }
}
