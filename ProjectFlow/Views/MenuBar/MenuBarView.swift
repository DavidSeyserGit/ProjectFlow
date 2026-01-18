import SwiftUI
import CoreData

struct MenuBarLabel: View {
    @Environment(\.managedObjectContext) private var viewContext

    // Exclude tasks from thesis supervision projects
    @FetchRequest(
        sortDescriptors: [],
        predicate: NSPredicate(format: "status != %@ AND (project == nil OR project.projectType != %@)", "done", "thesis_supervision")
    )
    private var openTasks: FetchedResults<Task>

    @FetchRequest(
        sortDescriptors: [],
        predicate: NSPredicate(format: "dueDate <= %@ AND status != %@ AND (project == nil OR project.projectType != %@)", Date() as NSDate, "done", "thesis_supervision")
    )
    private var overdueTasks: FetchedResults<Task>

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "checkmark.circle")
            Text("\(openTasks.count)")
                .font(.caption)
                .monospacedDigit()

            if !overdueTasks.isEmpty {
                Circle()
                    .fill(.red)
                    .frame(width: 6, height: 6)
            }
        }
    }
}

struct MenuBarView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.openWindow) private var openWindow

    // Exclude tasks from thesis supervision projects
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Task.dueDate, ascending: true)],
        predicate: NSPredicate(format: "status != %@ AND (project == nil OR project.projectType != %@)", "done", "thesis_supervision")
    )
    private var openTasks: FetchedResults<Task>

    @State private var quickTaskTitle = ""
    @FocusState private var isQuickAddFocused: Bool

    private var todayTasks: [Task] {
        let calendar = Calendar.current
        return openTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return calendar.isDateInToday(due)
        }
    }

    private var overdueTasks: [Task] {
        openTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due < Date() && !Calendar.current.isDateInToday(due)
        }
    }

    private var upcomingTasks: [Task] {
        let calendar = Calendar.current
        return openTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due > Date() && !calendar.isDateInToday(due)
        }.prefix(5).map { $0 }
    }

    private var unscheduledTasks: [Task] {
        openTasks.filter { $0.dueDate == nil }.prefix(3).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Quick add
            HStack {
                Image(systemName: "plus.circle")
                    .foregroundStyle(.secondary)
                TextField("Quick add task...", text: $quickTaskTitle)
                    .textFieldStyle(.plain)
                    .focused($isQuickAddFocused)
                    .onSubmit(addQuickTask)
            }
            .padding(12)
            .background(.ultraThinMaterial)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Overdue
                    if !overdueTasks.isEmpty {
                        taskSection("Overdue", tasks: overdueTasks, color: .red)
                    }

                    // Today
                    if !todayTasks.isEmpty {
                        taskSection("Today", tasks: todayTasks, color: .orange)
                    }

                    // Upcoming
                    if !upcomingTasks.isEmpty {
                        taskSection("Upcoming", tasks: upcomingTasks, color: .blue)
                    }

                    // No dates
                    if !unscheduledTasks.isEmpty {
                        taskSection("No date", tasks: unscheduledTasks, color: .gray)
                    }

                    if openTasks.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "checkmark.circle")
                                .font(.largeTitle)
                                .foregroundStyle(.green)
                            Text("All caught up!")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: 300)

            Divider()

            // Footer
            HStack {
                Button("Open ProjectFlow") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let window = NSApp.windows.first(where: { $0.title == "ProjectFlow" || $0.identifier?.rawValue == "main" }) {
                        window.makeKeyAndOrderFront(nil)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)

                Spacer()

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(12)
        }
        .frame(width: 280)
    }

    private func taskSection(_ title: String, tasks: [Task], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            ForEach(tasks) { task in
                MenuBarTaskRow(task: task)
            }
        }
    }

    private func addQuickTask() {
        guard !quickTaskTitle.isEmpty else { return }

        let task = Task(context: viewContext)
        task.id = UUID()
        task.title = quickTaskTitle
        task.status = "todo"
        task.priority = 0

        // Assign to first project or create inbox
        let projectRequest: NSFetchRequest<Project> = Project.fetchRequest()
        projectRequest.fetchLimit = 1
        if let project = try? viewContext.fetch(projectRequest).first {
            task.project = project
        }

        try? viewContext.save()
        quickTaskTitle = ""
    }
}

struct MenuBarTaskRow: View {
    @ObservedObject var task: Task
    @Environment(\.managedObjectContext) private var viewContext

    var body: some View {
        HStack(spacing: 8) {
            Button {
                task.status = "done"
                try? viewContext.save()
            } label: {
                Image(systemName: "circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Text(task.title ?? "Untitled")
                .font(.callout)
                .lineLimit(1)

            Spacer()

            if let due = task.dueDate {
                Text(formatDate(due))
                    .font(.caption2)
                    .foregroundStyle(due < Date() ? .red : .secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(date) {
            formatter.dateFormat = "h:mm a"
        } else {
            formatter.dateFormat = "MMM d"
        }
        return formatter.string(from: date)
    }
}

#Preview {
    MenuBarView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
