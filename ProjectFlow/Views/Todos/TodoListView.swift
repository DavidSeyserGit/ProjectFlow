import SwiftUI

struct TodoListView: View {
    @ObservedObject var project: Project
    @ObservedObject var taskVM: TaskViewModel
    var linkedProjects: [Project] = []

    @State private var newTaskTitle = ""
    @State private var showCompleted = true
    @FocusState private var isAddingTask: Bool

    private func tasks(for status: TaskStatus) -> [Task] {
        taskVM.tasks(for: project, status: status)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Quick add bar - clear call to action
            HStack(spacing: 12) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(.blue)
                    .font(.title3)

                TextField("Type a task and press Enter to add...", text: $newTaskTitle)
                    .textFieldStyle(.plain)
                    .focused($isAddingTask)
                    .onSubmit {
                        if !newTaskTitle.isEmpty {
                            taskVM.createTask(in: project, title: newTaskTitle, status: .todo)
                            newTaskTitle = ""
                        }
                    }

                if !newTaskTitle.isEmpty {
                    Button {
                        taskVM.createTask(in: project, title: newTaskTitle, status: .todo)
                        newTaskTitle = ""
                    } label: {
                        Label("Add", systemImage: "return")
                            .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding()
            .background(.ultraThinMaterial)

            Divider()

            // Task lists
            ScrollView {
                LazyVStack(spacing: 16, pinnedViews: .sectionHeaders) {
                    // To Do section
                    Section {
                        ForEach(tasks(for: .todo)) { task in
                            TodoRow(task: task, taskVM: taskVM)
                        }
                    } header: {
                        sectionHeader("To Do", count: tasks(for: .todo).count, color: .gray)
                    }

                    // In Progress section
                    Section {
                        ForEach(tasks(for: .inProgress)) { task in
                            TodoRow(task: task, taskVM: taskVM)
                        }
                    } header: {
                        sectionHeader("In Progress", count: tasks(for: .inProgress).count, color: .orange)
                    }

                    // Done section
                    if showCompleted {
                        Section {
                            ForEach(tasks(for: .done)) { task in
                                TodoRow(task: task, taskVM: taskVM)
                            }
                        } header: {
                            sectionHeader("Done", count: tasks(for: .done).count, color: .green, toggleable: true)
                        }
                    }
                }
                .padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sectionHeader(_ title: String, count: Int, color: Color, toggleable: Bool = false) -> some View {
        HStack {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)

            Text(title)
                .font(.headline)

            Text("\(count) task\(count == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(.quaternary))

            Spacer()

            if toggleable {
                Button {
                    withAnimation {
                        showCompleted.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(showCompleted ? "Hide" : "Show")
                            .font(.caption)
                        Image(systemName: showCompleted ? "chevron.up" : "chevron.down")
                            .font(.caption)
                    }
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(showCompleted ? "Hide completed tasks" : "Show completed tasks")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(.background)
    }
}

struct TodoRow: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.managedObjectContext) private var viewContext

    @State private var isHovering = false

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var isDone: Bool {
        status == .done
    }

    private var isScheduledToday: Bool {
        guard let due = task.dueDate else { return false }
        return Calendar.current.isDateInToday(due)
    }

    var body: some View {
        HStack(spacing: 12) {
            // Checkbox
            Button {
                let newStatus: TaskStatus = isDone ? .todo : .done
                taskVM.moveTask(task, to: newStatus)
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isDone ? .green : .secondary)
            }
            .buttonStyle(.plain)

            // Priority dot
            if priority != .none {
                Circle()
                    .fill(priority.color)
                    .frame(width: 6, height: 6)
            }

            // Title
            Text(task.title ?? "Untitled")
                .strikethrough(isDone)
                .foregroundStyle(isDone ? .secondary : .primary)

            Spacer()

            // Due date with "Today" badge
            if let dueDate = task.dueDate {
                if isScheduledToday {
                    Text("Today")
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.orange.opacity(0.15)))
                } else {
                    Text(formatDate(dueDate))
                        .font(.caption)
                        .foregroundStyle(isPastDue(dueDate) && !isDone ? .red : .secondary)
                }
            }

            // Quick "Do Today" button when hovering (low friction)
            if isHovering && !isScheduledToday && !isDone {
                Button {
                    scheduleForToday()
                } label: {
                    Image(systemName: "sun.max")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .tint(.orange)
                .help("Schedule for today")
            }

            // Actions (shown on hover)
            if isHovering {
                Button {
                    taskVM.editingTask = task
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Button {
                    taskVM.deleteTask(task)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isScheduledToday ? Color.orange.opacity(0.08) : (isHovering ? Color.accentColor.opacity(0.05) : Color.clear))
        )
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture(count: 2) {
            taskVM.editingTask = task
        }
        .contextMenu {
            // Quick scheduling options - ADHD friendly
            Section("Schedule") {
                Button {
                    scheduleForToday()
                } label: {
                    Label("Do Today", systemImage: "sun.max")
                }

                Button {
                    scheduleForTomorrow()
                } label: {
                    Label("Tomorrow", systemImage: "sunrise")
                }

                Button {
                    scheduleForNextWeek()
                } label: {
                    Label("Next Week", systemImage: "calendar.badge.plus")
                }

                if task.dueDate != nil {
                    Button {
                        task.dueDate = nil
                        try? viewContext.save()
                    } label: {
                        Label("Remove Date", systemImage: "calendar.badge.minus")
                    }
                }
            }

            Divider()

            Menu("Move to") {
                ForEach(TaskStatus.allCases, id: \.self) { s in
                    if s != status {
                        Button(s.displayName) {
                            taskVM.moveTask(task, to: s)
                        }
                    }
                }
            }

            Menu("Priority") {
                ForEach(TaskPriority.allCases, id: \.self) { p in
                    Button(p.displayName) {
                        taskVM.updateTask(task, priority: p)
                    }
                }
            }

            Divider()

            Button("Delete", role: .destructive) {
                taskVM.deleteTask(task)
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

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter.string(from: date)
    }

    private func isPastDue(_ date: Date) -> Bool {
        date < Date()
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let request: NSFetchRequest<Project> = Project.fetchRequest()
    let projects = try! context.fetch(request)

    return TodoListView(
        project: projects.first!,
        taskVM: TaskViewModel(context: context)
    )
    .frame(width: 500, height: 600)
}
