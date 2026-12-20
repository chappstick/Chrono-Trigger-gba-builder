import KestrelCore
import SwiftData
import SwiftUI

extension TaskItem {
    /// A new task from parsed quick-add text, scheduled only if the text named a day or time.
    static func from(_ parsed: ParsedTask, now: Date = .now, calendar: Calendar = .current) -> TaskItem {
        let task = TaskItem(title: parsed.title)
        task.tags = parsed.tags
        task.estimateMinutes = parsed.estimateMinutes
        task.deadline = parsed.deadline
        task.recurrence = parsed.recurrence
        task.isSomeday = parsed.isSomeday
        if !parsed.isSomeday, let scheduled = parsed.scheduledStart(now: now, calendar: calendar) {
            task.doOn = scheduled.start
            task.doOnHasTime = scheduled.hasTime
        }
        return task
    }
}

/// Type a raw thought; get ranked time chips without opening a date picker.
/// Return takes the top choice. ⌘1–⌘3 pick a chip and ⌘0 sends it to the Inbox.
struct QuickAddView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarService.self) private var calendarService
    @Query private var tasks: [TaskItem]

    @State private var text = ""
    @State private var now = Date.now
    @FocusState private var focused: Bool

    private enum Choice {
        case asTyped
        case slot(DateInterval)
        case inbox
    }

    var body: some View {
        let parsed = QuickAddParser().parse(text, now: now)
        let showSuggestions = !parsed.title.isEmpty && !parsed.hasExplicitSchedule && !parsed.isSomeday
        let suggestions = showSuggestions
            ? Planner(settings: settings, calendarService: calendarService, tasks: tasks)
                .suggestions(title: parsed.title, tags: parsed.tags, estimateMinutes: parsed.estimateMinutes, now: now)
            : []

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Draft Q1 budget ~45m #work", text: $text)
                        .font(.title3)
                        .focused($focused)
                        .submitLabel(.done)
                        .autocorrectionDisabled()
                        .onSubmit { commit(parsed, defaultChoice(parsed, suggestions)) }

                    if !parsed.title.isEmpty {
                        ParsedSummary(parsed: parsed, now: now)
                        choices(parsed, suggestions)
                    } else {
                        Text("Try “Call dentist”, “Pay rent every 1st”, or “Learn piano someday”.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("Quick Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear {
                now = .now
                focused = true
            }
        }
    }

    @ViewBuilder
    private func choices(_ parsed: ParsedTask, _ suggestions: [SlotSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if parsed.isSomeday {
                ChoiceChip(title: "Save to Someday", subtitle: "No date pressure", hint: "⏎", isDefault: true) {
                    commit(parsed, .asTyped)
                }
            } else if let scheduled = parsed.scheduledStart(now: now, calendar: .current) {
                ChoiceChip(title: Format.doOn(scheduled.start, hasTime: scheduled.hasTime, now: now),
                           subtitle: "As typed", hint: "⏎", isDefault: true) {
                    commit(parsed, .asTyped)
                }
            } else {
                ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                    ChoiceChip(title: Format.slot(suggestion.interval, now: now),
                               subtitle: reasonText(suggestion),
                               hint: index == 0 ? "⏎" : "⌘\(index + 1)",
                               isDefault: index == 0) {
                        commit(parsed, .slot(suggestion.interval))
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                ChoiceChip(title: "Inbox (no date)", subtitle: "Capture now, decide later",
                           hint: suggestions.isEmpty ? "⏎" : "⌘0", isDefault: suggestions.isEmpty) {
                    commit(parsed, .inbox)
                }
                .keyboardShortcut("0", modifiers: .command)
            }
        }
    }

    private func reasonText(_ suggestion: SlotSuggestion) -> String {
        switch suggestion.reason {
        case .nextOpenGap:
            return Calendar.current.isDate(suggestion.interval.start, inSameDayAs: now)
                ? "Fits an open gap today" : "Next open slot"
        case .firstSlotNextDay:
            return "First opening the next day"
        case .lightestDay:
            return "Lightest day this week"
        }
    }

    private func defaultChoice(_ parsed: ParsedTask, _ suggestions: [SlotSuggestion]) -> Choice {
        if parsed.isSomeday || parsed.hasExplicitSchedule { return .asTyped }
        return suggestions.first.map { .slot($0.interval) } ?? .inbox
    }

    private func commit(_ parsed: ParsedTask, _ choice: Choice) {
        guard !parsed.title.isEmpty else { return }
        let task = TaskItem.from(parsed, now: now)
        switch choice {
        case .asTyped:
            break
        case .slot(let interval):
            task.doOn = interval.start
            task.doOnHasTime = true
        case .inbox:
            task.doOn = nil
            task.doOnHasTime = false
        }
        context.insert(task)
        dismiss()
    }
}

private struct ParsedSummary: View {
    let parsed: ParsedTask
    let now: Date

    var body: some View {
        let items = pills
        if !items.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items, id: \.self) { item in
                        Text(item)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    }
                }
            }
        }
    }

    private var pills: [String] {
        var result: [String] = []
        if let minutes = parsed.estimateMinutes { result.append("~\(Format.minutes(minutes))") }
        if let rule = parsed.recurrence { result.append(rule.label()) }
        if let deadline = parsed.deadline { result.append("Deadline \(Format.day(deadline, now: now))") }
        result += parsed.tags.map { "#\($0)" }
        return result
    }
}

private struct ChoiceChip: View {
    let title: String
    let subtitle: String
    let hint: String
    let isDefault: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(hint).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isDefault ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08)))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isDefault ? Color.accentColor : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
