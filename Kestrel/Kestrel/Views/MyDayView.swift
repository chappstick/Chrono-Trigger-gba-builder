import KestrelCore
import SwiftData
import SwiftUI

struct MyDayView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarService.self) private var calendarService
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]
    @State private var calendarExpanded = true
    @State private var focusTask: TaskItem?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            content(now: timeline.date)
        }
        .navigationTitle("My Day")
        .fullScreenCover(item: $focusTask) { task in
            FocusView(task: task, minutes: task.estimateMinutes ?? settings.focusMinutes)
        }
    }

    private func content(now: Date) -> some View {
        let calendar = Calendar.current
        let planner = Planner(settings: settings, calendarService: calendarService, tasks: tasks)
        let plan = TaskLists.today(tasks, now: now)
        let rollover = TaskLists.rollover(tasks, now: now)
        let done = TaskLists.completedToday(tasks, now: now)
        let dayInterval = DateInterval(start: calendar.startOfDay(for: now), duration: 86_400)
        let events = calendarService.events(in: dayInterval)

        return List {
            Section {
                CapacityBar(summary: planner.capacity(on: now, now: now))
            }

            if !rollover.isEmpty {
                Section {
                    ForEach(rollover) { task in
                        RolloverRow(task: task)
                    }
                } header: {
                    Text("From earlier")
                } footer: {
                    Text("Unfinished plans roll over here. Nothing is overdue unless it has a deadline.")
                }
            }

            Section {
                DisclosureGroup(isExpanded: $calendarExpanded) {
                    if !calendarService.hasAccess {
                        Button("Connect your calendar") {
                            Task { await calendarService.requestAccess() }
                        }
                        .disabled(calendarService.accessDenied)
                        if calendarService.accessDenied {
                            Text("Calendar access is off. Turn it on in the Settings app to see open time.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } else if events.isEmpty {
                        Text("No events today.").foregroundStyle(.secondary)
                    } else {
                        ForEach(events) { event in
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 4)
                                VStack(alignment: .leading) {
                                    Text(event.title).font(.subheadline)
                                    Text(event.isAllDay ? "All day" : "\(Format.time(event.start)) – \(Format.time(event.end))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .opacity(event.end < now ? 0.5 : 1)
                        }
                    }
                } label: {
                    Label("Calendar", systemImage: "calendar")
                }
            }

            Section("Plan") {
                if plan.isEmpty {
                    Text("Nothing planned. Add a task with +.").foregroundStyle(.secondary)
                }
                ForEach(plan) { task in
                    NavigationLink(value: task) {
                        TaskRow(task: task, showDay: false) {
                            withAnimation { TaskActions.toggleComplete(task, in: context) }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            withAnimation { TaskActions.toggleComplete(task, in: context) }
                        } label: { Label("Done", systemImage: "checkmark") }
                            .tint(.green)
                    }
                    .swipeActions(edge: .trailing) {
                        Button {
                            withAnimation { bump(task, planner: planner, now: now) }
                        } label: { Label("Bump", systemImage: "arrow.uturn.forward") }
                            .tint(.indigo)
                        if settings.focusEnabled {
                            Button { focusTask = task } label: { Label("Focus", systemImage: "timer") }
                                .tint(.orange)
                        }
                    }
                    .contextMenu {
                        if settings.focusEnabled {
                            Button { focusTask = task } label: { Label("Start Focus", systemImage: "timer") }
                        }
                        Button { bump(task, planner: planner, now: now) } label: {
                            Label("Bump to next free slot", systemImage: "arrow.uturn.forward")
                        }
                    }
                }
            }

            if !done.isEmpty {
                Section("Done today") {
                    ForEach(done) { task in
                        TaskRow(task: task, showDay: false) {
                            withAnimation { TaskActions.toggleComplete(task, in: context) }
                        }
                    }
                }
            }
        }
    }

    private func bump(_ task: TaskItem, planner: Planner, now: Date) {
        if let slot = planner.bump(task, now: now) {
            TaskActions.plan(task, on: slot.start, hasTime: true)
        } else if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now) {
            TaskActions.plan(task, on: tomorrow, hasTime: false)
        }
    }
}

private struct RolloverRow: View {
    let task: TaskItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(task.title)
            HStack {
                Button("Today") { move(by: 0) }
                Button("Tomorrow") { move(by: 1) }
                Button("Someday") { withAnimation { TaskActions.moveToSomeday(task) } }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    private func move(by days: Int) {
        let day = Calendar.current.date(byAdding: .day, value: days, to: .now)!
        withAnimation { TaskActions.plan(task, on: day, hasTime: false) }
    }
}
