import SwiftUI
import CoreData

struct HomeView: View {
    @ObservedObject var agentVM: AgentRequestViewModel
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.managedObjectContext) private var viewContext

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Project.order, ascending: true)],
        predicate: NSPredicate(format: "agentAccessible == YES"),
        animation: .default
    )
    private var agentAccessibleProjects: FetchedResults<Project>

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Agent Home")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        Text("Submit requests to your AI assistant")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.bottom, 8)

                // Agent Input Card
                AgentInputCard(
                    agentVM: agentVM,
                    availableProjects: Array(agentAccessibleProjects)
                )

                // Today's Overview
                TodayOverviewCard(taskVM: taskVM)

                // Agent Queue
                AgentQueueView(agentVM: agentVM)

                Spacer()
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Today Overview Card
struct TodayOverviewCard: View {
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.managedObjectContext) private var viewContext

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Task.dueDate, ascending: true)],
        predicate: NSPredicate(format: "parentTask == nil"),
        animation: .default
    )
    private var allTasks: FetchedResults<Task>

    private var tasksDueToday: [Task] {
        allTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return Calendar.current.isDateInToday(due)
        }
    }

    private var overdueTasks: [Task] {
        allTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due < Date() && task.status != TaskStatus.done.rawValue && !Calendar.current.isDateInToday(due)
        }
    }

    private var inProgressTasks: [Task] {
        allTasks.filter { $0.status == TaskStatus.inProgress.rawValue }
    }

    private var agentCreatedTasks: [Task] {
        allTasks.filter { $0.createdByAgent }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Today's Overview")
                .font(.headline)

            HStack(spacing: 16) {
                StatCard(
                    title: "Due Today",
                    count: tasksDueToday.count,
                    icon: "sun.max.fill"
                )

                StatCard(
                    title: "Overdue",
                    count: overdueTasks.count,
                    icon: "exclamationmark.triangle.fill"
                )

                StatCard(
                    title: "In Progress",
                    count: inProgressTasks.count,
                    icon: "arrow.right.circle.fill"
                )

                StatCard(
                    title: "Agent Created",
                    count: agentCreatedTasks.count,
                    icon: "cpu.fill"
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }
}

struct StatCard: View {
    let title: String
    let count: Int
    let icon: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.secondary)

            Text("\(count)")
                .font(.title)
                .fontWeight(.bold)

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.05))
        )
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    return HomeView(
        agentVM: AgentRequestViewModel(context: context),
        taskVM: TaskViewModel(context: context)
    )
    .frame(width: 800, height: 600)
}
