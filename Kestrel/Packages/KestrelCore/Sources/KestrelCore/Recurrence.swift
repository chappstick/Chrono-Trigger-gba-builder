import Foundation

public enum Recurrence: Codable, Hashable, Sendable {
    case daily
    case weekdays
    /// 1 = Sunday … 7 = Saturday.
    case weekly(weekday: Int)
    case everyNDays(Int)
    case monthly(day: Int)

    /// The next day this repeats on, as a start of day.
    /// - Parameter inclusive: whether `date`'s own day counts.
    public func nextOccurrence(after date: Date, inclusive: Bool = false, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date)
        var candidate = inclusive ? start : calendar.date(byAdding: .day, value: 1, to: start)!
        func advance() { candidate = calendar.date(byAdding: .day, value: 1, to: candidate)! }

        switch self {
        case .daily:
            return candidate
        case .everyNDays(let n):
            return inclusive ? start : calendar.date(byAdding: .day, value: max(1, n), to: start)!
        case .weekdays:
            while [1, 7].contains(calendar.component(.weekday, from: candidate)) { advance() }
            return candidate
        case .weekly(let weekday):
            for _ in 0..<7 where calendar.component(.weekday, from: candidate) != weekday { advance() }
            return candidate
        case .monthly(let day):
            for _ in 0..<62 {
                let daysInMonth = calendar.range(of: .day, in: .month, for: candidate)?.count ?? 28
                if calendar.component(.day, from: candidate) == min(day, daysInMonth) { return candidate }
                advance()
            }
            return candidate
        }
    }

    public func label(calendar: Calendar = .current) -> String {
        switch self {
        case .daily:
            return "Every day"
        case .weekdays:
            return "Every weekday"
        case .weekly(let weekday):
            return "Every \(calendar.weekdaySymbols[(weekday - 1 + 7) % 7])"
        case .everyNDays(let n):
            if n == 1 { return "Every day" }
            if n % 7 == 0 { return n == 7 ? "Every week" : "Every \(n / 7) weeks" }
            return "Every \(n) days"
        case .monthly(let day):
            return "Every month on the \(Self.ordinal(day))"
        }
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 10, n % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }
}
