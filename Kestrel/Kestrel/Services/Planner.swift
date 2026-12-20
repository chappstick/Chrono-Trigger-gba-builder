import Foundation
import KestrelCore

/// Joins the calendar, the task list and the settings to feed the suggestion engine.
@MainActor
struct Planner {
    let settings: AppSettings
    let calendarService: CalendarService
    let tasks: [TaskItem]
    var calendar: Calendar = .current

    private var engine: SuggestionEngine { settings.engine(calendar: calendar) }
    private var defaultMinutes: Int { settings.rhythm.defaultTaskMinutes }

    private func horizon(from now: Date) -> DateInterval {
        let start = calendar.startOfDay(for: now)
        return DateInterval(start: start, end: calendar.date(byAdding: .day, value: engine.horizonDays + 1, to: start)!)
    }

    private func events(from now: Date) -> [DateInterval] {
        calendarService.busyIntervals(in: horizon(from: now))
    }

    private func openTasks(excluding excluded: TaskItem?) -> [TaskItem] {
        tasks.filter { !$0.isCompleted && $0 !== excluded }
    }

    private func scheduledTasks(excluding excluded: TaskItem?) -> [DateInterval] {
        openTasks(excluding: excluded).compactMap { $0.scheduledInterval(defaultMinutes: defaultMinutes) }
    }

    private func plannedMinutesByDay(excluding excluded: TaskItem?) -> [Date: Int] {
        var result: [Date: Int] = [:]
        for task in openTasks(excluding: excluded) where !task.isSomeday {
            guard let doOn = task.doOn else { continue }
            result[calendar.startOfDay(for: doOn), default: 0] += task.plannedMinutes(default: defaultMinutes)
        }
        return result
    }

    func suggestions(title: String, tags: [String], estimateMinutes: Int?, excluding: TaskItem? = nil, now: Date = .now) -> [SlotSuggestion] {
        engine.suggestions(
            title: title, tags: tags, estimateMinutes: estimateMinutes, now: now,
            events: events(from: now),
            scheduledTasks: scheduledTasks(excluding: excluding),
            plannedMinutesByDay: plannedMinutesByDay(excluding: excluding))
    }

    func suggestions(for task: TaskItem, now: Date = .now) -> [SlotSuggestion] {
        suggestions(title: task.title, tags: task.tags, estimateMinutes: task.estimateMinutes, excluding: task, now: now)
    }

    /// One-tap bump: the next matching free slot after now (or after the task's current slot, whichever is later).
    func bump(_ task: TaskItem, now: Date = .now) -> DateInterval? {
        let after = max(now, task.doOnHasTime ? (task.doOn ?? now).addingTimeInterval(60) : now)
        return engine.nextFreeSlot(
            title: task.title, tags: task.tags, estimateMinutes: task.estimateMinutes, after: after,
            events: events(from: now), scheduledTasks: scheduledTasks(excluding: task))
    }

    func capacity(on day: Date, now: Date = .now) -> CapacitySummary {
        let planned = tasks
            .filter { !$0.isCompleted && !$0.isSomeday && ($0.doOn.map { calendar.isDate($0, inSameDayAs: day) } ?? false) }
            .reduce(0) { $0 + $1.plannedMinutes(default: defaultMinutes) }
        return engine.capacity(on: day, events: events(from: min(day, now)), plannedMinutes: planned, now: now)
    }
}
