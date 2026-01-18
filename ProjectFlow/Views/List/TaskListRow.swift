import SwiftUI

struct TaskListRow: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?
    let indentLevel: Int
    @Binding var expandedTasks: Set<UUID>
    var isSelectMode: Bool = false
    @Binding var selectedTasks: Set<UUID>

    @State private var isHovering = false
    @State private var isEditing = false
    @State private var editedTitle = ""

    private var isSelected: Bool {
        guard let id = task.id else { return false }
        return selectedTasks.contains(id)
    }

    private var isCompleted: Bool {
        task.status == TaskStatus.done.rawValue
    }

    private var hasSubtasks: Bool {
        taskVM.hasSubtasks(task)
    }

    private var isExpanded: Bool {
        guard let id = task.id else { return false }
        return expandedTasks.contains(id)
    }

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    var body: some View {
        VStack(spacing: 0) {
            // Main row
            HStack(spacing: 8) {
                // Indent spacer
                if indentLevel > 0 {
                    Color.clear
                        .frame(width: CGFloat(indentLevel) * 20)
                }

                // Selection checkbox (in select mode)
                if isSelectMode {
                    Button {
                        toggleSelection()
                    } label: {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? .blue : .secondary)
                            .font(.body)
                    }
                    .buttonStyle(.plain)
                }

                // Expand/collapse button for tasks with subtasks
                if hasSubtasks {
                    Button {
                        toggleExpanded()
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 24)
                }

                // Checkbox (hidden in select mode)
                if !isSelectMode {
                    Button {
                        toggleCompletion()
                    } label: {
                        Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isCompleted ? .green : .secondary)
                            .font(.body)
                    }
                    .buttonStyle(.plain)
                }

                // Priority indicator
                if priority != .none {
                    Circle()
                        .fill(priority.color)
                        .frame(width: 8, height: 8)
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
                        .strikethrough(isCompleted)
                        .foregroundStyle(isCompleted ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture(count: 2) {
                            editedTitle = task.title ?? ""
                            isEditing = true
                        }
                }

                // Metadata indicators
                HStack(spacing: 6) {
                    // Subtask count
                    if hasSubtasks {
                        let total = taskVM.subtaskCount(for: task)
                        let completed = taskVM.completedSubtaskCount(for: task)
                        Text("\(completed)/\(total)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(.quaternary))
                    }

                    // Agent badge
                    if task.createdByAgent {
                        Image(systemName: "cpu")
                            .font(.caption2)
                            .foregroundStyle(.purple)
                    }

                    // Due date
                    if let dueDate = task.dueDate {
                        HStack(spacing: 2) {
                            Image(systemName: "calendar")
                            Text(formatDate(dueDate))
                        }
                        .font(.caption2)
                        .foregroundStyle(isPastDue(dueDate) ? .red : .secondary)
                    }

                    // Status pill
                    if let status = TaskStatus(rawValue: task.status ?? "todo") {
                        Text(status.displayName)
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(status.color.opacity(0.2)))
                            .foregroundStyle(status.color)
                    }
                }

                // Edit button on hover
                if isHovering {
                    Button {
                        taskVM.editingTask = task
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(isHovering ? Color.primary.opacity(0.04) : Color.clear)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovering = hovering
            }
            .onTapGesture {
                if isSelectMode {
                    toggleSelection()
                } else {
                    taskVM.editingTask = task
                }
            }

            // Subtasks (if expanded)
            if hasSubtasks && isExpanded {
                ForEach(taskVM.subtasks(for: task), id: \.id) { subtask in
                    TaskListRow(
                        task: subtask,
                        taskVM: taskVM,
                        tagVM: tagVM,
                        indentLevel: indentLevel + 1,
                        expandedTasks: $expandedTasks,
                        isSelectMode: isSelectMode,
                        selectedTasks: $selectedTasks
                    )
                }
            }
        }
    }

    private func toggleExpanded() {
        guard let id = task.id else { return }
        if expandedTasks.contains(id) {
            expandedTasks.remove(id)
        } else {
            expandedTasks.insert(id)
        }
    }

    private func toggleSelection() {
        guard let id = task.id else { return }
        if selectedTasks.contains(id) {
            selectedTasks.remove(id)
        } else {
            selectedTasks.insert(id)
        }
    }

    private func toggleCompletion() {
        if isCompleted {
            taskVM.updateTask(task, status: .todo)
        } else {
            taskVM.completeTask(task)
        }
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
        date < Date() && !isCompleted
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let task = Task(context: context)
    task.id = UUID()
    task.title = "Sample task"
    task.status = "todo"
    task.priority = 2

    return TaskListRow(
        task: task,
        taskVM: TaskViewModel(context: context),
        indentLevel: 0,
        expandedTasks: .constant([]),
        selectedTasks: .constant([])
    )
    .padding()
}
