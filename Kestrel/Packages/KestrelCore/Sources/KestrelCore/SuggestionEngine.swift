import Foundation

public struct SlotSuggestion: Identifiable, Equatable, Sendable {
    public enum Reason: String, Sendable {
        /// The earliest gap that fits, usually today.
        case nextOpenGap
        /// The first opening on a later day.
        case firstSlotNextDay
        /// The day with the most unplanned time.
        case lightestDay
    }

    public var interval: DateInterval
    public var reason: Reason
    public var id: Date { interval.start }

    public init(interval: DateInterval, reason: Reason) {
        self.interval = interval
        self.reason = reason
    }
}

public struct CapacitySummary: Equatable, Sendable {
    public var plannedMinutes: Int
    public var freeMinutes: Int

    public init(plannedMinutes: Int, freeMinutes: Int) {
        self.plannedMinutes = plannedMinutes
        self.freeMinutes = freeMinutes
    }

    public var isOverCapacity: Bool { plannedMinutes > freeMinutes }
    public var remainingMinutes: Int { freeMinutes - plannedMinutes }
    public var fraction: Double {
        guard freeMinutes > 0 else { return plannedMinutes > 0 ? 1 : 0 }
        return Double(plannedMinutes) / Double(freeMinutes)
    }
}

/// Picks time slots for a task from open calendar gaps, the task's context,
/// the user's rhythm, and how full each day already is. Pure and local.
public struct SuggestionEngine: Sendable {
    public var calendar: Calendar
    public var rhythm: RhythmPresets
    public var horizonDays = 7
    public var granularityMinutes = 15

    public init(calendar: Calendar = .current, rhythm: RhythmPresets = RhythmPresets()) {
        self.calendar = calendar
        self.rhythm = rhythm
    }

    struct Candidate {
        var day: Date
        var slot: DateInterval
        var remainingMinutes: Int
    }

    /// Up to three ranked slots: the next open gap, the first slot on a later day,
    /// and the lightest remaining day.
    ///
    /// - Parameters:
    ///   - events: Calendar events. They block slots and reduce capacity.
    ///   - scheduledTasks: Tasks already given a time. They block slots; their
    ///     minutes should already be in `plannedMinutesByDay`.
    ///   - plannedMinutesByDay: Planned task minutes keyed by start of day.
    public func suggestions(
        title: String,
        tags: [String],
        estimateMinutes: Int?,
        now: Date,
        events: [DateInterval],
        scheduledTasks: [DateInterval] = [],
        plannedMinutesByDay: [Date: Int] = [:],
        limit: Int = 3
    ) -> [SlotSuggestion] {
        let duration = estimateMinutes ?? rhythm.defaultTaskMinutes
        let context = TaskContext.classify(title: title, tags: tags)
        let busy = events + scheduledTasks
        let today = calendar.startOfDay(for: now)

        var candidates: [Candidate] = []
        for offset in 0..<horizonDays {
            let day = calendar.date(byAdding: .day, value: offset, to: today)!
            let capacity = capacity(on: day, events: events, plannedMinutes: plannedMinutesByDay[day] ?? 0, now: now)
            // Capacity protection: a full day gets no more suggestions.
            guard capacity.remainingMinutes >= duration else { continue }
            let windows = rhythm.windows(for: context, on: day, calendar: calendar)
            guard let slot = firstSlot(in: windows, durationMinutes: duration, busy: busy, notBefore: now) else { continue }
            candidates.append(Candidate(day: day, slot: slot, remainingMinutes: capacity.remainingMinutes))
        }
        guard let first = candidates.first else { return [] }

        var picks = [SlotSuggestion(interval: first.slot, reason: .nextOpenGap)]
        if let second = candidates.first(where: { $0.day > first.day }) {
            picks.append(SlotSuggestion(interval: second.slot, reason: .firstSlotNextDay))
        }
        let usedDays = Set(picks.map { calendar.startOfDay(for: $0.interval.start) })
        if let lightest = candidates
            .filter({ !usedDays.contains($0.day) })
            .max(by: { $0.remainingMinutes < $1.remainingMinutes }) {
            picks.append(SlotSuggestion(interval: lightest.slot, reason: .lightestDay))
        }
        return Array(picks.prefix(limit))
    }

    /// "Bump to next free slot": the first fitting gap after `after`, ignoring capacity.
    public func nextFreeSlot(
        title: String,
        tags: [String],
        estimateMinutes: Int?,
        after: Date,
        events: [DateInterval],
        scheduledTasks: [DateInterval] = []
    ) -> DateInterval? {
        let duration = estimateMinutes ?? rhythm.defaultTaskMinutes
        let context = TaskContext.classify(title: title, tags: tags)
        let busy = events + scheduledTasks
        let firstDay = calendar.startOfDay(for: after)
        for offset in 0..<horizonDays {
            let day = calendar.date(byAdding: .day, value: offset, to: firstDay)!
            let windows = rhythm.windows(for: context, on: day, calendar: calendar)
            if let slot = firstSlot(in: windows, durationMinutes: duration, busy: busy, notBefore: after) {
                return slot
            }
        }
        return nil
    }

    /// Planned minutes against free minutes for a day. For today, only time from `now` on counts.
    public func capacity(on day: Date, events: [DateInterval], plannedMinutes: Int, now: Date) -> CapacitySummary {
        var free: TimeInterval = 0
        for window in rhythm.capacityWindows(on: day, calendar: calendar) {
            let start = max(window.start, now)
            guard start < window.end else { continue }
            for gap in Self.freeGaps(in: DateInterval(start: start, end: window.end), busy: events, buffer: 0) {
                free += gap.duration
            }
        }
        return CapacitySummary(plannedMinutes: plannedMinutes, freeMinutes: Int(free / 60))
    }

    /// The first slot that fits, trying windows in order of preference.
    public func firstSlot(in windows: [DateInterval], durationMinutes: Int, busy: [DateInterval], notBefore: Date) -> DateInterval? {
        let length = TimeInterval(durationMinutes * 60)
        let buffer = TimeInterval(rhythm.bufferMinutes * 60)
        for window in windows {
            for gap in Self.freeGaps(in: window, busy: busy, buffer: buffer) {
                let start = roundUp(max(gap.start, notBefore))
                if start.addingTimeInterval(length) <= gap.end {
                    return DateInterval(start: start, duration: length)
                }
            }
        }
        return nil
    }

    func roundUp(_ date: Date) -> Date {
        let dayStart = calendar.startOfDay(for: date)
        let step = TimeInterval(granularityMinutes * 60)
        let offset = date.timeIntervalSince(dayStart)
        return dayStart.addingTimeInterval((offset / step).rounded(.up) * step)
    }

    /// The open stretches of `window` once each busy block (padded by `buffer`) is removed.
    public static func freeGaps(in window: DateInterval, busy: [DateInterval], buffer: TimeInterval) -> [DateInterval] {
        let blocks = busy
            .map { DateInterval(start: $0.start.addingTimeInterval(-buffer), end: $0.end.addingTimeInterval(buffer)) }
            .filter { $0.end > window.start && $0.start < window.end }
            .sorted { $0.start < $1.start }
        var gaps: [DateInterval] = []
        var cursor = window.start
        for block in blocks {
            if block.start > cursor {
                gaps.append(DateInterval(start: cursor, end: min(block.start, window.end)))
            }
            cursor = max(cursor, block.end)
            if cursor >= window.end { break }
        }
        if cursor < window.end {
            gaps.append(DateInterval(start: cursor, end: window.end))
        }
        return gaps
    }
}
