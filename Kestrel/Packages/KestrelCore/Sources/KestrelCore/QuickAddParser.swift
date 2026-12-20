import Foundation

/// The result of parsing one line of quick-add text.
public struct ParsedTask: Equatable, Sendable {
    public var title = ""
    public var tags: [String] = []
    public var estimateMinutes: Int?
    /// A day that was typed ("tomorrow", "next tue", "dec 4"), as a start of day.
    public var day: Date?
    /// A time that was typed ("3pm", "15:30").
    public var time: HourMinute?
    /// A hard deadline ("due fri").
    public var deadline: Date?
    public var recurrence: Recurrence?
    public var isSomeday = false

    public init() {}

    /// True when the text itself pins a Do On, so suggestions should hide.
    public var hasExplicitSchedule: Bool { day != nil || time != nil }

    /// The Do On the text asks for, if any.
    public func scheduledStart(now: Date, calendar: Calendar) -> (start: Date, hasTime: Bool)? {
        switch (day, time) {
        case let (day?, time?):
            return (time.date(on: day, calendar: calendar), true)
        case let (day?, nil):
            return (calendar.startOfDay(for: day), false)
        case let (nil, time?):
            var start = time.date(on: now, calendar: calendar)
            if start < now { start = calendar.date(byAdding: .day, value: 1, to: start)! }
            return (start, true)
        case (nil, nil):
            return nil
        }
    }
}

/// Plain-English quick capture: "Draft Q1 budget ~45m #work every 1st".
///
/// Understood: `#tag`, `~45m` / `~1.5h` / `~1h30m`, `someday`,
/// `today`, `tonight`, `tomorrow`, weekday names, `next tue`, `next week`,
/// `in 3 days`, `dec 4`, `12/4`, `3pm`, `3:30 pm`, `15:00`, `noon`,
/// `at …`, `on …`, `due …` (hard deadline), and `every day|weekday|week|month|monday|1st|3 days|other day`.
/// Everything else stays in the title.
public struct QuickAddParser: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func parse(_ input: String, now: Date = Date()) -> ParsedTask {
        var result = ParsedTask()
        let tokens = input.split(whereSeparator: \.isWhitespace).map(String.init)
        let words = tokens.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        var titleWords: [String] = []
        var i = 0

        while i < tokens.count {
            let token = tokens[i]
            let word = words[i]

            if token.count > 1, token.hasPrefix("#") {
                let tag = String(token.dropFirst()).trimmingCharacters(in: .punctuationCharacters)
                if !tag.isEmpty, !result.tags.contains(tag) { result.tags.append(tag) }
                i += 1; continue
            }
            if token.hasPrefix("~"), let minutes = Self.parseDuration(String(token.dropFirst())) {
                result.estimateMinutes = minutes
                i += 1; continue
            }
            if word == "someday" {
                result.isSomeday = true
                i += 1; continue
            }
            if word == "every", let match = parseRecurrence(words, at: i + 1, now: now) {
                result.recurrence = match.rule
                i += 1 + match.used; continue
            }
            if word == "due", let match = parseDay(words, at: i + 1, now: now) {
                var deadline = match.day
                var used = match.used
                if let time = parseTime(words, at: i + 1 + used) {
                    deadline = time.time.date(on: deadline, calendar: calendar)
                    used += time.used
                }
                result.deadline = deadline
                i += 1 + used; continue
            }
            if word == "on", result.day == nil, let match = parseDay(words, at: i + 1, now: now) {
                result.day = match.day
                if result.time == nil { result.time = match.impliedTime }
                i += 1 + match.used; continue
            }
            if word == "at", result.time == nil, let match = parseTime(words, at: i + 1) {
                result.time = match.time
                i += 1 + match.used; continue
            }
            if result.day == nil, let match = parseDay(words, at: i, now: now) {
                result.day = match.day
                if result.time == nil { result.time = match.impliedTime }
                i += match.used; continue
            }
            if result.time == nil, let match = parseTime(words, at: i) {
                result.time = match.time
                i += match.used; continue
            }
            titleWords.append(token)
            i += 1
        }

        if let rule = result.recurrence, result.day == nil {
            var day = rule.nextOccurrence(after: now, inclusive: true, calendar: calendar)
            if let time = result.time, time.date(on: day, calendar: calendar) < now {
                day = rule.nextOccurrence(after: day, inclusive: false, calendar: calendar)
            }
            result.day = day
        }

        result.title = titleWords.joined(separator: " ")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",;-")))
        return result
    }

    // MARK: - Durations

    /// "45m", "45min", "1h", "1.5h", "1h30m", "1h30", "2hrs", "90" → minutes.
    public static func parseDuration(_ raw: String) -> Int? {
        var s = raw.lowercased()
        if let n = Int(s) { return n > 0 ? n : nil }
        for (long, short) in [("hours", "h"), ("hour", "h"), ("hrs", "h"), ("hr", "h"),
                              ("minutes", "m"), ("minute", "m"), ("mins", "m"), ("min", "m")] {
            s = s.replacingOccurrences(of: long, with: short)
        }
        var total = 0.0
        var number = ""
        var sawUnit = false
        for ch in s {
            if ch.isNumber || ch == "." {
                number.append(ch)
            } else if ch == "h" || ch == "m" {
                guard let value = Double(number) else { return nil }
                total += ch == "h" ? value * 60 : value
                number = ""
                sawUnit = true
            } else {
                return nil
            }
        }
        if !number.isEmpty {
            guard sawUnit, let value = Double(number) else { return nil }
            total += value
        }
        let minutes = Int(total.rounded())
        return minutes > 0 ? minutes : nil
    }

    // MARK: - Times

    func parseTime(_ words: [String], at i: Int) -> (time: HourMinute, used: Int)? {
        guard i < words.count else { return nil }
        let w = words[i]
        if w == "noon" { return (HourMinute(12), 1) }
        if let t = Self.parseClock(w) { return (t, 1) }
        if i + 1 < words.count, ["am", "pm", "a.m", "p.m"].contains(words[i + 1]),
           let t = Self.parseClock(w + words[i + 1]) {
            return (t, 2)
        }
        return nil
    }

    /// "3pm", "3:30pm", "11a", "15:00". A bare number is not a time.
    static func parseClock(_ raw: String) -> HourMinute? {
        var s = raw.replacingOccurrences(of: ".", with: "")
        var meridiem: Character?
        for suffix in ["am", "pm", "a", "p"] where s.count > suffix.count && s.hasSuffix(suffix) {
            meridiem = suffix.first
            s.removeLast(suffix.count)
            break
        }
        let parts = s.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let first = parts.first, first.allSatisfy(\.isNumber), let h = Int(first) else { return nil }
        var minute = 0
        if parts.count == 2 {
            guard parts[1].count == 2, parts[1].allSatisfy(\.isNumber), let m = Int(parts[1]), m < 60 else { return nil }
            minute = m
        }
        if let meridiem {
            guard (1...12).contains(h) else { return nil }
            return HourMinute(h % 12 + (meridiem == "p" ? 12 : 0), minute)
        }
        guard parts.count == 2, (0..<24).contains(h) else { return nil }
        return HourMinute(h, minute)
    }

    // MARK: - Days

    static let weekdays: [String: Int] = [
        "sunday": 1,
        "monday": 2, "mon": 2,
        "tuesday": 3, "tue": 3, "tues": 3,
        "wednesday": 4, "wed": 4,
        "thursday": 5, "thu": 5, "thur": 5, "thurs": 5,
        "friday": 6, "fri": 6,
        "saturday": 7, "sat": 7,
    ]

    static let months: [String: Int] = [
        "jan": 1, "january": 1, "feb": 2, "february": 2, "mar": 3, "march": 3,
        "apr": 4, "april": 4, "may": 5, "jun": 6, "june": 6, "jul": 7, "july": 7,
        "aug": 8, "august": 8, "sep": 9, "sept": 9, "september": 9,
        "oct": 10, "october": 10, "nov": 11, "november": 11, "dec": 12, "december": 12,
    ]

    /// "4", "4th", "1st" → 4, 1.
    static func dayNumber(_ w: String) -> Int? {
        var s = w
        for suffix in ["st", "nd", "rd", "th"] where s.hasSuffix(suffix) {
            s.removeLast(2)
            break
        }
        guard let n = Int(s), (1...31).contains(n) else { return nil }
        return n
    }

    func parseDay(_ words: [String], at i: Int, now: Date) -> (day: Date, used: Int, impliedTime: HourMinute?)? {
        guard i < words.count else { return nil }
        let today = calendar.startOfDay(for: now)
        func plus(_ value: Int, _ unit: Calendar.Component) -> Date {
            calendar.date(byAdding: unit, value: value, to: today)!
        }

        switch words[i] {
        case "today":
            return (today, 1, nil)
        case "tonight":
            return (today, 1, HourMinute(19))
        case "tomorrow", "tmrw", "tmr":
            return (plus(1, .day), 1, nil)
        case "next":
            guard i + 1 < words.count else { return nil }
            let next = words[i + 1]
            if let weekday = Self.weekdays[next] {
                return (nextWeekday(weekday, from: today, includingToday: false), 2, nil)
            }
            if next == "week" {
                return (nextWeekday(2, from: today, includingToday: false), 2, nil)
            }
            if next == "month" {
                let comps = calendar.dateComponents([.year, .month], from: plus(1, .month))
                return (calendar.date(from: comps)!, 2, nil)
            }
            return nil
        case "in":
            guard i + 2 < words.count else { return nil }
            let qty = Int(words[i + 1]) ?? (["a", "an"].contains(words[i + 1]) ? 1 : nil)
            guard let qty, qty > 0 else { return nil }
            switch words[i + 2] {
            case "day", "days": return (plus(qty, .day), 3, nil)
            case "week", "weeks": return (plus(qty * 7, .day), 3, nil)
            case "month", "months": return (plus(qty, .month), 3, nil)
            default: return nil
            }
        default:
            let w = words[i]
            if let weekday = Self.weekdays[w] {
                return (nextWeekday(weekday, from: today, includingToday: true), 1, nil)
            }
            if let month = Self.months[w], i + 1 < words.count, let day = Self.dayNumber(words[i + 1]),
               let date = upcomingDate(month: month, day: day, today: today) {
                return (date, 2, nil)
            }
            let slash = w.split(separator: "/")
            if slash.count == 2, let month = Int(slash[0]), let day = Int(slash[1]), (1...12).contains(month),
               let date = upcomingDate(month: month, day: day, today: today) {
                return (date, 1, nil)
            }
            return nil
        }
    }

    func nextWeekday(_ weekday: Int, from today: Date, includingToday: Bool) -> Date {
        var day = includingToday ? today : calendar.date(byAdding: .day, value: 1, to: today)!
        while calendar.component(.weekday, from: day) != weekday {
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return day
    }

    /// The next `month`/`day` on or after today, rolling into next year if needed.
    func upcomingDate(month: Int, day: Int, today: Date) -> Date? {
        let year = calendar.component(.year, from: today)
        for y in [year, year + 1] {
            var comps = DateComponents(year: y, month: month, day: day)
            comps.calendar = calendar
            guard comps.isValidDate, let date = calendar.date(from: comps) else { continue }
            if date >= today { return date }
        }
        return nil
    }

    // MARK: - Recurrence

    func parseRecurrence(_ words: [String], at i: Int, now: Date) -> (rule: Recurrence, used: Int)? {
        guard i < words.count else { return nil }
        let w = words[i]
        switch w {
        case "day":
            return (.daily, 1)
        case "weekday", "weekdays":
            return (.weekdays, 1)
        case "week":
            return (.weekly(weekday: calendar.component(.weekday, from: now)), 1)
        case "month":
            return (.monthly(day: calendar.component(.day, from: now)), 1)
        case "other":
            guard i + 1 < words.count else { return nil }
            if words[i + 1] == "day" { return (.everyNDays(2), 2) }
            if words[i + 1] == "week" { return (.everyNDays(14), 2) }
            return nil
        default:
            if let weekday = Self.weekdays[w] { return (.weekly(weekday: weekday), 1) }
            if Int(w) == nil, let day = Self.dayNumber(w) { return (.monthly(day: day), 1) }
            if let n = Int(w), n > 0, i + 1 < words.count {
                switch words[i + 1] {
                case "day", "days": return (.everyNDays(n), 2)
                case "week", "weeks": return (.everyNDays(n * 7), 2)
                case "month", "months":
                    return n == 1 ? (.monthly(day: calendar.component(.day, from: now)), 2) : nil
                default: return nil
                }
            }
            return nil
        }
    }
}
