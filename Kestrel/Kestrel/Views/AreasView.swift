import KestrelCore
import SwiftData
import SwiftUI

struct AreasView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Area.createdAt) private var areas: [Area]
    @Query(filter: #Predicate<Project> { $0.area == nil }, sort: \Project.createdAt) private var looseProjects: [Project]

    @State private var naming: Naming?
    @State private var name = ""

    enum Naming: Identifiable {
        case area
        case project(Area?)
        var id: String {
            switch self {
            case .area: return "area"
            case .project(let area): return "project-\(area?.persistentModelID.hashValue ?? 0)"
            }
        }
    }

    var body: some View {
        List {
            ForEach(areas) { area in
                Section {
                    ForEach(area.projects.sorted { $0.createdAt < $1.createdAt }) { project in
                        projectLink(project)
                    }
                    let looseTasks = area.tasks.filter { !$0.isCompleted && $0.project == nil }
                    if !looseTasks.isEmpty {
                        NavigationLink {
                            TaskListScreen(title: area.name, tasks: looseTasks)
                        } label: {
                            Label("\(looseTasks.count) ongoing tasks", systemImage: "checklist")
                        }
                    }
                    Button { start(.project(area)) } label: { Label("Add Project", systemImage: "plus") }
                        .font(.subheadline)
                } header: {
                    Label(area.name, systemImage: area.symbol)
                }
                .contextMenu {
                    Button(role: .destructive) { context.delete(area) } label: { Label("Delete Area", systemImage: "trash") }
                }
            }

            if !looseProjects.isEmpty {
                Section("Projects") {
                    ForEach(looseProjects) { projectLink($0) }
                }
            }

            if areas.isEmpty && looseProjects.isEmpty {
                ContentUnavailableView("No areas yet", systemImage: "square.stack",
                                       description: Text("Areas are ongoing (Health, Finances). Projects have an end."))
            }
        }
        .navigationTitle("Areas & Projects")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Button("New Area") { start(.area) }
                    Button("New Project") { start(.project(nil)) }
                } label: { Image(systemName: "plus") }
            }
        }
        .alert(alertTitle, isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $name)
            Button("Add") { save() }
            Button("Cancel", role: .cancel) { naming = nil }
        }
    }

    private var alertTitle: String {
        if case .area = naming { return "New Area" }
        return "New Project"
    }

    private func projectLink(_ project: Project) -> some View {
        NavigationLink {
            ProjectDetailView(project: project)
        } label: {
            HStack {
                Label(project.name, systemImage: project.isComplete ? "checkmark.circle" : "circle.dashed")
                Spacer()
                Text("\(project.tasks.filter { !$0.isCompleted }.count)").foregroundStyle(.secondary)
            }
        }
    }

    private func start(_ kind: Naming) {
        name = ""
        naming = kind
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        defer { naming = nil }
        guard !trimmed.isEmpty, let naming else { return }
        switch naming {
        case .area:
            context.insert(Area(name: trimmed))
        case .project(let area):
            context.insert(Project(name: trimmed, area: area))
        }
    }
}

struct ProjectDetailView: View {
    @Environment(\.modelContext) private var context
    @Bindable var project: Project
    @State private var newTask = ""

    var body: some View {
        let open = project.tasks.filter { !$0.isCompleted }.sorted(by: TaskLists.planOrder)
        let done = project.tasks.filter(\.isCompleted)
        List {
            Section {
                TextField("Add a task (e.g. Outline doc ~1h tomorrow)", text: $newTask)
                    .onSubmit(addTask)
                    .submitLabel(.done)
                ForEach(open) { task in
                    NavigationLink(value: task) {
                        TaskRow(task: task) { withAnimation { TaskActions.toggleComplete(task, in: context) } }
                    }
                }
            }
            if !done.isEmpty {
                Section("Done") {
                    ForEach(done) { task in
                        TaskRow(task: task) { withAnimation { TaskActions.toggleComplete(task, in: context) } }
                    }
                }
            }
            Section {
                Toggle("Project complete", isOn: $project.isComplete)
                Button("Delete Project", role: .destructive) { context.delete(project) }
            }
        }
        .navigationTitle(project.name)
    }

    private func addTask() {
        let parsed = QuickAddParser().parse(newTask)
        guard !parsed.title.isEmpty else { return }
        let task = TaskItem.from(parsed)
        task.project = project
        context.insert(task)
        newTask = ""
    }
}

struct TaskListScreen: View {
    @Environment(\.modelContext) private var context
    let title: String
    let tasks: [TaskItem]

    var body: some View {
        List(tasks) { task in
            NavigationLink(value: task) {
                TaskRow(task: task) { withAnimation { TaskActions.toggleComplete(task, in: context) } }
            }
        }
        .navigationTitle(title)
    }
}
