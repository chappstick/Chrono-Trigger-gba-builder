import Foundation
import SwiftData
import KestrelCore

/// An ongoing responsibility with no end, like Health or Finances.
@Model
final class Area {
    var name: String
    var symbol: String
    var createdAt: Date
    @Relationship(deleteRule: .nullify, inverse: \Project.area) var projects: [Project] = []
    @Relationship(deleteRule: .nullify, inverse: \TaskItem.area) var tasks: [TaskItem] = []

    init(name: String, symbol: String = "square.stack") {
        self.name = name
        self.symbol = symbol
        self.createdAt = .now
    }
}

/// A finite piece of work with an endpoint.
@Model
final class Project {
    var name: String
    var isComplete: Bool = false
    var createdAt: Date
    var area: Area?
    @Relationship(deleteRule: .nullify, inverse: \TaskItem.project) var tasks: [TaskItem] = []

    init(name: String, area: Area? = nil) {
        self.name = name
        self.area = area
        self.createdAt = .now
    }
}

@Model
final class TaskItem {
    var uid: UUID
    var title: String
    var notes: String = ""
    var tags: [String] = []
    var estimateMinutes: Int?
    /// Soft plan: when you intend to work on it. Slipping it never turns anything red.
    var doOn: Date?
    /// False means `doOn` is a whole day, not a time slot.
    var doOnHasTime: Bool = false
    /// Hard deadline: when it actually breaks if late.
    var deadline: Date?
    var isSomeday: Bool = false
    var recurrenceData: Data?
    var completedAt: Date?
    var actualMinutes: Int?
    var createdAt: Date
    var area: Area?
    var project: Project?

    init(title: String) {
        self.uid = UUID()
        self.title = title
        self.createdAt = .now
    }

    var recurrence: Recurrence? {
        get { recurrenceData.flatMap { try? JSONDecoder().decode(Recurrence.self, from: $0) } }
        set { recurrenceData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    var isCompleted: Bool { completedAt != nil }

    func plannedMinutes(default defaultMinutes: Int) -> Int {
        estimateMinutes ?? defaultMinutes
    }

    /// The block this task occupies, if it has a time.
    func scheduledInterval(defaultMinutes: Int) -> DateInterval? {
        guard doOnHasTime, let start = doOn else { return nil }
        return DateInterval(start: start, duration: TimeInterval(plannedMinutes(default: defaultMinutes) * 60))
    }

    var snapshot: TaskSnapshot {
        TaskSnapshot(
            id: uid, title: title, notes: notes, tags: tags, estimateMinutes: estimateMinutes,
            doOn: doOn, doOnHasTime: doOnHasTime, deadline: deadline, isSomeday: isSomeday,
            recurrence: recurrence, completedAt: completedAt, area: area?.name ?? project?.area?.name,
            project: project?.name, createdAt: createdAt)
    }
}
