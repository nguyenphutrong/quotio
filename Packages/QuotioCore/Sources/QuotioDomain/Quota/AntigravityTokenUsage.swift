import Foundation

/// Token counts from locally saved generation records, not account-level quota or billing.
public struct AntigravityTokenCounts: Equatable, Sendable {
    public var input: Int64 = 0
    public var output: Int64 = 0
    public var cacheRead: Int64 = 0
    public var cacheWrite: Int64 = 0

    public init(input: Int64 = 0, output: Int64 = 0, cacheRead: Int64 = 0, cacheWrite: Int64 = 0) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheWrite = cacheWrite
    }

    public var total: Int64 {
        input + output + cacheRead + cacheWrite
    }

    public static func + (lhs: Self, rhs: Self) -> Self {
        Self(
            input: lhs.input + rhs.input, output: lhs.output + rhs.output,
            cacheRead: lhs.cacheRead + rhs.cacheRead, cacheWrite: lhs.cacheWrite + rhs.cacheWrite
        )
    }
}

public struct AntigravityTokenUsageReport: Equatable, Sendable {
    public enum Coverage: Equatable, Sendable {
        case available
        case partial
        case unavailable
    }

    public struct Day: Identifiable, Equatable, Sendable {
        public let date: Date
        public let counts: AntigravityTokenCounts
        public var id: Date { date }

        public init(date: Date, counts: AntigravityTokenCounts) {
            self.date = date
            self.counts = counts
        }
    }

    public let days: [Day]
    public let coverage: Coverage
    public let asOf: Date
    public let timeZoneIdentifier: String

    public init(days: [Day], coverage: Coverage, asOf: Date, calendar: Calendar) {
        self.days = days.sorted { $0.date < $1.date }
        self.coverage = coverage
        self.asOf = asOf
        timeZoneIdentifier = calendar.timeZone.identifier
    }

    public var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .gmt
        return value
    }

    public var total: AntigravityTokenCounts {
        days.reduce(AntigravityTokenCounts()) { $0 + $1.counts }
    }

    public var peakDaily: Int64 { days.map(\.counts.total).max() ?? 0 }

    public func counts(on date: Date) -> AntigravityTokenCounts {
        days.first { calendar.isDate($0.date, inSameDayAs: date) }?.counts ?? .init()
    }

    public func counts(lastDays: Int, relativeTo now: Date) -> AntigravityTokenCounts {
        guard lastDays > 0, let first = calendar.date(byAdding: .day, value: 1 - lastDays, to: calendar.startOfDay(for: now)) else {
            return .init()
        }
        let last = calendar.startOfDay(for: now)
        return days.filter { $0.date >= first && $0.date <= last }
            .reduce(AntigravityTokenCounts()) { $0 + $1.counts }
    }

    public func currentStreak(relativeTo now: Date) -> Int {
        let active = Set(days.filter { $0.counts.total > 0 }.map(\.date))
        var date = calendar.startOfDay(for: now)
        if !active.contains(date), let yesterday = calendar.date(byAdding: .day, value: -1, to: date) {
            date = yesterday
        }
        var streak = 0
        while active.contains(date) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: date) else { break }
            date = previous
        }
        return streak
    }

    public var longestStreak: Int {
        var best = 0
        var streak = 0
        var previous: Date?
        for day in days where day.counts.total > 0 {
            if previous.flatMap({ calendar.date(byAdding: .day, value: 1, to: $0) }) == day.date {
                streak += 1
            } else {
                streak = 1
            }
            best = max(best, streak)
            previous = day.date
        }
        return best
    }
}
