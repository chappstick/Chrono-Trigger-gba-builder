import Foundation

/// A plain, storage-independent copy of a task, used for export.
public struct TaskSnapshot: Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    public var tags: [String]
    public var estimateMinutes: Int?
    public var doOn: Date?
    public var doOnHasTime: Bool
    public var deadline: Date?
    public var isSomeday: Bool
    public var recurrence: Recurrence?
    public var completedAt: Date?
    public var area: String?
    public var project: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(), title: String, notes: String = "", tags: [String] = [],
        estimateMinutes: Int? = nil, doOn: Date? = nil, doOnHasTime: Bool = false,
        deadline: Date? = nil, isSomeday: Bool = false, recurrence: Recurrence? = nil,
        completedAt: Date? = nil, area: String? = nil, project: String? = nil, createdAt: Date = Date()
    ) {
        self.id = id; self.title = title; self.notes = notes; self.tags = tags
        self.estimateMinutes = estimateMinutes; self.doOn = doOn; self.doOnHasTime = doOnHasTime
        self.deadline = deadline; self.isSomeday = isSomeday; self.recurrence = recurrence
        self.completedAt = completedAt; self.area = area; self.project = project; self.createdAt = createdAt
    }
}

public enum Exporter {
    public static func json(_ tasks: [TaskSnapshot]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(tasks)
    }

    public static func decodeJSON(_ data: Data) throws -> [TaskSnapshot] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([TaskSnapshot].self, from: data)
    }

    /// A readable checklist grouped by area and project.
    public static func markdown(_ tasks: [TaskSnapshot], calendar: Calendar = .current) -> String {
        let dayFormat = DateFormatter()
        dayFormat.calendar = calendar
        dayFormat.timeZone = calendar.timeZone
        dayFormat.locale = Locale(identifier: "en_US_POSIX")
        dayFormat.dateFormat = "yyyy-MM-dd"
        let timeFormat = DateFormatter()
        timeFormat.calendar = calendar
        timeFormat.timeZone = calendar.timeZone
        timeFormat.locale = Locale(identifier: "en_US_POSIX")
        timeFormat.dateFormat = "yyyy-MM-dd HH:mm"

        func group(_ t: TaskSnapshot) -> String {
            if t.isSomeday && t.area == nil && t.project == nil { return "Someday" }
            switch (t.area, t.project) {
            case let (area?, project?): return "\(area) / \(project)"
            case let (area?, nil): return area
            case let (nil, project?): return project
            case (nil, nil): return "Unfiled"
            }
        }

        var groups: [String: [TaskSnapshot]] = [:]
        for task in tasks { groups[group(task), default: []].append(task) }

        var lines = ["# Kestrel export", ""]
        for name in groups.keys.sorted() {
            lines.append("## \(name)")
            lines.append("")
            for t in groups[name]!.sorted(by: { $0.createdAt < $1.createdAt }) {
                var meta: [String] = []
                if let doOn = t.doOn {
                    meta.append("do on \((t.doOnHasTime ? timeFormat : dayFormat).string(from: doOn))")
                }
                if let deadline = t.deadline { meta.append("due \(dayFormat.string(from: deadline))") }
                if let minutes = t.estimateMinutes { meta.append("~\(minutes)m") }
                if let rule = t.recurrence { meta.append(rule.label(calendar: calendar).lowercased()) }
                meta += t.tags.map { "#\($0)" }
                let box = t.completedAt == nil ? "[ ]" : "[x]"
                let suffix = meta.isEmpty ? "" : " — " + meta.joined(separator: " · ")
                lines.append("- \(box) \(t.title)\(suffix)")
                if !t.notes.isEmpty {
                    for noteLine in t.notes.split(separator: "\n") { lines.append("  > \(noteLine)") }
                }
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
