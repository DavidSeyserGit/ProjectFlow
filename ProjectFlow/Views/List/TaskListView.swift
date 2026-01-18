import SwiftUI
import CoreData

struct TaskListView: View {
    @ObservedObject var project: Project
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?

    @State private var expandedTasks: Set<UUID> = []
    @State private var filterStatus: TaskStatus? = nil
    @State private var showCompleted = true
    @State private var isAddingTask = false
    @State private var newTaskTitle = ""
    @State private var isSelectMode = false
    @State private var selectedTasks: Set<UUID> = []
    @State private var showDeleteConfirmation = false

    @FetchRequest private var tasks: FetchedResults<Task>

    init(project: Project, taskVM: TaskViewModel, tagVM: TagViewModel? = nil) {
        self.project = project
        self.taskVM = taskVM
        self.tagVM = tagVM

        // Fetch root tasks (no parent) for this project
        let request: NSFetchRequest<Task> = Task.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            NSPredicate(format: "project == %@", project),
            NSPredicate(format: "parentTask == nil")
        ])
        request.sortDescriptors = [
            NSSortDescriptor(keyPath: \Task.status, ascending: true),
            NSSortDescriptor(keyPath: \Task.order, ascending: true)
        ]
        _tasks = FetchRequest(fetchRequest: request)
    }

    private var filteredTasks: [Task] {
        var result = Array(tasks)

        // Filter by status if selected
        if let status = filterStatus {
            result = result.filter { $0.status == status.rawValue }
        }

        // Hide completed if toggle is off
        if !showCompleted {
            result = result.filter { $0.status != TaskStatus.done.rawValue }
        }

        return result
    }

    private var tasksByStatus: [(status: TaskStatus, tasks: [Task])] {
        let grouped = Dictionary(grouping: filteredTasks) { task -> TaskStatus in
            TaskStatus(rawValue: task.status ?? "todo") ?? .todo
        }

        return TaskStatus.allCases.compactMap { status in
            guard let tasks = grouped[status], !tasks.isEmpty else { return nil }
            return (status: status, tasks: tasks)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Filter bar
            HStack(spacing: 12) {
                // Status filter
                Picker("Status", selection: $filterStatus) {
                    Text("All").tag(nil as TaskStatus?)
                    ForEach(TaskStatus.allCases, id: \.self) { status in
                        Text(status.displayName).tag(status as TaskStatus?)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)

                Spacer()

                // Show completed toggle
                Toggle("Show Completed", isOn: $showCompleted)
                    .toggleStyle(.checkbox)

                // Task count
                Text("\(filteredTasks.count) tasks")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                // Select mode toggle
                Button {
                    isSelectMode.toggle()
                    if !isSelectMode {
                        selectedTasks.removeAll()
                    }
                } label: {
                    Label(isSelectMode ? "Done" : "Select", systemImage: isSelectMode ? "checkmark" : "checklist.checked")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding()
            .background(Color.primary.opacity(0.02))

            // Selection action bar
            if isSelectMode && !selectedTasks.isEmpty {
                HStack(spacing: 12) {
                    Text("\(selectedTasks.count) selected")
                        .font(.headline)

                    Spacer()

                    Button("Select All") {
                        for task in filteredTasks {
                            if let id = task.id {
                                selectedTasks.insert(id)
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Deselect All") {
                        selectedTasks.removeAll()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Delete Selected", role: .destructive) {
                        showDeleteConfirmation = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.small)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.1))
            }

            Divider()

            // Task list
            if filteredTasks.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "checklist")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No tasks")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text("Add a task to get started")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(tasksByStatus, id: \.status) { group in
                            Section {
                                ForEach(group.tasks, id: \.id) { task in
                                    TaskListRow(
                                        task: task,
                                        taskVM: taskVM,
                                        tagVM: tagVM,
                                        indentLevel: 0,
                                        expandedTasks: $expandedTasks,
                                        isSelectMode: isSelectMode,
                                        selectedTasks: $selectedTasks
                                    )
                                    Divider()
                                        .padding(.leading, 56)
                                }
                            } header: {
                                HStack {
                                    Circle()
                                        .fill(group.status.color)
                                        .frame(width: 8, height: 8)
                                    Text(group.status.displayName)
                                        .font(.headline)
                                    Text("\(group.tasks.count)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(.quaternary))
                                    Spacer()
                                }
                                .padding(.horizontal)
                                .padding(.vertical, 8)
                                .background(.background)
                            }
                        }
                    }
                }
            }

            Divider()

            // Quick add
            HStack(spacing: 12) {
                Image(systemName: "plus.circle")
                    .foregroundStyle(.secondary)

                if isAddingTask {
                    TextField("New task title", text: $newTaskTitle)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            addTask()
                        }
                        .onExitCommand {
                            isAddingTask = false
                            newTaskTitle = ""
                        }

                    Button("Add") {
                        addTask()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(newTaskTitle.isEmpty)

                    Button("Cancel") {
                        isAddingTask = false
                        newTaskTitle = ""
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Button("Add Task") {
                        isAddingTask = true
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding()
            .background(Color.primary.opacity(0.02))
        }
        .confirmationDialog(
            "Delete \(selectedTasks.count) tasks?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                deleteSelectedTasks()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This action cannot be undone.")
        }
    }

    private func deleteSelectedTasks() {
        let tasksToDelete = tasks.filter { task in
            guard let id = task.id else { return false }
            return selectedTasks.contains(id)
        }
        taskVM.deleteTasks(Array(tasksToDelete))
        selectedTasks.removeAll()
        isSelectMode = false
    }

    private func addTask() {
        if !newTaskTitle.isEmpty {
            let status = filterStatus ?? .todo
            taskVM.createTask(in: project, title: newTaskTitle, status: status)
            newTaskTitle = ""
            isAddingTask = false
        }
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let project = Project(context: context)
    project.id = UUID()
    project.name = "Test Project"

    let task1 = Task(context: context)
    task1.id = UUID()
    task1.title = "First task"
    task1.status = "todo"
    task1.project = project

    let task2 = Task(context: context)
    task2.id = UUID()
    task2.title = "Second task with subtasks"
    task2.status = "inProgress"
    task2.project = project

    let subtask = Task(context: context)
    subtask.id = UUID()
    subtask.title = "A subtask"
    subtask.status = "todo"
    subtask.project = project
    subtask.parentTask = task2

    return TaskListView(project: project, taskVM: TaskViewModel(context: context))
}
