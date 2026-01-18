import SwiftUI

struct FocusModeView: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var pomodoroActive = false
    @State private var timeRemaining: Int = 25 * 60 // 25 minutes in seconds
    @State private var isBreak = false
    @State private var completedPomodoros = 0
    @State private var timer: Timer?

    private let workDuration = 25 * 60 // 25 minutes
    private let shortBreakDuration = 5 * 60 // 5 minutes
    private let longBreakDuration = 15 * 60 // 15 minutes

    var body: some View {
        ZStack {
            // Background
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 40) {
                Spacer()

                // Task info
                VStack(spacing: 16) {
                    // Project indicator
                    if let project = task.project {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: project.color ?? "#007AFF"))
                                .frame(width: 8, height: 8)
                            Text(project.name ?? "Project")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // Task title
                    Text(task.title ?? "Untitled Task")
                        .font(.system(size: 32, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)

                    // Task notes (if any)
                    if let notes = task.notes, !notes.isEmpty {
                        Text(notes)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 60)
                            .lineLimit(3)
                    }
                }

                // Pomodoro Timer
                VStack(spacing: 20) {
                    // Timer display
                    ZStack {
                        // Background circle
                        Circle()
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 8)
                            .frame(width: 200, height: 200)

                        // Progress circle
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(
                                isBreak ? Color.green : Color.accentColor,
                                style: StrokeStyle(lineWidth: 8, lineCap: .round)
                            )
                            .frame(width: 200, height: 200)
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 1), value: progress)

                        // Time display
                        VStack(spacing: 4) {
                            Text(timeString)
                                .font(.system(size: 48, weight: .light, design: .monospaced))

                            Text(isBreak ? "Break Time" : "Focus Time")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            if completedPomodoros > 0 {
                                HStack(spacing: 4) {
                                    ForEach(0..<min(completedPomodoros, 4), id: \.self) { _ in
                                        Image(systemName: "circle.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.red)
                                    }
                                }
                            }
                        }
                    }

                    // Timer controls
                    HStack(spacing: 20) {
                        Button {
                            if pomodoroActive {
                                pauseTimer()
                            } else {
                                startTimer()
                            }
                        } label: {
                            Image(systemName: pomodoroActive ? "pause.fill" : "play.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button {
                            resetTimer()
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.title2)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button {
                            skipToNext()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                }

                Spacer()

                // Action buttons
                HStack(spacing: 20) {
                    Button {
                        dismiss()
                    } label: {
                        Label("Exit Focus Mode", systemImage: "xmark")
                    }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.escape, modifiers: [])

                    Button {
                        completeTask()
                    } label: {
                        Label("Complete Task", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .keyboardShortcut(.return, modifiers: .command)
                }
                .padding(.bottom, 40)
            }
        }
        .frame(minWidth: 600, minHeight: 500)
        .onDisappear {
            timer?.invalidate()
        }
    }

    // MARK: - Computed Properties

    private var progress: Double {
        let total = isBreak ? (completedPomodoros % 4 == 0 && completedPomodoros > 0 ? longBreakDuration : shortBreakDuration) : workDuration
        return Double(total - timeRemaining) / Double(total)
    }

    private var timeString: String {
        let minutes = timeRemaining / 60
        let seconds = timeRemaining % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    // MARK: - Timer Functions

    private func startTimer() {
        pomodoroActive = true
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if timeRemaining > 0 {
                timeRemaining -= 1
            } else {
                timerComplete()
            }
        }
    }

    private func pauseTimer() {
        pomodoroActive = false
        timer?.invalidate()
        timer = nil
    }

    private func resetTimer() {
        pauseTimer()
        if isBreak {
            timeRemaining = completedPomodoros % 4 == 0 && completedPomodoros > 0 ? longBreakDuration : shortBreakDuration
        } else {
            timeRemaining = workDuration
        }
    }

    private func skipToNext() {
        pauseTimer()
        if isBreak {
            // Skip break, start new work session
            isBreak = false
            timeRemaining = workDuration
        } else {
            // Skip work, start break
            completedPomodoros += 1
            isBreak = true
            timeRemaining = completedPomodoros % 4 == 0 ? longBreakDuration : shortBreakDuration
        }
    }

    private func timerComplete() {
        pauseTimer()

        if isBreak {
            // Break complete, start new work session
            isBreak = false
            timeRemaining = workDuration
            // Play sound or notification
            NSSound.beep()
        } else {
            // Work session complete
            completedPomodoros += 1
            isBreak = true
            timeRemaining = completedPomodoros % 4 == 0 ? longBreakDuration : shortBreakDuration
            // Play sound or notification
            NSSound.beep()
        }

        // Auto-start next session
        startTimer()
    }

    private func completeTask() {
        pauseTimer()
        taskVM.completeTask(task)
        dismiss()
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let task = Task(context: context)
    task.id = UUID()
    task.title = "Write documentation for the new feature"
    task.notes = "Include examples and usage instructions"

    return FocusModeView(task: task, taskVM: TaskViewModel(context: context))
}
