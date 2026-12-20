import CoreTransferable
import KestrelCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarService.self) private var calendarService
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]

    var body: some View {
        @Bindable var settings = settings
        let snapshots = tasks.map(\.snapshot)

        NavigationStack {
            Form {
                Section {
                    if calendarService.hasAccess {
                        Label("Calendar connected (read-only)", systemImage: "checkmark.circle")
                    } else if calendarService.accessDenied {
                        Text("Calendar access is off. Turn it on in the Settings app under Kestrel.")
                    } else {
                        Button("Connect Calendar") { Task { await calendarService.requestAccess() } }
                    }
                } header: {
                    Text("Calendar")
                } footer: {
                    Text("Google, iCloud and Outlook calendars added to this device are all read. Kestrel never writes to them.")
                }

                Section {
                    timeRow("Work starts", \.workStart)
                    timeRow("Work ends", \.workEnd)
                    timeRow("Deep work starts", \.deepWorkStart)
                    timeRow("Deep work ends", \.deepWorkEnd)
                    timeRow("Personal time starts", \.personalStart)
                    timeRow("Personal time ends", \.personalEnd)
                    timeRow("Weekends start", \.weekendStart)
                } header: {
                    Text("Your rhythm")
                } footer: {
                    Text("Suggestions keep calls in work hours, drafting in your deep-work window, and errands at home in the evening.")
                }

                Section("Work days") {
                    ForEach(1...7, id: \.self) { weekday in
                        Toggle(Calendar.current.weekdaySymbols[weekday - 1], isOn: workDay(weekday))
                    }
                }

                Section("Planning") {
                    Stepper("Buffer around meetings: \(settings.rhythm.bufferMinutes)m",
                            value: $settings.rhythm.bufferMinutes, in: 0...30, step: 5)
                    Stepper("Default estimate: \(Format.minutes(settings.rhythm.defaultTaskMinutes))",
                            value: $settings.rhythm.defaultTaskMinutes, in: 5...240, step: 5)
                }

                Section {
                    Toggle("Focus timer", isOn: $settings.focusEnabled)
                    if settings.focusEnabled {
                        Stepper("Focus length: \(settings.focusMinutes)m", value: $settings.focusMinutes, in: 5...120, step: 5)
                    }
                } header: {
                    Text("Optional tools")
                } footer: {
                    Text("Off by default. When on, swipe a task in My Day to start a focus session.")
                }

                Section {
                    ShareLink(item: JSONExport(tasks: snapshots), preview: SharePreview("Kestrel tasks (JSON)")) {
                        Label("Export JSON", systemImage: "curlybraces")
                    }
                    ShareLink(item: MarkdownExport(tasks: snapshots), preview: SharePreview("Kestrel tasks (Markdown)")) {
                        Label("Export Markdown", systemImage: "doc.plaintext")
                    }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Everything is stored on this device. Export any time.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func timeRow(_ title: String, _ keyPath: WritableKeyPath<RhythmPresets, HourMinute>) -> some View {
        let binding = Binding<Date>(
            get: { settings.rhythm[keyPath: keyPath].date(on: .now, calendar: .current) },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings.rhythm[keyPath: keyPath] = HourMinute(parts.hour ?? 0, parts.minute ?? 0)
            })
        return DatePicker(title, selection: binding, displayedComponents: .hourAndMinute)
    }

    private func workDay(_ weekday: Int) -> Binding<Bool> {
        Binding(
            get: { settings.rhythm.workDays.contains(weekday) },
            set: { on in
                if on { settings.rhythm.workDays.insert(weekday) } else { settings.rhythm.workDays.remove(weekday) }
            })
    }
}

struct JSONExport: Transferable {
    let tasks: [TaskSnapshot]

    static var transferRepresentation: some TransferableRepresentation {
        DataRepresentation(exportedContentType: .json) { try Exporter.json($0.tasks) }
            .suggestedFileName("kestrel-tasks.json")
    }
}

struct MarkdownExport: Transferable {
    let tasks: [TaskSnapshot]

    static var transferRepresentation: some TransferableRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data(Exporter.markdown($0.tasks).utf8) }
            .suggestedFileName("kestrel-tasks.md")
    }
}
