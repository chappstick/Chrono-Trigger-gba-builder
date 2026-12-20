import KestrelCore
import SwiftUI

enum Format {
    /// 45 → "45m", 90 → "1.5h", 240 → "4h".
    static func minutes(_ m: Int) -> String {
        if m < 60 { return "\(max(m, 0))m" }
        let hours = Double(m) / 60
        return hours.rounded() == hours ? "\(Int(hours))h" : String(format: "%.1fh", hours)
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    static func day(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    static func slot(_ interval: DateInterval, now: Date = .now) -> String {
        "\(day(interval.start, now: now)), \(time(interval.start)) – \(time(interval.end))"
    }

    static func doOn(_ date: Date, hasTime: Bool, now: Date = .now) -> String {
        hasTime ? "\(day(date, now: now)) \(time(date))" : day(date, now: now)
    }
}

struct TaskRow: View {
    let task: TaskItem
    var showDay = true
    var onToggle: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isCompleted ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? "Mark not done" : "Mark done")

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted ? Color.secondary : Color.primary)
                metadata
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var metadata: some View {
        let hasMeta = task.doOn != nil || task.estimateMinutes != nil || task.deadline != nil
            || task.recurrenceData != nil || !task.tags.isEmpty
        if hasMeta {
            HStack(spacing: 10) {
                if let doOn = task.doOn {
                    Label(showDay ? Format.doOn(doOn, hasTime: task.doOnHasTime) : (task.doOnHasTime ? Format.time(doOn) : "Anytime"),
                          systemImage: "calendar")
                }
                if let minutes = task.estimateMinutes {
                    Text("~\(Format.minutes(minutes))")
                }
                if task.recurrenceData != nil {
                    Image(systemName: "repeat").accessibilityLabel("Repeats")
                }
                if let deadline = task.deadline {
                    // The only date that gets colour: deadlines are real.
                    Label("Due \(Format.day(deadline))", systemImage: "flag.fill")
                        .foregroundStyle(.red)
                }
                ForEach(task.tags, id: \.self) { Text("#\($0)") }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }
}

struct CapacityBar: View {
    let summary: CapacitySummary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Format.minutes(summary.plannedMinutes)) planned").font(.headline)
                Text("/ \(Format.minutes(summary.freeMinutes)) free").foregroundStyle(.secondary)
                Spacer()
                if summary.isOverCapacity {
                    Text("Over by \(Format.minutes(-summary.remainingMinutes))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.orange)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.2))
                    Capsule()
                        .fill(summary.isOverCapacity ? Color.orange : Color.accentColor)
                        .frame(width: geo.size.width * min(summary.fraction, 1))
                }
            }
            .frame(height: 8)
            if summary.isOverCapacity {
                Text("More planned than free time. Consider pushing something to tomorrow.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
