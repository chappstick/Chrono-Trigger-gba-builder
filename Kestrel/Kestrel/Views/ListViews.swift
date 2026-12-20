import KestrelCore
import SwiftData
import SwiftUI

struct InboxView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarService.self) private var calendarService
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]

    var body: some View {
        let inbox = TaskLists.inbox(tasks)
        Group {
            if inbox.isEmpty {
                ContentUnavailableView("Inbox is clear", systemImage: "tray",
                                       description: Text("Capture anything with + or ⌘K. Decide when later."))
            } else {
                List {
                    ForEach(inbox) { task in
                        NavigationLink(value: task) {
                            TaskRow(task: task) { withAnimation { TaskActions.toggleComplete(task, in: context) } }
                        }
                        .swipeActions(edge: .leading) {
                            Button { withAnimation { TaskActions.toggleComplete(task, in: context) } } label: {
                                Label("Done", systemImage: "checkmark")
                            }
                            .tint(.green)
                        }
                        .swipeActions(edge: .trailing) {
                            Button { withAnimation { planSuggested(task) } } label: {
                                Label("Plan", systemImage: "wand.and.stars")
                            }
                            .tint(.indigo)
                            Button { withAnimation { TaskActions.moveToSomeday(task) } } label: {
                                Label("Someday", systemImage: "moon.stars")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Inbox")
    }

    /// Takes the top suggested slot, or today if nothing fits.
    private func planSuggested(_ task: TaskItem) {
        let planner = Planner(settings: settings, calendarService: calendarService, tasks: tasks)
        if let slot = planner.suggestions(for: task).first {
            TaskActions.plan(task, on: slot.interval.start, hasTime: true)
        } else {
            TaskActions.plan(task, on: .now, hasTime: false)
        }
    }
}

struct UpcomingView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarService.self) private var calendarService
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]

    var body: some View {
        let now = Date.now
        let planner = Planner(settings: settings, calendarService: calendarService, tasks: tasks)
        List {
            ForEach(TaskLists.upcoming(tasks, now: now), id: \.day) { entry in
                Section {
                    if entry.tasks.isEmpty {
                        Text("Nothing planned").font(.subheadline).foregroundStyle(.tertiary)
                    }
                    ForEach(entry.tasks) { task in
                        NavigationLink(value: task) {
                            TaskRow(task: task, showDay: false) { withAnimation { TaskActions.toggleComplete(task, in: context) } }
                        }
                    }
                } header: {
                    let capacity = planner.capacity(on: entry.day, now: now)
                    HStack {
                        Text(Format.day(entry.day, now: now))
                        Spacer()
                        Text("\(Format.minutes(capacity.plannedMinutes)) / \(Format.minutes(capacity.freeMinutes))")
                            .foregroundStyle(capacity.isOverCapacity ? Color.orange : Color.secondary)
                    }
                }
            }
        }
        .navigationTitle("Upcoming")
    }
}

struct SomedayView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TaskItem.createdAt) private var tasks: [TaskItem]

    var body: some View {
        let someday = TaskLists.someday(tasks)
        Group {
            if someday.isEmpty {
                ContentUnavailableView("No someday tasks", systemImage: "moon.stars",
                                       description: Text("Ideas with no date pressure live here. Add \"someday\" when you capture one."))
            } else {
                List {
                    ForEach(someday) { task in
                        NavigationLink(value: task) {
                            TaskRow(task: task) { withAnimation { TaskActions.toggleComplete(task, in: context) } }
                        }
                        .swipeActions(edge: .trailing) {
                            Button { withAnimation { TaskActions.plan(task, on: .now, hasTime: false) } } label: {
                                Label("Today", systemImage: "sun.max")
                            }
                            .tint(.orange)
                            Button { withAnimation { task.isSomeday = false } } label: {
                                Label("Inbox", systemImage: "tray")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Someday")
    }
}
