import SwiftUI
import CoreData

struct TagDetailView: View {
    @ObservedObject var tag: Tag
    @ObservedObject var tagVM: TagViewModel
    @ObservedObject var taskVM: TaskViewModel

    @State private var showCompleted = false

    private var openTasks: [Task] {
        tagVM.tasks(with: tag).filter { $0.status != "done" }
    }

    private var completedTasks: [Task] {
        tagVM.tasks(with: tag).filter { $0.status == "done" }
    }

    var body: some View {
        if tag.isDeleted || tag.managedObjectContext == nil {
            Text("Tag not found")
                .foregroundStyle(.secondary)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    HStack {
                        Circle()
                            .fill(Color(hex: tag.color ?? "#007AFF"))
                            .frame(width: 20, height: 20)

                        Text(tag.name ?? "Tag")
                            .font(.largeTitle.bold())

                        Spacer()

                        Toggle("Show Completed", isOn: $showCompleted)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    // Open Tasks
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Open Tasks")
                                .font(.headline)
                            Text("\(openTasks.count)")
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(.quaternary))
                        }

                        if openTasks.isEmpty {
                            Text("No open tasks with this tag")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 12)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(openTasks, id: \.id) { task in
                                    TagTaskRow(task: task, tagVM: tagVM, taskVM: taskVM)
                                }
                            }
                        }
                    }

                    // Completed Tasks
                    if showCompleted && !completedTasks.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Completed")
                                    .font(.headline)
                                Text("\(completedTasks.count)")
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(.quaternary))
                            }

                            VStack(spacing: 8) {
                                ForEach(completedTasks, id: \.id) { task in
                                    TagTaskRow(task: task, tagVM: tagVM, taskVM: taskVM)
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
        }
    }
}

struct TagTaskRow: View {
    @ObservedObject var task: Task
    @ObservedObject var tagVM: TagViewModel
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.managedObjectContext) private var viewContext

    private var isDone: Bool {
        task.status == "done"
    }

    private var projectName: String {
        task.project?.name ?? "No Project"
    }

    var body: some View {
        if task.isDeleted || task.managedObjectContext == nil {
            EmptyView()
        } else {
            HStack(spacing: 12) {
                Button {
                    task.status = isDone ? "todo" : "done"
                    try? viewContext.save()
                } label: {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isDone ? .green : .secondary)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title ?? "Untitled")
                        .font(.callout)
                        .strikethrough(isDone)
                        .foregroundStyle(isDone ? .secondary : .primary)

                    HStack(spacing: 8) {
                        // Project
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: task.project?.color ?? "#007AFF"))
                                .frame(width: 6, height: 6)
                            Text(projectName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        // Due date
                        if let dueDate = task.dueDate {
                            HStack(spacing: 4) {
                                Image(systemName: "calendar")
                                    .font(.caption2)
                                Text(formatDate(dueDate))
                                    .font(.caption)
                            }
                            .foregroundStyle(dueDate < Date() && !isDone ? .red : .secondary)
                        }
                    }
                }

                Spacer()

                // Other tags on this task
                let otherTags = tagVM.tags(for: task)
                if otherTags.count > 1 {
                    HStack(spacing: 4) {
                        ForEach(otherTags.prefix(3), id: \.id) { otherTag in
                            Circle()
                                .fill(Color(hex: otherTag.color ?? "#007AFF"))
                                .frame(width: 8, height: 8)
                        }
                        if otherTags.count > 3 {
                            Text("+\(otherTags.count - 3)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.background)
                    .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.3), lineWidth: 1)
            )
            .onTapGesture {
                taskVM.editingTask = task
            }
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(date) {
            return "Today"
        } else if Calendar.current.isDateInTomorrow(date) {
            return "Tomorrow"
        } else {
            formatter.dateFormat = "MMM d"
            return formatter.string(from: date)
        }
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let tag = Tag(context: context)
    tag.id = UUID()
    tag.name = "Test Tag"
    tag.color = "#007AFF"

    return TagDetailView(
        tag: tag,
        tagVM: TagViewModel(context: context),
        taskVM: TaskViewModel(context: context)
    )
}
