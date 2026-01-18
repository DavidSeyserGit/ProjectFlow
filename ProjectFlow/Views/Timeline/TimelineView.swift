import SwiftUI

struct TimelineView: View {
    @ObservedObject var project: Project
    @ObservedObject var taskVM: TaskViewModel

    @State private var scrollPosition: Date = Date()
    @State private var daysToShow = 14

    private var allTasks: [Task] {
        let tasks = (project.tasks as? Set<Task>) ?? []
        return tasks.sorted { ($0.startDate ?? $0.dueDate ?? Date.distantFuture) < ($1.startDate ?? $1.dueDate ?? Date.distantFuture) }
    }

    private var tasksWithDates: [Task] {
        allTasks.filter { $0.startDate != nil || $0.dueDate != nil }
    }

    private var tasksWithoutDates: [Task] {
        allTasks.filter { $0.startDate == nil && $0.dueDate == nil }
    }

    private var dateRange: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<daysToShow).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if allTasks.isEmpty {
                emptyState
            } else {
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 0) {
                        // Date header - compact row
                        dateHeader
                            .frame(height: 56)

                        Divider()

                        // Tasks - fills remaining space
                        ScrollView(.vertical) {
                            VStack(spacing: 8) {
                                ForEach(tasksWithDates) { task in
                                    TimelineTaskRow(task: task, dateRange: dateRange, taskVM: taskVM)
                                }

                                if !tasksWithoutDates.isEmpty {
                                    Divider()
                                        .padding(.vertical, 8)

                                    Text("Unscheduled Tasks")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.leading, 8)

                                    ForEach(tasksWithoutDates) { task in
                                        UnscheduledTaskRow(task: task, taskVM: taskVM)
                                    }
                                }
                            }
                            .padding()
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.day.timeline.leading")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)

            Text("No tasks yet")
                .font(.headline)
                .foregroundStyle(.secondary)

            Text("Add tasks with dates to see them on the timeline")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dateHeader: some View {
        HStack(spacing: 0) {
            // Label for task column
            Text("Task")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .frame(width: 150, alignment: .leading)
                .padding(.leading, 8)

            ForEach(dateRange, id: \.self) { date in
                VStack(spacing: 2) {
                    Text(dayName(date))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(dayNumber(date))
                        .font(.callout.bold())
                        .foregroundStyle(isToday(date) ? .white : .primary)
                        .frame(width: 26, height: 26)
                        .background(
                            Circle()
                                .fill(isToday(date) ? Color.accentColor : Color.clear)
                        )
                }
                .frame(width: 60)
            }
        }
        .padding(.vertical, 6)
        .background(.background)
    }

    private func dayName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    private func dayNumber(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    private func isToday(_ date: Date) -> Bool {
        Calendar.current.isDateInToday(date)
    }
}

struct TimelineTaskRow: View {
    @ObservedObject var task: Task
    let dateRange: [Date]
    @ObservedObject var taskVM: TaskViewModel

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    var body: some View {
        HStack(spacing: 0) {
            // Task name
            HStack(spacing: 6) {
                Circle()
                    .fill(status.color)
                    .frame(width: 8, height: 8)

                Text(task.title ?? "Untitled")
                    .font(.caption)
                    .lineLimit(1)
            }
            .frame(width: 150, alignment: .leading)

            // Timeline bar
            GeometryReader { geo in
                let barInfo = calculateBar(in: geo.size.width)
                if barInfo.width > 0 {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(priority.color.opacity(0.3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(priority.color, lineWidth: 1)
                        )
                        .frame(width: barInfo.width)
                        .offset(x: barInfo.offset)
                }
            }
            .frame(width: CGFloat(dateRange.count) * 60, height: 24)
        }
        .frame(height: 32)
        .onTapGesture {
            taskVM.editingTask = task
        }
    }

    private func calculateBar(in totalWidth: CGFloat) -> (offset: CGFloat, width: CGFloat) {
        guard let start = task.startDate ?? task.dueDate,
              let firstDate = dateRange.first else {
            return (0, 0)
        }

        let calendar = Calendar.current
        let dayWidth: CGFloat = 60

        let startDay = calendar.dateComponents([.day], from: calendar.startOfDay(for: firstDate), to: calendar.startOfDay(for: start)).day ?? 0
        let offset = CGFloat(startDay) * dayWidth

        var width = dayWidth
        if let startDate = task.startDate, let dueDate = task.dueDate {
            let duration = calendar.dateComponents([.day], from: startDate, to: dueDate).day ?? 0
            width = CGFloat(max(1, duration + 1)) * dayWidth
        }

        return (offset, width)
    }
}

struct UnscheduledTaskRow: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(status.color)
                .frame(width: 8, height: 8)

            Text(task.title ?? "Untitled")
                .font(.caption)

            Spacer()

            Button("Add dates") {
                taskVM.editingTask = task
            }
            .font(.caption)
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.gray.opacity(0.15))
        )
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let request: NSFetchRequest<Project> = Project.fetchRequest()
    let projects = try! context.fetch(request)

    return TimelineView(
        project: projects.first!,
        taskVM: TaskViewModel(context: context)
    )
    .frame(width: 900, height: 400)
}
