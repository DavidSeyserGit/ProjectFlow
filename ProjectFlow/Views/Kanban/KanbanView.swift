import SwiftUI
import CoreData

struct KanbanView: View {
    @ObservedObject var project: Project
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?
    var linkedProjects: [Project] = []

    @State private var selectedFilterTags: Set<UUID> = []

    private var allTags: [Tag] {
        tagVM?.allTags() ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            // Tag filter bar
            if let tagVM = tagVM, !allTags.isEmpty {
                TagFilterBar(
                    allTags: allTags,
                    selectedTags: $selectedFilterTags,
                    tagVM: tagVM
                )
            }

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    // Main project kanban
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(TaskStatus.allCases, id: \.self) { status in
                            KanbanColumn(
                                project: project,
                                status: status,
                                taskVM: taskVM,
                                tagVM: tagVM,
                                filterTagIds: selectedFilterTags
                            )
                        }
                    }

                // Linked projects tasks (if enabled)
                if !linkedProjects.isEmpty {
                    Divider()
                        .padding(.vertical, 8)

                    ForEach(linkedProjects, id: \.id) { linkedProject in
                        LinkedProjectSection(
                            project: linkedProject,
                            taskVM: taskVM,
                            tagVM: tagVM
                        )
                    }
                }
            }
            .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Tag Filter Bar
struct TagFilterBar: View {
    let allTags: [Tag]
    @Binding var selectedTags: Set<UUID>
    @ObservedObject var tagVM: TagViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("Filter:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(allTags, id: \.id) { tag in
                    let isSelected = selectedTags.contains(tag.id ?? UUID())
                    Button {
                        if let tagId = tag.id {
                            if isSelected {
                                selectedTags.remove(tagId)
                            } else {
                                selectedTags.insert(tagId)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: tag.color ?? "#007AFF"))
                                .frame(width: 8, height: 8)
                            Text(tag.name ?? "Tag")
                                .font(.caption)
                            if isSelected {
                                Image(systemName: "xmark")
                                    .font(.caption2)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color(hex: tag.color ?? "#007AFF").opacity(0.2) : Color.clear)
                        )
                        .overlay(
                            Capsule()
                                .stroke(Color(hex: tag.color ?? "#007AFF"), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                if !selectedTags.isEmpty {
                    Button {
                        selectedTags.removeAll()
                    } label: {
                        Text("Clear")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }
}

// MARK: - Linked Project Section (shows tasks from a linked project)
struct LinkedProjectSection: View {
    @ObservedObject var project: Project
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?
    @State private var isExpanded = true

    @FetchRequest private var tasks: FetchedResults<Task>

    init(project: Project, taskVM: TaskViewModel, tagVM: TagViewModel? = nil) {
        self.project = project
        self.taskVM = taskVM
        self.tagVM = tagVM

        let request: NSFetchRequest<Task> = Task.fetchRequest()
        request.predicate = NSPredicate(format: "project == %@ AND status != %@", project, "done")
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Task.priority, ascending: false)]
        _tasks = FetchRequest(fetchRequest: request)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            Button {
                withAnimation { isExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Image(systemName: "link")
                        .font(.caption)
                        .foregroundStyle(.blue)

                    Circle()
                        .fill(Color(hex: project.color ?? "#007AFF"))
                        .frame(width: 10, height: 10)

                    Text(project.name ?? "Linked Project")
                        .font(.headline)

                    Text("\(tasks.count) open tasks")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.quaternary))

                    Spacer()
                }
            }
            .buttonStyle(.plain)

            // Tasks
            if isExpanded && !tasks.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 8) {
                    ForEach(tasks) { task in
                        TaskCard(task: task, taskVM: taskVM, tagVM: tagVM)
                    }
                }
                .padding(.leading, 20)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(hex: project.color ?? "#007AFF").opacity(0.05))
        )
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let request: NSFetchRequest<Project> = Project.fetchRequest()
    let projects = try! context.fetch(request)

    return KanbanView(
        project: projects.first!,
        taskVM: TaskViewModel(context: context)
    )
    .frame(width: 900, height: 600)
}
