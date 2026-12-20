import SwiftData
import SwiftUI

@main
struct KestrelApp: App {
    @State private var settings = AppSettings()
    @State private var calendarService = CalendarService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(calendarService)
        }
        // Local-first: everything lives in an on-device SQLite store.
        .modelContainer(for: [TaskItem.self, Area.self, Project.self])
    }
}

enum AppTab: Hashable {
    case myDay, inbox, upcoming, someday, areas
}

struct RootView: View {
    @State private var tab: AppTab = .myDay
    @State private var showingQuickAdd = false
    @State private var showingSettings = false

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { MyDayView().chrome(quickAdd: $showingQuickAdd, settings: $showingSettings) }
                .tabItem { Label("My Day", systemImage: "sun.max") }
                .tag(AppTab.myDay)
            NavigationStack { InboxView().chrome(quickAdd: $showingQuickAdd, settings: $showingSettings) }
                .tabItem { Label("Inbox", systemImage: "tray") }
                .tag(AppTab.inbox)
            NavigationStack { UpcomingView().chrome(quickAdd: $showingQuickAdd, settings: $showingSettings) }
                .tabItem { Label("Upcoming", systemImage: "calendar") }
                .tag(AppTab.upcoming)
            NavigationStack { SomedayView().chrome(quickAdd: $showingQuickAdd, settings: $showingSettings) }
                .tabItem { Label("Someday", systemImage: "moon.stars") }
                .tag(AppTab.someday)
            NavigationStack { AreasView().chrome(quickAdd: $showingQuickAdd, settings: $showingSettings) }
                .tabItem { Label("Areas", systemImage: "square.stack") }
                .tag(AppTab.areas)
        }
        .sheet(isPresented: $showingQuickAdd) {
            QuickAddView()
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }
}

/// The floating Quick Add button (⌘K on a hardware keyboard), the settings button,
/// and task navigation, shared by every tab.
private struct Chrome: ViewModifier {
    @Binding var quickAdd: Bool
    @Binding var settings: Bool

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: TaskItem.self) { TaskDetailView(task: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { settings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Button { quickAdd = true } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(Color.accentColor))
                        .shadow(radius: 4, y: 2)
                }
                .keyboardShortcut("k", modifiers: .command)
                .accessibilityLabel("Quick Add")
                .padding(20)
            }
    }
}

extension View {
    func chrome(quickAdd: Binding<Bool>, settings: Binding<Bool>) -> some View {
        modifier(Chrome(quickAdd: quickAdd, settings: settings))
    }
}
