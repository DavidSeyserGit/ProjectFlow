import SwiftUI
import UniformTypeIdentifiers
import CoreData

struct KanbanColumn: View {
    @ObservedObject var project: Project
    let status: TaskStatus
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?
    var filterTagIds: Set<UUID> = []
    @Environment(\.managedObjectContext) private var viewContext

    @State private var isAddingTask = false
    @State private var newTaskTitle = ""
    @State private var isTargeted = false
    @State private var isProcessingDrop = false

    // Use FetchRequest for proper Core Data observation
    @FetchRequest private var tasks: FetchedResults<Task>

    // Tasks are now filtered at Core Data level via predicate, so just return the fetch results
    private var filteredTasks: [Task] {
        Array(tasks)
    }

    init(project: Project, status: TaskStatus, taskVM: TaskViewModel, tagVM: TagViewModel? = nil, filterTagIds: Set<UUID> = []) {
        self.project = project
        self.status = status
        self.taskVM = taskVM
        self.tagVM = tagVM
        self.filterTagIds = filterTagIds

        // Build predicate - include tag filtering in Core Data query when possible
        var predicates: [NSPredicate] = [
            NSPredicate(format: "project == %@", project),
            NSPredicate(format: "status == %@", status.rawValue),
            NSPredicate(format: "parentTask == nil")
        ]

        // Move tag filtering to Core Data level for better performance
        if !filterTagIds.isEmpty {
            predicates.append(NSPredicate(format: "ANY tags.id IN %@", filterTagIds as CVarArg))
        }

        let request: NSFetchRequest<Task> = Task.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Task.order, ascending: true)]
        _tasks = FetchRequest(fetchRequest: request)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header - Clear column labeling
            HStack {
                Circle()
                    .fill(status.color)
                    .frame(width: 10, height: 10)

                Text(status.displayName)
                    .font(.headline)

                let taskCount = tasks.count
                Text("\(taskCount) task\(taskCount == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(.quaternary))

                Spacer()

                Button {
                    isAddingTask = true
                } label: {
                    Label("Add Task", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Add a new task to \(status.displayName)")
            }

            // Task list
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(filteredTasks, id: \.objectID) { task in
                        TaskCard(task: task, taskVM: taskVM, tagVM: tagVM)
                            .id("\(task.objectID)-\(task.status ?? "")")
                            .draggable(task.id?.uuidString ?? UUID().uuidString) {
                                TaskCard(task: task, taskVM: taskVM, tagVM: tagVM)
                                    .frame(width: 320)
                                    .opacity(0.8)
                            }
                    }

                    // Quick add
                    if isAddingTask {
                        QuickAddCard(
                            title: $newTaskTitle,
                            onSubmit: {
                                if !newTaskTitle.isEmpty {
                                    taskVM.createTask(in: project, title: newTaskTitle, status: status)
                                    newTaskTitle = ""
                                }
                                isAddingTask = false
                            },
                            onCancel: {
                                newTaskTitle = ""
                                isAddingTask = false
                            }
                        )
                    }
                }
            }
        }
        .padding()
        .frame(width: 360)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isTargeted ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.04))
        )
        .dropDestination(for: String.self) { items, _ in
            // Prevent multiple simultaneous drops
            guard !isProcessingDrop else { return false }

            guard let taskIdString = items.first,
                  !taskIdString.isEmpty,
                  let taskId = UUID(uuidString: taskIdString) else { return false }

            // Find the task and move it
            if let task = findTask(by: taskId) {
                // Only move if not already in this status
                if task.status != status.rawValue {
                    isProcessingDrop = true
                    taskVM.moveTask(task, to: status)
                    // Reset after a short delay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        isProcessingDrop = false
                    }
                }
                return true
            }
            return false
        } isTargeted: { targeted in
            withAnimation(.easeInOut(duration: 0.15)) {
                isTargeted = targeted
            }
        }
    }

    private func findTask(by id: UUID) -> Task? {
        let request: NSFetchRequest<Task> = Task.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try? viewContext.fetch(request).first
    }
}

struct QuickAddCard: View {
    @Binding var title: String
    let onSubmit: () -> Void
    let onCancel: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("New Task")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("What needs to be done?", text: $title)
                .textFieldStyle(.roundedBorder)
                .font(.body)
                .focused($isFocused)
                .onSubmit(onSubmit)
                .onExitCommand(perform: onCancel)

            HStack {
                Button {
                    onSubmit()
                } label: {
                    Label("Add Task", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(title.isEmpty)

                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                Spacer()

                Text("Press Enter to add")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.background)
                .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
        )
        .onAppear { isFocused = true }
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let request: NSFetchRequest<Project> = Project.fetchRequest()
    let projects = try! context.fetch(request)

    return KanbanColumn(
        project: projects.first!,
        status: .todo,
        taskVM: TaskViewModel(context: context)
    )
    .frame(height: 500)
    .padding()
}
