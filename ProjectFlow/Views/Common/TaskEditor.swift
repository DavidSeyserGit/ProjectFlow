import SwiftUI

struct TaskEditor: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var priority: TaskPriority = .none
    @State private var status: TaskStatus = .todo
    @State private var hasStartDate = false
    @State private var startDate = Date()
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @State private var recurrence: RecurrenceType = .none
    @State private var newSubtaskTitle: String = ""
    @State private var isAddingSubtask: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Edit Task")
                    .font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()

            Divider()

            // Content
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Title
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Title")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("Task title", text: $title)
                            .textFieldStyle(.roundedBorder)
                    }

                    // Status & Priority
                    HStack(spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Status")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("Status", selection: $status) {
                                ForEach(TaskStatus.allCases, id: \.self) { s in
                                    Text(s.displayName).tag(s)
                                }
                            }
                            .labelsHidden()
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Priority")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("Priority", selection: $priority) {
                                ForEach(TaskPriority.allCases, id: \.self) { p in
                                    HStack {
                                        if p != .none {
                                            Circle()
                                                .fill(p.color)
                                                .frame(width: 8, height: 8)
                                        }
                                        Text(p.displayName)
                                    }
                                    .tag(p)
                                }
                            }
                            .labelsHidden()
                        }
                    }

                    // Dates
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $hasStartDate) {
                            HStack {
                                Image(systemName: "play.circle")
                                Text("Start Date")
                            }
                        }

                        if hasStartDate {
                            DatePicker("Start", selection: $startDate, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                        }

                        Toggle(isOn: $hasDueDate) {
                            HStack {
                                Image(systemName: "flag")
                                Text("Due Date")
                            }
                        }

                        if hasDueDate {
                            DatePicker("Due", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                        }
                    }

                    // Recurrence
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Repeat")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Picker("Repeat", selection: $recurrence) {
                            ForEach(RecurrenceType.allCases, id: \.self) { type in
                                HStack {
                                    if type != .none {
                                        Image(systemName: "repeat")
                                    }
                                    Text(type.displayName)
                                }
                                .tag(type)
                            }
                        }
                        .labelsHidden()

                        if recurrence != .none {
                            Text("A new task will be created when this one is completed")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // Subtasks
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Subtasks")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Spacer()

                            let total = taskVM.subtaskCount(for: task)
                            let completed = taskVM.completedSubtaskCount(for: task)
                            if total > 0 {
                                Text("\(completed)/\(total)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        // Existing subtasks
                        let subtasks = taskVM.subtasks(for: task)
                        if !subtasks.isEmpty {
                            VStack(spacing: 4) {
                                ForEach(subtasks, id: \.id) { subtask in
                                    SubtaskRow(subtask: subtask, taskVM: taskVM)
                                }
                            }
                        }

                        // Add subtask
                        if isAddingSubtask {
                            HStack(spacing: 8) {
                                Image(systemName: "circle")
                                    .foregroundStyle(.secondary)
                                    .font(.caption)

                                TextField("Subtask title", text: $newSubtaskTitle)
                                    .textFieldStyle(.plain)
                                    .onSubmit {
                                        if !newSubtaskTitle.isEmpty {
                                            taskVM.createSubtask(in: task, title: newSubtaskTitle)
                                            newSubtaskTitle = ""
                                        }
                                    }
                                    .onExitCommand {
                                        isAddingSubtask = false
                                        newSubtaskTitle = ""
                                    }

                                Button {
                                    if !newSubtaskTitle.isEmpty {
                                        taskVM.createSubtask(in: task, title: newSubtaskTitle)
                                        newSubtaskTitle = ""
                                    }
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                }
                                .buttonStyle(.plain)
                                .disabled(newSubtaskTitle.isEmpty)
                            }
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.secondary.opacity(0.3))
                            )
                        }

                        Button {
                            isAddingSubtask = true
                        } label: {
                            Label("Add Subtask", systemImage: "plus")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    // Notes
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notes")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextEditor(text: $notes)
                            .font(.body)
                            .frame(minHeight: 100)
                            .padding(4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.secondary.opacity(0.3))
                            )
                    }
                }
                .padding()
            }

            Divider()

            // Footer
            HStack {
                Button("Delete", role: .destructive) {
                    taskVM.deleteTask(task)
                    dismiss()
                }

                Spacer()

                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    saveChanges()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 400, height: 600)
        .onAppear {
            loadTask()
        }
    }

    private func loadTask() {
        title = task.title ?? ""
        notes = task.notes ?? ""
        priority = TaskPriority(rawValue: task.priority) ?? .none
        status = TaskStatus(rawValue: task.status ?? "todo") ?? .todo
        hasStartDate = task.startDate != nil
        startDate = task.startDate ?? Date()
        hasDueDate = task.dueDate != nil
        dueDate = task.dueDate ?? Date()
        recurrence = taskVM.recurrenceType(for: task)
    }

    private func saveChanges() {
        taskVM.updateTask(
            task,
            title: title,
            notes: notes,
            status: status,
            priority: priority,
            startDate: hasStartDate ? startDate : nil,
            dueDate: hasDueDate ? dueDate : nil
        )
        taskVM.setRecurrence(task, type: recurrence)
    }
}

// MARK: - Subtask Row

struct SubtaskRow: View {
    @ObservedObject var subtask: Task
    @ObservedObject var taskVM: TaskViewModel

    @State private var isEditing = false
    @State private var editedTitle = ""

    private var isCompleted: Bool {
        subtask.status == TaskStatus.done.rawValue
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                toggleCompletion()
            } label: {
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isCompleted ? .green : .secondary)
                    .font(.caption)
            }
            .buttonStyle(.plain)

            if isEditing {
                TextField("Subtask", text: $editedTitle)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        if !editedTitle.isEmpty {
                            taskVM.updateTask(subtask, title: editedTitle)
                        }
                        isEditing = false
                    }
                    .onExitCommand {
                        isEditing = false
                    }
            } else {
                Text(subtask.title ?? "")
                    .font(.callout)
                    .strikethrough(isCompleted)
                    .foregroundStyle(isCompleted ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onTapGesture(count: 2) {
                        editedTitle = subtask.title ?? ""
                        isEditing = true
                    }
            }

            if subtask.createdByAgent {
                Image(systemName: "cpu")
                    .font(.caption2)
                    .foregroundStyle(.purple)
            }

            Button {
                taskVM.deleteTask(subtask)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(0.6)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.primary.opacity(0.03))
        )
    }

    private func toggleCompletion() {
        let newStatus: TaskStatus = isCompleted ? .todo : .done
        taskVM.updateTask(subtask, status: newStatus)
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let task = Task(context: context)
    task.id = UUID()
    task.title = "Sample task"
    task.notes = "Some notes here"
    task.priority = 2

    return TaskEditor(task: task, taskVM: TaskViewModel(context: context))
}
