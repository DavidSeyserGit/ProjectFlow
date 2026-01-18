import SwiftUI
import CoreData

enum ViewMode: String, CaseIterable {
    case kanban = "Kanban"
    case list = "List"
    case timeline = "Timeline"
    case overview = "Overview"

    var icon: String {
        switch self {
        case .kanban: return "rectangle.split.3x1"
        case .list: return "list.bullet"
        case .timeline: return "calendar.day.timeline.leading"
        case .overview: return "square.grid.2x2"
        }
    }
}

enum SidebarItem: Hashable {
    case home
    case today
    case calendar
    case links
    case tags
    case tag(Tag)
    case project(Project)
}

struct ContentView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @StateObject private var projectVM = ProjectViewModel()
    @StateObject private var taskVM = TaskViewModel()
    @StateObject private var tagVM = TagViewModel()
    @StateObject private var agentVM = AgentRequestViewModel()
    @StateObject private var resourceVM = ResourceViewModel()
    @StateObject private var ideaVM = IdeaCanvasViewModel()
    @State private var viewMode: ViewMode = .kanban
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var selectedSidebarItem: SidebarItem? = .today

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(
                projectVM: projectVM,
                selectedItem: $selectedSidebarItem
            )
        } detail: {
            switch selectedSidebarItem {
            case .home:
                HomeView(agentVM: agentVM, taskVM: taskVM)
            case .today:
                TodayView()
            case .calendar:
                CalendarView()
            case .links:
                LinksView(
                    projectVM: projectVM,
                    selectedItem: $selectedSidebarItem
                )
            case .tags:
                TagsView(tagVM: tagVM, selectedItem: $selectedSidebarItem)
            case .tag(let tag):
                TagDetailView(tag: tag, tagVM: tagVM, taskVM: taskVM)
            case .project(let project):
                ProjectDetailView(
                    project: project,
                    projectVM: projectVM,
                    viewMode: $viewMode,
                    taskVM: taskVM,
                    tagVM: tagVM,
                    resourceVM: resourceVM,
                    ideaVM: ideaVM,
                    selectedItem: $selectedSidebarItem
                )
            case nil:
                EmptyProjectView(projectVM: projectVM)
            }
        }
        .sheet(item: $taskVM.editingTask) { task in
            TaskEditor(task: task, taskVM: taskVM)
        }
        .sheet(item: $taskVM.focusModeTask) { task in
            FocusModeView(task: task, taskVM: taskVM)
        }
        .onReceive(NotificationCenter.default.publisher(for: .newProject)) { _ in
            projectVM.createProject(name: "New Project")
        }
        .onReceive(NotificationCenter.default.publisher(for: .newTask)) { _ in
            if case .project(let project) = selectedSidebarItem {
                taskVM.createTask(in: project, title: "New Task")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showQuickCapture)) { _ in
            // Handled by the Window scene
        }
    }
}

// MARK: - Sidebar View
struct SidebarView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @ObservedObject var projectVM: ProjectViewModel
    @Binding var selectedItem: SidebarItem?

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Project.order, ascending: true)],
        predicate: NSPredicate(format: "parent == nil"),
        animation: .default
    )
    private var rootProjects: FetchedResults<Project>

    @FetchRequest(
        sortDescriptors: [],
        predicate: NSPredicate(format: "status != %@ AND dueDate <= %@", "done", Date() as NSDate)
    )
    private var overdueTasks: FetchedResults<Task>

    @State private var isAddingProject = false
    @State private var addingSubprojectTo: Project?
    @State private var expandedProjects: Set<UUID> = []

    private let cardColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Quick Access buttons
                quickAccessSection

                Divider()
                    .padding(.horizontal)

                // Projects card grid
                projectsSection
            }
            .padding(.vertical)
        }
        .frame(minWidth: 260)
        .background(Color(.windowBackgroundColor))
        .toolbar {
            ToolbarItem {
                Button(action: { isAddingProject = true }) {
                    Label("New Project", systemImage: "plus")
                }
                .help("Create a new project")
            }
        }
        .sheet(isPresented: $isAddingProject) {
            NewProjectSheet(
                projectVM: projectVM,
                isPresented: $isAddingProject,
                parentProject: nil
            )
        }
        .sheet(item: $addingSubprojectTo) { parent in
            NewProjectSheet(
                projectVM: projectVM,
                isPresented: Binding(
                    get: { addingSubprojectTo != nil },
                    set: { if !$0 { addingSubprojectTo = nil } }
                ),
                parentProject: parent
            )
        }
        .navigationTitle("ProjectFlow")
    }

    // MARK: - Quick Access Section
    private var quickAccessSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Quick Access")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal)

            VStack(spacing: 2) {
                QuickAccessButton(
                    title: "Agent Home",
                    icon: "cpu",
                    isSelected: selectedItem == .home
                ) {
                    selectedItem = .home
                }

                QuickAccessButton(
                    title: "Home",
                    icon: "sun.max.fill",
                    isSelected: selectedItem == .today,
                    badge: overdueTasks.isEmpty ? nil : "\(overdueTasks.count)"
                ) {
                    selectedItem = .today
                }

                QuickAccessButton(
                    title: "Calendar",
                    icon: "calendar",
                    isSelected: selectedItem == .calendar
                ) {
                    selectedItem = .calendar
                }

                QuickAccessButton(
                    title: "Links",
                    icon: "link.circle",
                    isSelected: selectedItem == .links
                ) {
                    selectedItem = .links
                }

                QuickAccessButton(
                    title: "Tags",
                    icon: "tag",
                    isSelected: selectedItem == .tags
                ) {
                    selectedItem = .tags
                }
            }
            .padding(.horizontal, 8)
        }
    }

    // MARK: - Projects Section
    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Projects")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal)

            if rootProjects.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "folder.badge.plus")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("No projects yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else {
                VStack(spacing: 4) {
                    ForEach(rootProjects) { project in
                        projectRow(project, indent: 0)
                    }
                }
                .padding(.horizontal, 8)
            }
        }
    }

    // Recursive project row with expandable children
    @ViewBuilder
    private func projectRow(_ project: Project, indent: Int) -> some View {
        let hasChildren = projectVM.hasChildren(project)
        let isExpanded = expandedProjects.contains(project.id ?? UUID())
        let children = projectVM.sortedChildren(of: project)

        VStack(spacing: 4) {
            // Main project row
            HStack(spacing: 4) {
                // Expand/collapse button for projects with children
                if hasChildren {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if let id = project.id {
                                if expandedProjects.contains(id) {
                                    expandedProjects.remove(id)
                                } else {
                                    expandedProjects.insert(id)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 24, height: 40)
                }

                // Project card
                ProjectCard(
                    project: project,
                    projectVM: projectVM,
                    isSelected: isProjectSelected(project),
                    addingSubprojectTo: $addingSubprojectTo
                ) {
                    selectedItem = .project(project)
                }
            }
            .padding(.leading, CGFloat(indent * 16))

            // Children (when expanded)
            if hasChildren && isExpanded {
                ForEach(children) { child in
                    AnyView(projectRow(child, indent: indent + 1))
                }
            }
        }
    }

    private func isProjectSelected(_ project: Project) -> Bool {
        if case .project(let selected) = selectedItem {
            return selected == project || isChildSelected(of: project, selected: selected)
        }
        return false
    }

    private func isChildSelected(of parent: Project, selected: Project) -> Bool {
        let children = projectVM.sortedChildren(of: parent)
        for child in children {
            if child == selected { return true }
            if isChildSelected(of: child, selected: selected) { return true }
        }
        return false
    }
}

// MARK: - Quick Access Button
struct QuickAccessButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    var badge: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(width: 20)

                Text(title)
                    .font(.callout)
                    .foregroundStyle(isSelected ? .primary : .secondary)

                Spacer()

                if let badge = badge {
                    Text(badge)
                        .font(.caption2)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.red))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.primary.opacity(0.1) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Project Card
struct ProjectCard: View {
    @ObservedObject var project: Project
    @ObservedObject var projectVM: ProjectViewModel
    let isSelected: Bool
    @Binding var addingSubprojectTo: Project?
    let action: () -> Void

    @State private var showDeleteConfirmation = false
    @State private var isHovered = false

    private let colors = ["#007AFF", "#34C759", "#FF9500", "#FF3B30", "#AF52DE", "#5856D6", "#FF2D55", "#00C7BE", "#8E8E93"]

    private var hasChildren: Bool {
        projectVM.hasChildren(project)
    }

    private var openTaskCount: Int {
        projectVM.allTasks(for: project).filter { $0.status != "done" }.count
    }

    private var childCount: Int {
        projectVM.sortedChildren(of: project).count
    }

    private var linkedProjects: [Project] {
        projectVM.linkedProjects(for: project)
    }

    var body: some View {
        if project.isDeleted || project.managedObjectContext == nil {
            EmptyView()
        } else {
            cardContent
        }
    }

    private var cardContent: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                // Thin color bar on left edge
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: project.color ?? "#007AFF"))
                    .frame(width: 3)

                VStack(alignment: .leading, spacing: 4) {
                    // Top row: name + agent icon
                    HStack(spacing: 6) {
                        Text(project.name ?? "Untitled")
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                            .foregroundStyle(.primary)

                        Spacer()

                        if project.agentAccessible {
                            Image(systemName: "cpu")
                                .font(.system(size: 10))
                                .foregroundStyle(.purple)
                        }
                    }

                    // Bottom row: counts
                    HStack(spacing: 8) {
                        if openTaskCount > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "checklist")
                                    .font(.system(size: 8))
                                Text("\(openTaskCount)")
                                    .font(.caption2)
                            }
                            .foregroundStyle(.secondary)
                        }

                        if hasChildren {
                            HStack(spacing: 2) {
                                Image(systemName: "folder")
                                    .font(.system(size: 8))
                                Text("\(childCount)")
                                    .font(.caption2)
                            }
                            .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.accentColor.opacity(0.12) : (isHovered ? Color.primary.opacity(0.05) : Color.primary.opacity(0.03)))
            )
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.3) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            Button {
                addingSubprojectTo = project
            } label: {
                Label("New Subproject", systemImage: "folder.badge.plus")
            }

            Divider()

            // Change color menu
            Menu {
                ForEach(colors, id: \.self) { color in
                    Button {
                        projectVM.updateProject(project, color: color)
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(hex: color))
                                .frame(width: 12, height: 12)
                            Text(colorName(for: color))
                            if project.color == color {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Label("Change Color", systemImage: "paintpalette")
            }

            // Link projects menu
            Menu {
                let availableProjects = projectVM.allProjectsExcept(project)
                let currentlyLinked = linkedProjects

                if availableProjects.isEmpty {
                    Text("No other projects")
                } else {
                    ForEach(availableProjects, id: \.id) { otherProject in
                        let isLinked = currentlyLinked.contains(otherProject)
                        Button {
                            if isLinked {
                                projectVM.unlinkProjects(project, otherProject)
                            } else {
                                projectVM.linkProjects(project, otherProject)
                            }
                        } label: {
                            HStack {
                                Circle()
                                    .fill(Color(hex: otherProject.color ?? "#007AFF"))
                                    .frame(width: 8, height: 8)
                                Text(otherProject.name ?? "Untitled")
                                if isLinked {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: {
                Label("Link to Project", systemImage: "link")
            }

            Divider()

            // Agent access toggle
            Button {
                project.agentAccessible.toggle()
                try? project.managedObjectContext?.save()
            } label: {
                Label(
                    project.agentAccessible ? "Disable Agent Access" : "Enable Agent Access",
                    systemImage: project.agentAccessible ? "cpu.fill" : "cpu"
                )
            }

            Divider()

            Button("Delete", role: .destructive) {
                showDeleteConfirmation = true
            }
        }
        .alert("Delete Project?", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                projectVM.deleteProject(project)
            }
        } message: {
            if hasChildren {
                Text("This will permanently delete \"\(project.name ?? "this project")\" and all \(childCount) subproject\(childCount == 1 ? "" : "s"). This action cannot be undone.")
            } else if openTaskCount > 0 {
                Text("This will permanently delete \"\(project.name ?? "this project")\" and all \(openTaskCount) task\(openTaskCount == 1 ? "" : "s"). This action cannot be undone.")
            } else {
                Text("This will permanently delete \"\(project.name ?? "this project")\". This action cannot be undone.")
            }
        }
    }

    private func colorName(for hex: String) -> String {
        switch hex {
        case "#007AFF": return "Blue"
        case "#34C759": return "Green"
        case "#FF9500": return "Orange"
        case "#FF3B30": return "Red"
        case "#AF52DE": return "Purple"
        case "#5856D6": return "Indigo"
        case "#FF2D55": return "Pink"
        case "#00C7BE": return "Teal"
        case "#8E8E93": return "Gray"
        default: return "Custom"
        }
    }
}

// MARK: - Master Project Tab
enum MasterProjectTab: String, CaseIterable {
    case overview = "Overview"
    case timeline = "Timeline"

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .timeline: return "calendar.day.timeline.left"
        }
    }
}

// MARK: - Leaf Project Tab
enum LeafProjectTab: String, CaseIterable {
    case tasks = "Tasks"
    case resources = "Resources"
    case canvas = "Canvas"

    var icon: String {
        switch self {
        case .tasks: return "checklist"
        case .resources: return "doc.on.doc"
        case .canvas: return "note.text"
        }
    }
}

// MARK: - Project Detail View
struct ProjectDetailView: View {
    @ObservedObject var project: Project
    @ObservedObject var projectVM: ProjectViewModel
    @Binding var viewMode: ViewMode
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?
    @ObservedObject var resourceVM: ResourceViewModel
    @ObservedObject var ideaVM: IdeaCanvasViewModel
    @Binding var selectedItem: SidebarItem?
    @State private var showLinkedTasks = false

    @State private var masterTab: MasterProjectTab = .overview
    @State private var leafTab: LeafProjectTab = .tasks

    private var hasChildren: Bool {
        projectVM.hasChildren(project)
    }

    private var linkedProjects: [Project] {
        projectVM.linkedProjects(for: project)
    }

    private var isThesisSupervision: Bool {
        projectVM.isThesisSupervision(project)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Linked projects bar (if any) - but not for thesis projects (they show it internally)
            if !linkedProjects.isEmpty && !isThesisSupervision {
                linkedProjectsBar
            }

            // Thesis supervision projects get their own view
            if isThesisSupervision {
                ThesisOverviewView(project: project, projectVM: projectVM, taskVM: taskVM, selectedItem: $selectedItem)
            }
            // Master projects (with children) show Overview/Timeline tabs
            else if hasChildren {
                // Tab switcher for master projects
                MasterProjectTabSwitcher(selectedTab: $masterTab)
                    .padding(.horizontal)
                    .padding(.top, 8)

                // Tab content
                switch masterTab {
                case .overview:
                    MasterProjectOverviewView(project: project, projectVM: projectVM, taskVM: taskVM, selectedItem: $selectedItem)
                case .timeline:
                    MasterProjectTimelineView(project: project, projectVM: projectVM)
                }
            } else {
                // Leaf projects show tab switcher (Tasks / Resources)
                HStack {
                    LeafProjectTabSwitcher(selectedTab: $leafTab, resourceCount: resourceVM.resourceCount(for: project))

                    Spacer()

                    if leafTab == .tasks {
                        ViewSwitcher(viewMode: $viewMode, showOverview: false)

                        if !linkedProjects.isEmpty {
                            Toggle(isOn: $showLinkedTasks) {
                                Label("Include Linked", systemImage: "link")
                                    .font(.caption)
                            }
                            .toggleStyle(.button)
                            .controlSize(.small)
                            .help("Show tasks from linked projects")
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)

                // Main content for leaf projects
                switch leafTab {
                case .tasks:
                    Group {
                        switch viewMode {
                        case .kanban:
                            KanbanView(project: project, taskVM: taskVM, tagVM: tagVM, linkedProjects: showLinkedTasks ? linkedProjects : [])
                        case .list:
                            TaskListView(project: project, taskVM: taskVM, tagVM: tagVM)
                        case .timeline:
                            TimelineView(project: project, taskVM: taskVM)
                        case .overview:
                            // Leaf projects don't have overview, fallback to kanban
                            KanbanView(project: project, taskVM: taskVM, tagVM: tagVM, linkedProjects: showLinkedTasks ? linkedProjects : [])
                        }
                    }
                case .resources:
                    ScrollView {
                        ResourceListView(project: project, resourceVM: resourceVM)
                            .padding()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                case .canvas:
                    ScrollView([.horizontal, .vertical]) {
                        IdeaCanvasView(project: project, ideaVM: ideaVM, taskVM: taskVM, tagVM: tagVM)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: project) { _, newProject in
            // Auto-switch to kanban when switching to a leaf project
            if !projectVM.hasChildren(newProject) && viewMode == .overview {
                viewMode = .kanban
            }
            // Reset linked tasks toggle and leaf tab when switching projects
            showLinkedTasks = false
            leafTab = .tasks
        }
    }

    private var linkedProjectsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("Linked:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(linkedProjects, id: \.id) { linkedProject in
                    Button {
                        selectedItem = .project(linkedProject)
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: linkedProject.color ?? "#007AFF"))
                                .frame(width: 8, height: 8)
                            Text(linkedProject.name ?? "Project")
                                .font(.caption)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(Color(hex: linkedProject.color ?? "#007AFF").opacity(0.15))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
        .background(.ultraThinMaterial)
    }
}

// MARK: - Master Project Tab Switcher
struct MasterProjectTabSwitcher: View {
    @Binding var selectedTab: MasterProjectTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(MasterProjectTab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                        Text(tab.rawValue)
                            .font(.callout)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(selectedTab == tab ? Color.accentColor.opacity(0.2) : Color.clear)
                )
                .foregroundStyle(selectedTab == tab ? .primary : .secondary)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
        )
    }
}

// MARK: - Leaf Project Tab Switcher
struct LeafProjectTabSwitcher: View {
    @Binding var selectedTab: LeafProjectTab
    var resourceCount: Int = 0

    var body: some View {
        HStack(spacing: 4) {
            ForEach(LeafProjectTab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                        Text(tab.rawValue)
                            .font(.callout)

                        if tab == .resources && resourceCount > 0 {
                            Text("\(resourceCount)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(.quaternary))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(selectedTab == tab ? Color.accentColor.opacity(0.2) : Color.clear)
                )
                .foregroundStyle(selectedTab == tab ? .primary : .secondary)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
        )
    }
}

// MARK: - Master Project Overview View (for projects with subprojects)
struct MasterProjectOverviewView: View {
    @ObservedObject var project: Project
    @ObservedObject var projectVM: ProjectViewModel
    @ObservedObject var taskVM: TaskViewModel
    @Binding var selectedItem: SidebarItem?
    @Environment(\.managedObjectContext) private var viewContext

    @State private var isSelectMode = false
    @State private var selectedTasks: Set<UUID> = []
    @State private var showDeleteConfirmation = false

    private var stats: ProjectViewModel.ProjectStats {
        projectVM.stats(for: project)
    }

    private var allOpenTasks: [Task] {
        projectVM.allTasks(for: project).filter { $0.status != "done" }
    }

    private var sortedChildren: [Project] {
        projectVM.sortedChildren(of: project)
    }

    // Direct tasks on this project (not in subprojects)
    private var directOpenTasks: [Task] {
        guard let tasks = project.tasks as? Set<Task> else { return [] }
        return tasks.filter { $0.status != "done" }.sorted { ($0.title ?? "") < ($1.title ?? "") }
    }

    // All tasks (including done) for selection
    private var allTasks: [Task] {
        projectVM.allTasks(for: project)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header with stats
                headerSection

                // Progress overview
                progressSection

                // ALL open tasks from subprojects (grouped by subproject)
                allOpenTasksSection
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Header
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(Color(hex: project.color ?? "#007AFF"))
                    .frame(width: 12, height: 12)

                Text(project.name ?? "Project")
                    .font(.largeTitle.bold())

                Text("\(sortedChildren.count) subproject\(sortedChildren.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.quaternary))
            }

            Text("\(allOpenTasks.count) open tasks across all subprojects")
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Progress Section
    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Overall Progress")
                .font(.headline)

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(.quaternary)

                    RoundedRectangle(cornerRadius: 6)
                        .fill(.green)
                        .frame(width: geo.size.width * (stats.completionPercentage / 100))
                }
            }
            .frame(height: 12)

            // Stats chips
            HStack(spacing: 16) {
                StatChip(count: stats.todoCount, label: "To Do", color: .gray)
                StatChip(count: stats.inProgressCount, label: "In Progress", color: .orange)
                StatChip(count: stats.doneCount, label: "Done", color: .green)

                if stats.overdueCount > 0 {
                    StatChip(count: stats.overdueCount, label: "Overdue", color: .red)
                }

                Spacer()

                Text(String(format: "%.0f%% complete", stats.completionPercentage))
                    .font(.headline)
                    .foregroundStyle(.green)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.background)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
    }

    // MARK: - All Open Tasks Section (grouped by subproject)
    private var allOpenTasksSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("All Open Tasks")
                    .font(.headline)

                Spacer()

                Text("\(allOpenTasks.count) tasks")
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

            // Selection action bar
            if isSelectMode && !selectedTasks.isEmpty {
                HStack(spacing: 12) {
                    Text("\(selectedTasks.count) selected")
                        .font(.headline)

                    Spacer()

                    Button("Select All") {
                        for task in allTasks {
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
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.red.opacity(0.1))
                )
            }

            if allOpenTasks.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.green)
                    Text("All tasks completed!")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                // Direct tasks on this project (not in subprojects)
                if !directOpenTasks.isEmpty {
                    DirectTasksGroup(
                        project: project,
                        tasks: directOpenTasks,
                        taskVM: taskVM,
                        isSelectMode: isSelectMode,
                        selectedTasks: $selectedTasks
                    )
                }

                // Group tasks by subproject
                ForEach(sortedChildren) { subproject in
                    SubprojectTasksGroup(
                        subproject: subproject,
                        projectVM: projectVM,
                        taskVM: taskVM,
                        selectedItem: $selectedItem,
                        isSelectMode: isSelectMode,
                        selectedTasks: $selectedTasks
                    )
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.background)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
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
        let tasksToDelete = allTasks.filter { task in
            guard let id = task.id else { return false }
            return selectedTasks.contains(id)
        }
        taskVM.deleteTasks(tasksToDelete)
        selectedTasks.removeAll()
        isSelectMode = false
    }
}

// MARK: - Direct Tasks Group (shows tasks directly on the master project)
struct DirectTasksGroup: View {
    @ObservedObject var project: Project
    let tasks: [Task]
    @ObservedObject var taskVM: TaskViewModel
    var isSelectMode: Bool = false
    @Binding var selectedTasks: Set<UUID>

    @State private var isExpanded = true

    private var overdueCount: Int {
        tasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due < Date()
        }.count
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
                        .frame(width: 12)

                    Circle()
                        .fill(Color(hex: project.color ?? "#007AFF"))
                        .frame(width: 10, height: 10)

                    Text("Direct Tasks")
                        .font(.headline)

                    Text("(on this project)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)

                    Text("\(tasks.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.quaternary))

                    if overdueCount > 0 {
                        Text("\(overdueCount) overdue")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    Spacer()
                }
            }
            .buttonStyle(.plain)

            // Tasks list
            if isExpanded {
                VStack(spacing: 4) {
                    ForEach(tasks) { task in
                        SubprojectTaskRow(
                            task: task,
                            taskVM: taskVM,
                            isSelectMode: isSelectMode,
                            selectedTasks: $selectedTasks
                        )
                    }
                }
                .padding(.leading, 22)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.orange.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Subproject Tasks Group (shows tasks for a single subproject)
struct SubprojectTasksGroup: View {
    @ObservedObject var subproject: Project
    @ObservedObject var projectVM: ProjectViewModel
    @ObservedObject var taskVM: TaskViewModel
    @Binding var selectedItem: SidebarItem?
    var isSelectMode: Bool = false
    @Binding var selectedTasks: Set<UUID>

    @State private var isExpanded = true

    private var openTasks: [Task] {
        projectVM.allTasks(for: subproject)
            .filter { $0.status != "done" }
            .sorted { task1, task2 in
                // Sort: overdue first, then by status (inProgress > todo), then by priority
                let isOverdue1 = (task1.dueDate ?? .distantFuture) < Date()
                let isOverdue2 = (task2.dueDate ?? .distantFuture) < Date()
                if isOverdue1 != isOverdue2 { return isOverdue1 }

                let status1 = task1.status == "inProgress" ? 1 : 0
                let status2 = task2.status == "inProgress" ? 1 : 0
                if status1 != status2 { return status1 > status2 }

                return task1.priority > task2.priority
            }
    }

    private var stats: ProjectViewModel.ProjectStats {
        projectVM.stats(for: subproject)
    }

    private var overdueCount: Int {
        openTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due < Date()
        }.count
    }

    var body: some View {
        if !openTasks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                // Subproject header
                HStack(spacing: 8) {
                    Button {
                        withAnimation { isExpanded.toggle() }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                    }
                    .buttonStyle(.plain)

                    Circle()
                        .fill(Color(hex: subproject.color ?? "#007AFF"))
                        .frame(width: 10, height: 10)

                    // Clickable subproject name to navigate
                    Button {
                        selectedItem = .project(subproject)
                    } label: {
                        Text(subproject.name ?? "Subproject")
                            .font(.headline)
                    }
                    .buttonStyle(.plain)

                    Text("\(openTasks.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.quaternary))

                    if overdueCount > 0 {
                        Text("\(overdueCount) overdue")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    Spacer()

                    // Progress indicator
                    Text(String(format: "%.0f%%", stats.completionPercentage))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ProgressView(value: stats.completionPercentage, total: 100)
                        .frame(width: 50)

                    // Open subproject button
                    Button {
                        selectedItem = .project(subproject)
                    } label: {
                        Image(systemName: "arrow.right.circle")
                            .font(.body)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.blue)
                    .help("Open subproject")
                }

                // Tasks list
                if isExpanded {
                    VStack(spacing: 4) {
                        ForEach(openTasks) { task in
                            SubprojectTaskRow(
                                task: task,
                                taskVM: taskVM,
                                isSelectMode: isSelectMode,
                                selectedTasks: $selectedTasks
                            )
                        }
                    }
                    .padding(.leading, 22)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(.quaternary.opacity(0.3))
            )
        }
    }
}

// MARK: - Task Row for Subproject Group
struct SubprojectTaskRow: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    var isSelectMode: Bool = false
    @Binding var selectedTasks: Set<UUID>
    @Environment(\.managedObjectContext) private var viewContext

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    private var isOverdue: Bool {
        guard let due = task.dueDate else { return false }
        return due < Date() && status != .done
    }

    private var isSelected: Bool {
        guard let id = task.id else { return false }
        return selectedTasks.contains(id)
    }

    var body: some View {
        HStack(spacing: 10) {
            // Selection checkbox (in select mode)
            if isSelectMode {
                Button {
                    toggleSelection()
                } label: {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? .blue : .secondary)
                }
                .buttonStyle(.plain)
            } else {
                // Checkbox
                Button {
                    withAnimation {
                        task.status = task.status == "done" ? "todo" : "done"
                        try? viewContext.save()
                    }
                } label: {
                    Image(systemName: status == .done ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(status == .done ? .green : .secondary)
                }
                .buttonStyle(.plain)
            }

            // Status indicator
            if status == .inProgress {
                Image(systemName: "arrow.right.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            // Priority
            if priority != .none {
                Circle()
                    .fill(priority.color)
                    .frame(width: 6, height: 6)
            }

            // Task title
            Text(task.title ?? "Task")
                .lineLimit(1)
                .strikethrough(status == .done)
                .foregroundColor(status == .done ? .secondary : (isOverdue ? .red : .primary))

            Spacer()

            // Due date
            if let due = task.dueDate {
                Text(formatDate(due))
                    .font(.caption)
                    .foregroundStyle(isOverdue ? .red : .secondary)
            }

            // Status badge
            Text(status.displayName)
                .font(.caption2)
                .foregroundStyle(status.color)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(status.color.opacity(0.15)))
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? .blue.opacity(0.1) : (isOverdue ? .red.opacity(0.08) : .clear))
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelectMode {
                toggleSelection()
            }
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

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

// MARK: - Task Group View (shows all tasks in a category)
struct TaskGroupView: View {
    let title: String
    let icon: String
    let color: Color
    let tasks: [Task]
    @ObservedObject var taskVM: TaskViewModel
    let isUrgent: Bool

    @State private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation { isExpanded.toggle() }
            } label: {
                HStack {
                    Label(title, systemImage: icon)
                        .font(.subheadline.bold())
                        .foregroundStyle(color)

                    Text("\(tasks.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.quaternary))

                    Spacer()

                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                ForEach(tasks) { task in
                    ConsolidatedTaskRow(task: task, taskVM: taskVM)
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isUrgent ? color.opacity(0.1) : Color.clear)
        )
    }
}

// MARK: - Master Project Timeline View (dedicated tab for timeline)
struct MasterProjectTimelineView: View {
    @ObservedObject var project: Project
    @ObservedObject var projectVM: ProjectViewModel

    private var sortedChildren: [Project] {
        projectVM.sortedChildren(of: project)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Circle()
                            .fill(Color(hex: project.color ?? "#007AFF"))
                            .frame(width: 12, height: 12)

                        Text(project.name ?? "Project")
                            .font(.largeTitle.bold())

                        Text("Timeline")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }

                    Text("Plan and schedule your subprojects")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }

                // Visual Timeline
                if !sortedChildren.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("Timeline View")
                                .font(.headline)

                            Spacer()

                            // Legend
                            HStack(spacing: 12) {
                                HStack(spacing: 4) {
                                    Rectangle()
                                        .fill(.red)
                                        .frame(width: 12, height: 2)
                                    Text("Today")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        SubprojectTimelineView(children: sortedChildren, projectVM: projectVM)
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(.background)
                            .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
                    )

                    // Subproject Schedule List
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Subproject Schedule")
                            .font(.headline)

                        Text("Set start and due dates for each subproject")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        VStack(spacing: 12) {
                            ForEach(sortedChildren) { child in
                                SubprojectTimelineRow(project: child, projectVM: projectVM)
                            }
                        }
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(.background)
                            .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
                    )
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "calendar.badge.plus")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)

                        Text("No Subprojects")
                            .font(.headline)
                            .foregroundStyle(.secondary)

                        Text("Add subprojects to plan your timeline")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Subproject Timeline View (visual Gantt-style)
struct SubprojectTimelineView: View {
    let children: [Project]
    @ObservedObject var projectVM: ProjectViewModel

    private var dateRange: (start: Date, end: Date) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        var minDate = today
        var maxDate = calendar.date(byAdding: .month, value: 2, to: today)!

        for child in children {
            if let start = child.startDate, start < minDate {
                minDate = start
            }
            if let due = child.dueDate, due > maxDate {
                maxDate = due
            }
        }

        return (minDate, maxDate)
    }

    private var weeks: [Date] {
        let calendar = Calendar.current
        var weeks: [Date] = []
        var current = dateRange.start

        while current <= dateRange.end {
            weeks.append(current)
            current = calendar.date(byAdding: .weekOfYear, value: 1, to: current)!
        }

        return weeks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Week headers
            HStack(spacing: 0) {
                Color.clear.frame(width: 120) // Space for project names

                ForEach(weeks, id: \.self) { week in
                    Text(formatWeek(week))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(width: 60)
                }
            }

            // Today indicator
            let totalWidth = CGFloat(weeks.count) * 60
            let todayOffset = calculateOffset(for: Date(), totalWidth: totalWidth)

            // Project bars
            ForEach(children) { child in
                HStack(spacing: 0) {
                    Text(child.name ?? "Project")
                        .font(.caption)
                        .lineLimit(1)
                        .frame(width: 120, alignment: .leading)

                    ZStack(alignment: .leading) {
                        // Background
                        Rectangle()
                            .fill(.quaternary.opacity(0.3))
                            .frame(height: 20)

                        // Project bar
                        if child.startDate != nil || child.dueDate != nil {
                            let barInfo = calculateBar(for: child, totalWidth: totalWidth)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(hex: child.color ?? "#007AFF").opacity(0.6))
                                .frame(width: max(20, barInfo.width), height: 16)
                                .offset(x: barInfo.offset)
                        }

                        // Today line
                        Rectangle()
                            .fill(.red)
                            .frame(width: 2, height: 20)
                            .offset(x: todayOffset)
                    }
                    .frame(width: totalWidth, height: 20)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func formatWeek(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    private func calculateOffset(for date: Date, totalWidth: CGFloat) -> CGFloat {
        let totalDays = Calendar.current.dateComponents([.day], from: dateRange.start, to: dateRange.end).day ?? 1
        let daysFromStart = Calendar.current.dateComponents([.day], from: dateRange.start, to: date).day ?? 0
        return totalWidth * CGFloat(daysFromStart) / CGFloat(totalDays)
    }

    private func calculateBar(for project: Project, totalWidth: CGFloat) -> (offset: CGFloat, width: CGFloat) {
        let start = project.startDate ?? project.dueDate ?? Date()
        let end = project.dueDate ?? project.startDate ?? Date()

        let offset = calculateOffset(for: start, totalWidth: totalWidth)
        let endOffset = calculateOffset(for: end, totalWidth: totalWidth)
        let width = max(20, endOffset - offset)

        return (offset, width)
    }
}

// MARK: - Subproject Timeline Row (with date pickers)
struct SubprojectTimelineRow: View {
    @ObservedObject var project: Project
    @ObservedObject var projectVM: ProjectViewModel
    @Environment(\.managedObjectContext) private var viewContext

    @State private var showStartPicker = false
    @State private var showDuePicker = false

    private var stats: ProjectViewModel.ProjectStats {
        projectVM.stats(for: project)
    }

    var body: some View {
        HStack(spacing: 12) {
            // Color and name
            Circle()
                .fill(Color(hex: project.color ?? "#007AFF"))
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text(project.name ?? "Subproject")
                    .font(.callout.bold())

                HStack(spacing: 8) {
                    Text("\(stats.totalTasks - stats.doneCount) tasks remaining")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if stats.overdueCount > 0 {
                        Text("\(stats.overdueCount) overdue")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            Spacer()

            // Start date
            VStack(alignment: .trailing, spacing: 2) {
                Text("Start")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                Button {
                    showStartPicker.toggle()
                } label: {
                    if let start = project.startDate {
                        Text(formatDate(start))
                            .font(.caption)
                    } else {
                        Text("Set date")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .popover(isPresented: $showStartPicker) {
                    DatePickerPopover(
                        date: Binding(
                            get: { project.startDate ?? Date() },
                            set: { project.startDate = $0; try? viewContext.save() }
                        ),
                        onClear: {
                            project.startDate = nil
                            try? viewContext.save()
                            showStartPicker = false
                        }
                    )
                }
            }

            // Due date
            VStack(alignment: .trailing, spacing: 2) {
                Text("Due")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                Button {
                    showDuePicker.toggle()
                } label: {
                    if let due = project.dueDate {
                        Text(formatDate(due))
                            .font(.caption)
                            .foregroundStyle(due < Date() ? .red : .primary)
                    } else {
                        Text("Set date")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .popover(isPresented: $showDuePicker) {
                    DatePickerPopover(
                        date: Binding(
                            get: { project.dueDate ?? Date() },
                            set: { project.dueDate = $0; try? viewContext.save() }
                        ),
                        onClear: {
                            project.dueDate = nil
                            try? viewContext.save()
                            showDuePicker = false
                        }
                    )
                }
            }

            // Progress
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.0f%%", stats.completionPercentage))
                    .font(.caption.bold())
                    .foregroundStyle(stats.completionPercentage == 100 ? .green : .primary)

                ProgressView(value: stats.completionPercentage, total: 100)
                    .frame(width: 60)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary.opacity(0.3))
        )
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

// MARK: - Date Picker Popover
struct DatePickerPopover: View {
    @Binding var date: Date
    let onClear: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()

            HStack {
                Button("Clear", role: .destructive) {
                    onClear()
                }

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 300)
    }
}

// MARK: - Supporting Views for Overview

struct StatChip: View {
    let count: Int
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text("\(count)")
                .font(.headline.monospacedDigit())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct SubprojectCard: View {
    @ObservedObject var project: Project
    @ObservedObject var projectVM: ProjectViewModel

    private var stats: ProjectViewModel.ProjectStats {
        projectVM.stats(for: project)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(Color(hex: project.color ?? "#007AFF"))
                    .frame(width: 8, height: 8)

                Text(project.name ?? "Subproject")
                    .font(.headline)
                    .lineLimit(1)

                Spacer()

                if stats.subprojectCount > 0 {
                    Image(systemName: "folder.fill")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            // Mini progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(.quaternary)

                    RoundedRectangle(cornerRadius: 3)
                        .fill(.green)
                        .frame(width: geo.size.width * (stats.completionPercentage / 100))
                }
            }
            .frame(height: 6)

            HStack {
                Text("\(stats.totalTasks - stats.doneCount) remaining")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                if stats.overdueCount > 0 {
                    Text("\(stats.overdueCount) overdue")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(.background)
                .shadow(color: .black.opacity(0.05), radius: 4, y: 1)
        )
    }
}

struct ConsolidatedTaskRow: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.managedObjectContext) private var viewContext

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    var body: some View {
        HStack(spacing: 10) {
            // Checkbox
            Button {
                withAnimation {
                    task.status = task.status == "done" ? "todo" : "done"
                    try? viewContext.save()
                }
            } label: {
                Image(systemName: status == .done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(status == .done ? .green : .secondary)
            }
            .buttonStyle(.plain)

            // Priority
            if priority != .none {
                Circle()
                    .fill(priority.color)
                    .frame(width: 6, height: 6)
            }

            // Task title
            Text(task.title ?? "Task")
                .lineLimit(1)
                .strikethrough(status == .done)
                .foregroundStyle(status == .done ? .secondary : .primary)

            // Project name badge (show which subproject it's from)
            if let projectName = task.project?.name {
                Text(projectName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.quaternary))
            }

            Spacer()

            // Due date
            if let due = task.dueDate {
                Text(formatDate(due))
                    .font(.caption)
                    .foregroundStyle(due < Date() && status != .done ? .red : .secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter.string(from: date)
    }
}

struct EmptyProjectView: View {
    @ObservedObject var projectVM: ProjectViewModel

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)

            Text("No Project Selected")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text("Select a project from the sidebar or create a new one")
                .font(.body)
                .foregroundStyle(.tertiary)

            Button("Create Project") {
                projectVM.createProject(name: "New Project")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    ContentView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
