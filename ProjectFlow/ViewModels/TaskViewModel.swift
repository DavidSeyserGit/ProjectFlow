import SwiftUI
import CoreData

enum TaskStatus: String, CaseIterable {
    case todo = "todo"
    case inProgress = "inProgress"
    case done = "done"

    var displayName: String {
        switch self {
        case .todo: return "To Do"
        case .inProgress: return "In Progress"
        case .done: return "Done"
        }
    }

    var color: Color {
        switch self {
        case .todo: return .gray
        case .inProgress: return .orange
        case .done: return .green
        }
    }
}

enum TaskPriority: Int16, CaseIterable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3

    var displayName: String {
        switch self {
        case .none: return "None"
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    var color: Color {
        switch self {
        case .none: return .clear
        case .low: return .blue
        case .medium: return .yellow
        case .high: return .red
        }
    }

    var hexColor: String {
        switch self {
        case .none: return "#8E8E93"  // Gray
        case .low: return "#007AFF"   // Blue
        case .medium: return "#FFCC00" // Yellow
        case .high: return "#FF3B30"  // Red
        }
    }
}

enum RecurrenceType: String, CaseIterable {
    case none = "none"
    case daily = "daily"
    case weekly = "weekly"
    case biweekly = "biweekly"
    case monthly = "monthly"

    var displayName: String {
        switch self {
        case .none: return "No Repeat"
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .biweekly: return "Every 2 Weeks"
        case .monthly: return "Monthly"
        }
    }

    var icon: String {
        switch self {
        case .none: return "arrow.forward"
        case .daily: return "repeat"
        case .weekly: return "repeat"
        case .biweekly: return "repeat"
        case .monthly: return "repeat"
        }
    }

    func nextDate(from date: Date, interval: Int = 1) -> Date {
        let calendar = Calendar.current
        switch self {
        case .none:
            return date
        case .daily:
            return calendar.date(byAdding: .day, value: interval, to: date) ?? date
        case .weekly:
            return calendar.date(byAdding: .weekOfYear, value: interval, to: date) ?? date
        case .biweekly:
            return calendar.date(byAdding: .weekOfYear, value: 2 * interval, to: date) ?? date
        case .monthly:
            return calendar.date(byAdding: .month, value: interval, to: date) ?? date
        }
    }
}

@MainActor
class TaskViewModel: ObservableObject {
    @Published var editingTask: Task?
    @Published var focusModeTask: Task?

    private let viewContext: NSManagedObjectContext

    // Track recent moves to prevent duplicates
    private var recentMoves: [UUID: Date] = [:]
    private let moveCooldown: TimeInterval = 0.5

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.viewContext = context
    }

    func createTask(in project: Project, title: String, status: TaskStatus = .todo) {
        let task = Task(context: viewContext)
        task.id = UUID()
        task.title = title
        task.status = status.rawValue
        task.priority = 0
        task.order = nextOrder(for: project, status: status)
        task.project = project

        save()
    }

    func updateTask(_ task: Task, title: String? = nil, notes: String? = nil,
                    status: TaskStatus? = nil, priority: TaskPriority? = nil,
                    startDate: Date? = nil, dueDate: Date? = nil) {
        if let title = title { task.title = title }
        if let notes = notes { task.notes = notes }
        if let status = status { task.status = status.rawValue }
        if let priority = priority { task.priority = priority.rawValue }
        task.startDate = startDate
        task.dueDate = dueDate

        save()
    }

    func moveTask(_ task: Task, to status: TaskStatus, at index: Int? = nil) {
        // Guard against moving to same status
        guard task.status != status.rawValue else { return }

        // Guard against duplicate moves (cooldown)
        if let taskId = task.id {
            if let lastMove = recentMoves[taskId],
               Date().timeIntervalSince(lastMove) < moveCooldown {
                return // Skip - too soon after last move
            }
            recentMoves[taskId] = Date()

            // Clean up old entries
            let now = Date()
            recentMoves = recentMoves.filter { now.timeIntervalSince($0.value) < 5.0 }
        }

        task.status = status.rawValue

        if let index = index, let project = task.project {
            reorderTasks(in: project, status: status, movedTask: task, toIndex: index)
        } else if let project = task.project {
            // Set order to end of column if no index specified
            task.order = nextOrder(for: project, status: status)
        }

        save()
    }

    func deleteTask(_ task: Task) {
        viewContext.delete(task)
        save()
    }

    func deleteTasks(_ tasks: [Task]) {
        for task in tasks {
            viewContext.delete(task)
        }
        save()
    }

    /// Complete a task - if recurring, creates the next occurrence
    func completeTask(_ task: Task) {
        let wasRecurring = isRecurring(task)

        // Mark as done
        task.status = TaskStatus.done.rawValue
        save()

        // If recurring, create next occurrence
        if wasRecurring {
            createNextOccurrence(for: task)
        }
    }

    /// Check if a task is recurring
    func isRecurring(_ task: Task) -> Bool {
        guard let typeString = task.recurrenceType else { return false }
        let type = RecurrenceType(rawValue: typeString) ?? .none
        return type != .none
    }

    /// Get recurrence type for a task
    func recurrenceType(for task: Task) -> RecurrenceType {
        guard let typeString = task.recurrenceType else { return .none }
        return RecurrenceType(rawValue: typeString) ?? .none
    }

    /// Set recurrence for a task
    func setRecurrence(_ task: Task, type: RecurrenceType, interval: Int = 1, endDate: Date? = nil) {
        task.recurrenceType = type.rawValue
        task.recurrenceInterval = Int16(interval)
        task.recurrenceEndDate = endDate
        save()
    }

    /// Create the next occurrence of a recurring task
    private func createNextOccurrence(for task: Task) {
        guard let project = task.project,
              let typeString = task.recurrenceType,
              let type = RecurrenceType(rawValue: typeString),
              type != .none else { return }

        let interval = Int(task.recurrenceInterval)

        // Check if we've passed the end date
        if let endDate = task.recurrenceEndDate {
            let nextDueDate = type.nextDate(from: task.dueDate ?? Date(), interval: interval)
            if nextDueDate > endDate {
                return // Don't create more occurrences
            }
        }

        // Create new task
        let newTask = Task(context: viewContext)
        newTask.id = UUID()
        newTask.title = task.title
        newTask.notes = task.notes
        newTask.status = TaskStatus.todo.rawValue
        newTask.priority = task.priority
        newTask.order = nextOrder(for: project, status: .todo)
        newTask.project = project

        // Copy recurrence settings
        newTask.recurrenceType = task.recurrenceType
        newTask.recurrenceInterval = task.recurrenceInterval
        newTask.recurrenceEndDate = task.recurrenceEndDate

        // Calculate next dates
        if let dueDate = task.dueDate {
            newTask.dueDate = type.nextDate(from: dueDate, interval: interval)
        } else {
            newTask.dueDate = type.nextDate(from: Date(), interval: interval)
        }

        if let startDate = task.startDate {
            newTask.startDate = type.nextDate(from: startDate, interval: interval)
        }

        // Copy tags
        if let tags = task.tags as? Set<Tag> {
            for tag in tags {
                newTask.mutableSetValue(forKey: "tags").add(tag)
            }
        }

        save()
    }

    func tasks(for project: Project, status: TaskStatus) -> [Task] {
        let tasks = (project.tasks as? Set<Task>) ?? []
        return tasks
            .filter { $0.status == status.rawValue }
            .sorted { $0.order < $1.order }
    }

    /// Get only root-level tasks (no parent) for a project and status
    func rootTasks(for project: Project, status: TaskStatus) -> [Task] {
        let tasks = (project.tasks as? Set<Task>) ?? []
        return tasks
            .filter { $0.status == status.rawValue && $0.parentTask == nil }
            .sorted { $0.order < $1.order }
    }

    /// Get all root-level tasks (no parent) for a project
    func allRootTasks(for project: Project) -> [Task] {
        let tasks = (project.tasks as? Set<Task>) ?? []
        return tasks
            .filter { $0.parentTask == nil }
            .sorted { ($0.status ?? "") < ($1.status ?? "") || $0.order < $1.order }
    }

    // MARK: - Subtask Methods

    /// Create a subtask under a parent task
    func createSubtask(in parentTask: Task, title: String, status: TaskStatus = .todo) {
        let subtask = Task(context: viewContext)
        subtask.id = UUID()
        subtask.title = title
        subtask.status = status.rawValue
        subtask.priority = 0
        subtask.order = nextSubtaskOrder(for: parentTask)
        subtask.parentTask = parentTask
        subtask.project = parentTask.project // Inherit project from parent

        save()
    }

    /// Get subtasks for a task, sorted by order
    func subtasks(for task: Task) -> [Task] {
        guard let subtasks = task.subtasks as? Set<Task> else { return [] }
        return subtasks.sorted { $0.order < $1.order }
    }

    /// Check if a task has subtasks
    func hasSubtasks(_ task: Task) -> Bool {
        guard let subtasks = task.subtasks as? Set<Task> else { return false }
        return !subtasks.isEmpty
    }

    /// Get the count of subtasks
    func subtaskCount(for task: Task) -> Int {
        guard let subtasks = task.subtasks as? Set<Task> else { return 0 }
        return subtasks.count
    }

    /// Get count of completed subtasks
    func completedSubtaskCount(for task: Task) -> Int {
        guard let subtasks = task.subtasks as? Set<Task> else { return 0 }
        return subtasks.filter { $0.status == TaskStatus.done.rawValue }.count
    }

    /// Promote a subtask to a regular task (remove parent)
    func promoteToTask(_ subtask: Task) {
        subtask.parentTask = nil
        if let project = subtask.project {
            let status = TaskStatus(rawValue: subtask.status ?? "todo") ?? .todo
            subtask.order = nextOrder(for: project, status: status)
        }
        save()
    }

    /// Move a task to become a subtask of another task
    func makeSubtask(_ task: Task, of parentTask: Task) {
        // Prevent circular references
        guard task != parentTask else { return }
        guard !isDescendant(parentTask, of: task) else { return }

        task.parentTask = parentTask
        task.order = nextSubtaskOrder(for: parentTask)
        save()
    }

    /// Check if potentialDescendant is a descendant of task
    private func isDescendant(_ potentialDescendant: Task, of task: Task) -> Bool {
        var current: Task? = potentialDescendant
        while let parent = current?.parentTask {
            if parent == task { return true }
            current = parent
        }
        return false
    }

    /// Get the next order value for subtasks
    private func nextSubtaskOrder(for parentTask: Task) -> Int32 {
        let existingSubtasks = subtasks(for: parentTask)
        return (existingSubtasks.last?.order ?? -1) + 1
    }

    private func nextOrder(for project: Project, status: TaskStatus) -> Int32 {
        let existingTasks = tasks(for: project, status: status)
        return (existingTasks.last?.order ?? -1) + 1
    }

    private func reorderTasks(in project: Project, status: TaskStatus, movedTask: Task, toIndex: Int) {
        var tasksInColumn = tasks(for: project, status: status).filter { $0 != movedTask }
        tasksInColumn.insert(movedTask, at: min(toIndex, tasksInColumn.count))

        for (index, task) in tasksInColumn.enumerated() {
            task.order = Int32(index)
        }
    }

    private func save() {
        do {
            try viewContext.save()
        } catch {
            print("Error saving: \(error)")
        }
    }
}
