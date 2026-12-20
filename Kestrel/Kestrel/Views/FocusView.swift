import SwiftData
import SwiftUI

/// Single-task focus: just the task, a timer and a Done button.
struct FocusView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var task: TaskItem
    let targetMinutes: Int

    @State private var accumulated: TimeInterval = 0
    @State private var runningSince: Date? = .now
    @State private var phase: Phase = .working

    private enum Phase: Equatable {
        case working
        case finished(minutes: Int)
        case breakTime(until: Date)
    }

    init(task: TaskItem, minutes: Int) {
        self.task = task
        self.targetMinutes = max(minutes, 1)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 32) {
                switch phase {
                case .working: working
                case .finished(let minutes): finished(minutes)
                case .breakTime(let until): breakView(until)
                }
            }
            .padding(32)
            .foregroundStyle(.white)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private func elapsed(at date: Date) -> TimeInterval {
        accumulated + (runningSince.map { date.timeIntervalSince($0) } ?? 0)
    }

    private var working: some View {
        VStack(spacing: 32) {
            Spacer()
            Text(task.title)
                .font(.title2.weight(.medium))
                .multilineTextAlignment(.center)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = TimeInterval(targetMinutes * 60) - elapsed(at: context.date)
                Text(clock(remaining))
                    .font(.system(size: 72, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(remaining < 0 ? Color.orange : Color.white)
            }
            Spacer()
            HStack(spacing: 16) {
                Button(runningSince == nil ? "Resume" : "Pause", action: togglePause)
                    .buttonStyle(.bordered)
                Button("Done", action: finish)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .tint(.white)
            Button("Exit focus") { dismiss() }
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private func finished(_ minutes: Int) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle").font(.system(size: 56))
            Text("Done in \(Format.minutes(minutes))").font(.title2)
            Button("Take a 5-minute break") { phase = .breakTime(until: .now.addingTimeInterval(300)) }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(.black)
            Button("Back to my list") { dismiss() }
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    private func breakView(_ until: Date) -> some View {
        VStack(spacing: 24) {
            Text("Break").font(.title2)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(clock(max(0, until.timeIntervalSince(context.date))))
                    .font(.system(size: 64, weight: .light, design: .rounded))
                    .monospacedDigit()
            }
            Button("Back to my list") { dismiss() }
                .buttonStyle(.bordered)
                .tint(.white)
        }
    }

    private func togglePause() {
        if let since = runningSince {
            accumulated += Date.now.timeIntervalSince(since)
            runningSince = nil
        } else {
            runningSince = .now
        }
    }

    private func finish() {
        let minutes = max(1, Int((elapsed(at: .now) / 60).rounded(.up)))
        runningSince = nil
        task.actualMinutes = (task.actualMinutes ?? 0) + minutes
        TaskActions.toggleComplete(task, in: context)
        phase = .finished(minutes: minutes)
    }

    private func clock(_ seconds: TimeInterval) -> String {
        let total = Int(abs(seconds).rounded(.down))
        return String(format: "%@%d:%02d", seconds < 0 ? "+" : "", total / 60, total % 60)
    }
}
