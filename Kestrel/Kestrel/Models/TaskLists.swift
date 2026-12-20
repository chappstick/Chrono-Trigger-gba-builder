import Foundation
import SwiftData
import KestrelCore

/// Which tasks belong in each view. Filtering happens in memory: a personal task list is small.
enum TaskLists {
    static func inbox(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.filter { !$0.isCompleted && !$0.isSomeday && $0.doOn == nil }
    }

    static func today(_ tasks: [TaskItem], now: Date, calendar: Calendar = .current) -> [TaskItem] {
        tasks
            .filter { !$0.isCompleted && !$0.isSomeday && $0.doOn.map { calendar.isDate($0, inSameDayAs: now) } == true }
            .sorted(by: planOrder)
    }

    /// Unfinished soft plans from earlier days: offered calmly, never flagged overdue.
    static func rollover(_ tasks: [TaskItem], now: Date, calendar: Calendar = .current) -> [TaskItem] {
        let startOfToday = calendar.startOfDay(for: now)
        return tasks
            .filter { !$0.isCompleted && !$0.isSomeday && ($0.doOn.map { $0 < startOfToday } ?? false) }
            .sorted(by: planOrder)
    }

    static func completedToday(_ tasks: [TaskItem], now: Date, calendar: Calendar = .current) -> [TaskItem] {
        tasks
            .filter { $0.completedAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    static func someday(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.filter { !$0.isCompleted && $0.isSomeday }
    }

    /// The next `days` days after today: tasks planned for each day, plus deadlines landing on it.
    static func upcoming(_ tasks: [TaskItem], now: Date, days: Int = 7, calendar: Calendar = .current) -> [(day: Date, tasks: [TaskItem])] {
        let today = calendar.startOfDay(for: now)
        let open = tasks.filter { !$0.isCompleted && !$0.isSomeday }
        return (1...days).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: today)!
            let planned = open.filter { $0.doOn.map { calendar.isDate($0, inSameDayAs: day) } ?? false }
            let due = open.filter { task in
                guard let deadline = task.deadline, calendar.isDate(deadline, inSameDayAs: day) else { return false }
                return !planned.contains { $0 === task }
            }
            return (day, (planned + due).sorted(by: planOrder))
        }
    }

    /// Timed tasks by time, then whole-day tasks by creation.
    static func planOrder(_ a: TaskItem, _ b: TaskItem) -> Bool {
        switch (a.doOnHasTime, b.doOnHasTime) {
        case (true, true): return (a.doOn ?? .distantFuture) < (b.doOn ?? .distantFuture)
        case (true, false): return true
        case (false, true): return false
        case (false, false): return a.createdAt < b.createdAt
        }
    }
}

@MainActor
enum TaskActions {
    /// Toggles completion. Completing a repeating task also creates its next occurrence.
    static func toggleComplete(_ task: TaskItem, in context: ModelContext, now: Date = .now, calendar: Calendar = .current) {
        if task.isCompleted {
            task.completedAt = nil
            return
        }
        task.completedAt = now
        guard let rule = task.recurrence else { return }

        let base = max(task.doOn ?? now, now)
        var nextStart = rule.nextOccurrence(after: base, inclusive: false, calendar: calendar)
        if task.doOnHasTime, let doOn = task.doOn {
            let time = calendar.dateComponents([.hour, .minute], from: doOn)
            nextStart = calendar.date(bySettingHour: time.hour ?? 9, minute: time.minute ?? 0, second: 0, of: nextStart) ?? nextStart
        }

        let next = TaskItem(title: task.title)
        next.notes = task.notes
        next.tags = task.tags
        next.estimateMinutes = task.estimateMinutes
        next.recurrence = rule
        next.doOn = nextStart
        next.doOnHasTime = task.doOnHasTime
        if let deadline = task.deadline, let doOn = task.doOn {
            next.deadline = deadline.addingTimeInterval(nextStart.timeIntervalSince(doOn))
        }
        next.area = task.area
        next.project = task.project
        context.insert(next)
    }

    static func plan(_ task: TaskItem, on start: Date, hasTime: Bool, calendar: Calendar = .current) {
        task.isSomeday = false
        task.doOn = hasTime ? start : calendar.startOfDay(for: start)
        task.doOnHasTime = hasTime
    }

    static func moveToSomeday(_ task: TaskItem) {
        task.isSomeday = true
        task.doOn = nil
        task.doOnHasTime = false
    }
}
