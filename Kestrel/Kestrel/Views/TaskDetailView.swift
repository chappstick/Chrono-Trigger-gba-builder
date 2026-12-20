import KestrelCore
import SwiftData
import SwiftUI

struct TaskDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarService.self) private var calendarService
    @Query(sort: \Area.name) private var areas: [Area]
    @Query(sort: \Project.name) private var projects: [Project]
    @Query private var allTasks: [TaskItem]
    @Bindable var task: TaskItem

    var body: some View {
        Form {
            Section {
                TextField("Title", text: $task.title)
                TextField("Notes", text: $task.notes, axis: .vertical)
                    .lineLimit(3...8)
            }

            Section {
                Toggle("Do On", isOn: doOnEnabled)
                if task.doOn != nil {
                    Toggle("At a set time", isOn: hasTime)
                    DatePicker("When", selection: doOnDate,
                               displayedComponents: task.doOnHasTime ? [.date, .hourAndMinute] : [.date])
                }
                if !task.isCompleted {
                    Button("Bump to next free slot", systemImage: "arrow.uturn.forward", action: bump)
                }
            } header: {
                Text("Plan")
            } footer: {
                Text("Do On is a soft plan. If it slips, it rolls over quietly.")
            }

            Section {
                Toggle("Hard deadline", isOn: deadlineEnabled)
                if task.deadline != nil {
                    DatePicker("Deadline", selection: deadlineDate, displayedComponents: [.date])
                }
                Toggle("Someday", isOn: someday)
                Stepper(value: estimate, in: 0...480, step: 15) {
                    LabeledContent("Estimate", value: task.estimateMinutes.map { Format.minutes($0) } ?? "None")
                }
            }

            Section("Organize") {
                Picker("Area", selection: $task.area) {
                    Text("None").tag(Area?.none)
                    ForEach(areas) { Text($0.name).tag(Optional($0)) }
                }
                Picker("Project", selection: $task.project) {
                    Text("None").tag(Project?.none)
                    ForEach(projects.filter { !$0.isComplete || $0 === task.project }) { Text($0.name).tag(Optional($0)) }
                }
                TextField("Tags", text: tags)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            if let rule = task.recurrence {
                Section {
                    Label(rule.label(), systemImage: "repeat")
                    Button("Stop repeating") { task.recurrence = nil }
                }
            }

            if let actual = task.actualMinutes {
                Section { LabeledContent("Time spent", value: Format.minutes(actual)) }
            }

            Section {
                Button("Delete Task", role: .destructive) {
                    context.delete(task)
                    dismiss()
                }
            }
        }
        .navigationTitle(task.isCompleted ? "Done" : "Task")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Bindings

    private var doOnEnabled: Binding<Bool> {
        Binding(
            get: { task.doOn != nil },
            set: { on in
                if on { TaskActions.plan(task, on: .now, hasTime: false) } else { task.doOn = nil; task.doOnHasTime = false }
            })
    }

    private var hasTime: Binding<Bool> {
        Binding(
            get: { task.doOnHasTime },
            set: { on in
                let day = task.doOn ?? .now
                if on {
                    let nextHour = Calendar.current.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? .now
                    let hour = Calendar.current.component(.hour, from: nextHour)
                    task.doOn = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day)
                } else {
                    task.doOn = Calendar.current.startOfDay(for: day)
                }
                task.doOnHasTime = on
            })
    }

    private var doOnDate: Binding<Date> {
        Binding(get: { task.doOn ?? .now }, set: { task.doOn = $0 })
    }

    private var deadlineEnabled: Binding<Bool> {
        Binding(
            get: { task.deadline != nil },
            set: { task.deadline = $0 ? Calendar.current.startOfDay(for: task.doOn ?? .now) : nil })
    }

    private var deadlineDate: Binding<Date> {
        Binding(get: { task.deadline ?? .now }, set: { task.deadline = $0 })
    }

    private var someday: Binding<Bool> {
        Binding(
            get: { task.isSomeday },
            set: { on in if on { TaskActions.moveToSomeday(task) } else { task.isSomeday = false } })
    }

    private var estimate: Binding<Int> {
        Binding(get: { task.estimateMinutes ?? 0 }, set: { task.estimateMinutes = $0 == 0 ? nil : $0 })
    }

    private var tags: Binding<String> {
        Binding(
            get: { task.tags.map { "#\($0)" }.joined(separator: " ") },
            set: { text in
                task.tags = text.split(whereSeparator: { $0 == " " || $0 == "," })
                    .map { String($0.drop(while: { $0 == "#" })) }
                    .filter { !$0.isEmpty }
            })
    }

    private func bump() {
        let planner = Planner(settings: settings, calendarService: calendarService, tasks: allTasks)
        if let slot = planner.bump(task) {
            TaskActions.plan(task, on: slot.start, hasTime: true)
        }
    }
}
