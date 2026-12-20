import Foundation

/// A wall-clock time of day, independent of any date.
public struct HourMinute: Codable, Hashable, Comparable, Sendable {
    public var hour: Int
    public var minute: Int

    public init(_ hour: Int, _ minute: Int = 0) {
        self.hour = hour
        self.minute = minute
    }

    public var minutesSinceMidnight: Int { hour * 60 + minute }

    public static func < (lhs: HourMinute, rhs: HourMinute) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }

    public func date(on day: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .minute, value: minutesSinceMidnight, to: calendar.startOfDay(for: day))!
    }
}

/// What kind of time a task wants, inferred from its words and tags.
public enum TaskContext: String, Codable, Sendable {
    /// Calls, appointments, errands: weekday business hours.
    case errand
    /// Drafting, analysis, writing: the morning focus window.
    case deepWork
    /// Explicitly tagged #work: work hours.
    case work
    /// Home, groceries, chores: evenings and weekends.
    case personal
    /// No signal: work hours first, then personal time.
    case general

    static let errandWords: Set<String> = [
        "call", "phone", "ring", "bank", "dentist", "doctor", "appointment", "appt",
        "pharmacy", "post", "dmv", "book", "schedule", "pickup", "return", "insurance",
    ]
    static let deepWorkWords: Set<String> = [
        "draft", "analyze", "analyse", "write", "design", "research", "plan",
        "review", "outline", "prototype", "study", "spec",
    ]
    static let personalWords: Set<String> = [
        "groceries", "grocery", "laundry", "clean", "cook", "gym", "workout",
        "garden", "dishes", "vacuum", "chores", "shopping",
    ]

    public static func classify(title: String, tags: [String]) -> TaskContext {
        let tagSet = Set(tags.map { $0.lowercased() })
        if tagSet.contains("deepwork") || tagSet.contains("focus") { return .deepWork }
        if tagSet.contains("home") || tagSet.contains("personal") { return .personal }
        let words = Set(title.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        if !words.isDisjoint(with: errandWords) { return .errand }
        if !words.isDisjoint(with: deepWorkWords) { return .deepWork }
        if !words.isDisjoint(with: personalWords) { return .personal }
        if tagSet.contains("work") { return .work }
        return .general
    }
}

/// Boundaries the user sets once so suggestions never land somewhere silly.
public struct RhythmPresets: Codable, Equatable, Sendable {
    public var workStart = HourMinute(9)
    public var workEnd = HourMinute(17)
    public var deepWorkStart = HourMinute(9)
    public var deepWorkEnd = HourMinute(11, 30)
    public var personalStart = HourMinute(17, 30)
    public var personalEnd = HourMinute(21, 30)
    public var weekendStart = HourMinute(10)
    /// Calendar weekday numbers (1 = Sunday … 7 = Saturday).
    public var workDays: Set<Int> = [2, 3, 4, 5, 6]
    /// Breathing room kept around calendar events.
    public var bufferMinutes = 10
    /// Assumed length of a task with no estimate.
    public var defaultTaskMinutes = 30

    public init() {}

    public func isWorkDay(_ day: Date, calendar: Calendar) -> Bool {
        workDays.contains(calendar.component(.weekday, from: day))
    }

    private func window(_ start: HourMinute, _ end: HourMinute, on day: Date, calendar: Calendar) -> DateInterval? {
        guard start < end else { return nil }
        return DateInterval(start: start.date(on: day, calendar: calendar), end: end.date(on: day, calendar: calendar))
    }

    public func workWindow(on day: Date, calendar: Calendar) -> DateInterval? {
        isWorkDay(day, calendar: calendar) ? window(workStart, workEnd, on: day, calendar: calendar) : nil
    }

    public func deepWorkWindow(on day: Date, calendar: Calendar) -> DateInterval? {
        isWorkDay(day, calendar: calendar) ? window(deepWorkStart, deepWorkEnd, on: day, calendar: calendar) : nil
    }

    public func personalWindow(on day: Date, calendar: Calendar) -> DateInterval? {
        isWorkDay(day, calendar: calendar)
            ? window(personalStart, personalEnd, on: day, calendar: calendar)
            : window(weekendStart, personalEnd, on: day, calendar: calendar)
    }

    /// The hours that count toward a day's capacity bar.
    public func capacityWindows(on day: Date, calendar: Calendar) -> [DateInterval] {
        let w = isWorkDay(day, calendar: calendar)
            ? workWindow(on: day, calendar: calendar)
            : personalWindow(on: day, calendar: calendar)
        return w.map { [$0] } ?? []
    }

    /// Windows a task of this context may be placed in, most preferred first.
    public func windows(for context: TaskContext, on day: Date, calendar: Calendar) -> [DateInterval] {
        let candidates: [DateInterval?]
        switch context {
        case .errand, .work:
            candidates = [workWindow(on: day, calendar: calendar)]
        case .deepWork:
            candidates = [deepWorkWindow(on: day, calendar: calendar), workWindow(on: day, calendar: calendar)]
        case .personal:
            candidates = [personalWindow(on: day, calendar: calendar)]
        case .general:
            candidates = [workWindow(on: day, calendar: calendar), personalWindow(on: day, calendar: calendar)]
        }
        return candidates.compactMap { $0 }
    }
}
