import SwiftUI

struct TaskCard: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.colorScheme) private var colorScheme

    @State private var isEditing = false
    @State private var editedTitle = ""
    @State private var isHovering = false

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var taskTags: [Tag] {
        tagVM?.tags(for: task) ?? []
    }

    private var isScheduledToday: Bool {
        guard let due = task.dueDate else { return false }
        return Calendar.current.isDateInToday(due)
    }

    private var isRecurring: Bool {
        taskVM.isRecurring(task)
    }

    private var recurrenceType: RecurrenceType {
        taskVM.recurrenceType(for: task)
    }

    private var cardBackgroundColor: Color {
        if isScheduledToday {
            return Color.orange.opacity(0.15)
        }
        // White in light mode, elevated dark in dark mode
        return colorScheme == .dark ? Color(white: 0.2) : Color.white
    }

    private var cardBorderColor: Color {
        isScheduledToday ? Color.orange.opacity(0.3) : Color(nsColor: .separatorColor).opacity(0.3)
    }

    private var cardShadowOpacity: Double {
        isHovering ? 0.15 : 0.08
    }

    private var cardShadowRadius: CGFloat {
        isHovering ? 6 : 3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                // Priority indicator
                if priority != .none {
                    Circle()
                        .fill(priority.color)
                        .frame(width: 8, height: 8)
                        .padding(.top, 5)
                }

                // Title
                if isEditing {
                    TextField("Task title", text: $editedTitle)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            if !editedTitle.isEmpty {
                                taskVM.updateTask(task, title: editedTitle)
                            }
                            isEditing = false
                        }
                        .onExitCommand {
                            isEditing = false
                        }
                } else {
                    Text(task.title ?? "Untitled")
                        .font(.system(size: 14, weight: .medium))
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture(count: 2) {
                            editedTitle = task.title ?? ""
                            isEditing = true
                        }
                }

                Spacer(minLength: 0)
            }

            // Metadata row - clear indicators
            HStack(spacing: 8) {
                if let dueDate = task.dueDate {
                    HStack(spacing: 4) {
                        Image(systemName: isPastDue(dueDate) ? "exclamationmark.triangle.fill" : "calendar")
                        Text(isPastDue(dueDate) ? "Overdue: \(formatDate(dueDate))" : isScheduledToday ? "Due today" : formatDate(dueDate))
                    }
                    .font(.caption)
                    .foregroundStyle(isPastDue(dueDate) ? .red : isScheduledToday ? .orange : .secondary)
                }

                if task.notes?.isEmpty == false {
                    Label("Has notes", systemImage: "doc.text")
                        .labelStyle(.iconOnly)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help("This task has notes")
                }

                // Subtask indicator
                if taskVM.hasSubtasks(task) {
                    let total = taskVM.subtaskCount(for: task)
                    let completed = taskVM.completedSubtaskCount(for: task)
                    HStack(spacing: 3) {
                        Image(systemName: "checklist")
                        Text("\(completed)/\(total)")
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("\(completed) of \(total) subtasks completed")
                }

                // Agent badge
                if task.createdByAgent {
                    Image(systemName: "cpu")
                        .font(.caption2)
                        .foregroundStyle(.purple)
                        .help("Created by agent")
                }

                if isRecurring {
                    HStack(spacing: 2) {
                        Image(systemName: "repeat")
                        Text(recurrenceType.displayName)
                    }
                    .font(.caption2)
                    .foregroundStyle(.blue)
                    .help("Recurring: \(recurrenceType.displayName)")
                }

                Spacer()

                // Quick "Do Today" button - LOW FRICTION for ADHD
                if isHovering && !isScheduledToday {
                    Button {
                        scheduleForToday()
                    } label: {
                        Label("Do Today", systemImage: "sun.max")
                            .font(.caption2)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .tint(.orange)
                    .help("Schedule this task for today")
                }
            }

            // Tags display
            if !taskTags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(taskTags.prefix(4), id: \.id) { tag in
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: tag.color ?? "#007AFF"))
                                .frame(width: 6, height: 6)
                            Text(tag.name ?? "")
                                .font(.caption2)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color(hex: tag.color ?? "#007AFF").opacity(0.15))
                        )
                    }
                    if taskTags.count > 4 {
                        Text("+\(taskTags.count - 4)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Subtasks display
            if taskVM.hasSubtasks(task) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(taskVM.subtasks(for: task), id: \.id) { subtask in
                        SubtaskCheckbox(subtask: subtask, taskVM: taskVM)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
        .frame(minHeight: 50)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(cardBackgroundColor)
                .shadow(color: .black.opacity(cardShadowOpacity), radius: cardShadowRadius, x: 0, y: isHovering ? 3 : 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(cardBorderColor, lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onTapGesture {
            taskVM.editingTask = task
        }
        .contextMenu {
            Button {
                taskVM.editingTask = task
            } label: {
                Label("Edit Task Details", systemImage: "pencil")
            }

            Button {
                taskVM.focusModeTask = task
            } label: {
                Label("Enter Focus Mode", systemImage: "target")
            }

            Divider()

            // Quick scheduling options - ADHD friendly with clear labels
            Section("Quick Schedule") {
                Button {
                    scheduleForToday()
                } label: {
                    Label("Schedule for Today", systemImage: "sun.max")
                }

                Button {
                    scheduleForTomorrow()
                } label: {
                    Label("Schedule for Tomorrow", systemImage: "sunrise")
                }

                Button {
                    scheduleForNextWeek()
                } label: {
                    Label("Schedule for Next Week", systemImage: "calendar.badge.plus")
                }

                if task.dueDate != nil {
                    Button {
                        task.dueDate = nil
                        try? viewContext.save()
                    } label: {
                        Label("Remove Due Date", systemImage: "calendar.badge.minus")
                    }
                }
            }

            Divider()

            Menu("Set Priority") {
                ForEach(TaskPriority.allCases, id: \.self) { priority in
                    Button {
                        taskVM.updateTask(task, priority: priority)
                    } label: {
                        HStack {
                            if priority != .none {
                                Circle()
                                    .fill(priority.color)
                                    .frame(width: 8, height: 8)
                            }
                            Text(priority.displayName)
                        }
                    }
                }
            }

            if let tagVM = tagVM {
                Menu("Tags") {
                    let allTags = tagVM.allTags()
                    if allTags.isEmpty {
                        Text("No tags created yet")
                    } else {
                        ForEach(allTags, id: \.id) { tag in
                            Button {
                                tagVM.toggleTag(tag, on: task)
                            } label: {
                                HStack {
                                    Circle()
                                        .fill(Color(hex: tag.color ?? "#007AFF"))
                                        .frame(width: 8, height: 8)
                                    Text(tag.name ?? "Tag")
                                    Spacer()
                                    if tagVM.hasTag(tag, on: task) {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Menu("Repeat") {
                ForEach(RecurrenceType.allCases, id: \.self) { type in
                    Button {
                        taskVM.setRecurrence(task, type: type)
                    } label: {
                        HStack {
                            if type != .none {
                                Image(systemName: "repeat")
                            }
                            Text(type.displayName)
                            Spacer()
                            if recurrenceType == type {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Menu("Move to Column") {
                ForEach(TaskStatus.allCases, id: \.self) { status in
                    if status.rawValue != task.status {
                        Button {
                            taskVM.moveTask(task, to: status)
                        } label: {
                            Label("Move to \(status.displayName)", systemImage: status == .done ? "checkmark.circle" : status == .inProgress ? "arrow.right.circle" : "circle")
                        }
                    }
                }
            }

            Divider()

            Button(role: .destructive) {
                taskVM.deleteTask(task)
            } label: {
                Label("Delete Task", systemImage: "trash")
            }
        }
    }

    // MARK: - Quick Scheduling Methods
    private func scheduleForToday() {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = 17
        components.minute = 0
        task.dueDate = calendar.date(from: components)
        try? viewContext.save()
    }

    private func scheduleForTomorrow() {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date())!
        var components = calendar.dateComponents([.year, .month, .day], from: tomorrow)
        components.hour = 17
        components.minute = 0
        task.dueDate = calendar.date(from: components)
        try? viewContext.save()
    }

    private func scheduleForNextWeek() {
        let calendar = Calendar.current
        let nextWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: Date())!
        var components = calendar.dateComponents([.year, .month, .day], from: nextWeek)
        components.hour = 17
        components.minute = 0
        task.dueDate = calendar.date(from: components)
        try? viewContext.save()
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter
    }()

    private func formatDate(_ date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }

    private func isPastDue(_ date: Date) -> Bool {
        date < Date()
    }
}

// MARK: - Subtask Checkbox
struct SubtaskCheckbox: View {
    @ObservedObject var subtask: Task
    @ObservedObject var taskVM: TaskViewModel

    private var isCompleted: Bool {
        subtask.status == TaskStatus.done.rawValue
    }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                toggleCompletion()
            } label: {
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(isCompleted ? .green : .secondary)
            }
            .buttonStyle(.plain)

            Text(subtask.title ?? "Untitled")
                .font(.caption)
                .strikethrough(isCompleted)
                .foregroundStyle(isCompleted ? .secondary : .primary)
                .lineLimit(1)

            Spacer()
        }
        .padding(.leading, 8)
    }

    private func toggleCompletion() {
        if isCompleted {
            taskVM.updateTask(subtask, status: .todo)
        } else {
            taskVM.completeTask(subtask)
        }
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let task = Task(context: context)
    task.id = UUID()
    task.title = "Sample task with a longer title that might wrap"
    task.priority = 3
    task.dueDate = Date()

    return TaskCard(task: task, taskVM: TaskViewModel(context: context), tagVM: TagViewModel(context: context))
        .frame(width: 320)
        .padding()
}
