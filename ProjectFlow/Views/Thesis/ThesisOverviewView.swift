import SwiftUI
import CoreData

enum ThesisTab: String, CaseIterable {
    case overview = "Overview"
    case description = "Description"

    var icon: String {
        switch self {
        case .overview: return "chart.bar"
        case .description: return "doc.text"
        }
    }
}

struct ThesisOverviewView: View {
    @ObservedObject var project: Project
    @ObservedObject var projectVM: ProjectViewModel
    @ObservedObject var taskVM: TaskViewModel
    @Binding var selectedItem: SidebarItem?

    @State private var selectedTab: ThesisTab = .overview
    @State private var showStudentEditor = false
    @State private var showMeetingEditor = false
    @State private var showAddMilestone = false
    @State private var newMilestoneTitle = ""
    @FocusState private var isMilestoneFieldFocused: Bool

    private var status: StudentStatus {
        projectVM.studentStatus(for: project)
    }

    private var linkedProjects: [Project] {
        projectVM.linkedProjects(for: project)
    }

    private var stats: ProjectViewModel.ProjectStats {
        projectVM.stats(for: project)
    }

    private var meetings: [Meeting] {
        projectVM.meetings(for: project)
    }

    private var milestoneTasks: [Task] {
        guard let tasks = project.tasks as? Set<Task> else { return [] }
        return tasks.sorted { $0.order < $1.order }
    }

    var body: some View {
        // Guard against deleted objects
        if project.isDeleted || project.managedObjectContext == nil {
            Color.clear
        } else {
            VStack(spacing: 0) {
                // Header (always visible, not scrollable)
                VStack(alignment: .leading, spacing: 16) {
                    headerSection

                    // Tab switcher
                    thesisTabSwitcher
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 16)

                Divider()

                // Tab content
                switch selectedTab {
                case .overview:
                    overviewTab
                case .description:
                    descriptionTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sheet(isPresented: $showStudentEditor) {
                ThesisStudentEditor(
                    thesisData: project.thesisData,
                    projectVM: projectVM,
                    isPresented: $showStudentEditor
                )
            }
            .sheet(isPresented: $showMeetingEditor) {
                MeetingEditor(
                    project: project,
                    projectVM: projectVM,
                    isPresented: $showMeetingEditor
                )
            }
        }
    }

    // MARK: - Tab Switcher
    private var thesisTabSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(ThesisTab.allCases, id: \.self) { tab in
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
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(selectedTab == tab ? Color.accentColor.opacity(0.2) : Color.clear)
                )
                .foregroundStyle(selectedTab == tab ? .primary : .secondary)
            }
            Spacer()
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
        )
    }

    // MARK: - Overview Tab
    private var overviewTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Student Info Card
                studentInfoCard

                // Progress Section
                progressSection

                // Two-column layout for meetings and milestones
                HStack(alignment: .top, spacing: 20) {
                    // Meeting Log
                    meetingLogSection
                        .frame(maxWidth: .infinity)

                    // Milestones
                    milestonesSection
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(24)
        }
    }

    // MARK: - Description Tab
    private var descriptionTab: some View {
        ThesisDescriptionTab(
            thesisData: project.thesisData,
            projectVM: projectVM
        )
    }

    // MARK: - Header Section
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: "graduationcap.fill")
                            .font(.title2)
                            .foregroundStyle(Color(hex: project.color ?? "#007AFF"))

                        Text(project.name ?? "Thesis Project")
                            .font(.largeTitle.bold())
                    }

                    Text("Thesis Supervision")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Status Badge
                HStack(spacing: 6) {
                    Image(systemName: status.icon)
                    Text(status.displayName)
                        .font(.callout.bold())
                }
                .foregroundStyle(status.color)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(status.color.opacity(0.15))
                )
            }

            // Linked projects (if any)
            if !linkedProjects.isEmpty {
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
                        .contextMenu {
                            Button {
                                selectedItem = .project(linkedProject)
                            } label: {
                                Label("Go to Project", systemImage: "arrow.right.circle")
                            }

                            Divider()

                            Button(role: .destructive) {
                                projectVM.unlinkProjects(project, linkedProject)
                            } label: {
                                Label("Unlink", systemImage: "link.badge.minus")
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Student Info Card
    private var studentInfoCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Student Information")
                    .font(.headline)

                Spacer()

                Button {
                    showStudentEditor = true
                } label: {
                    Label("Edit", systemImage: "pencil")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if let data = project.thesisData {
                StudentInfoCardContent(thesisData: data)
            } else {
                Text("No student information yet. Click Edit to add details.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.background)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
    }

    // MARK: - Progress Section
    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Progress")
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

            // Stats
            HStack(spacing: 24) {
                StatItem(count: stats.todoCount, label: "To Do", color: .gray)
                StatItem(count: stats.inProgressCount, label: "In Progress", color: .orange)
                StatItem(count: stats.doneCount, label: "Done", color: .green)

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

    // MARK: - Meeting Log Section
    private var meetingLogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Meeting Log")
                    .font(.headline)

                Spacer()

                Button {
                    showMeetingEditor = true
                } label: {
                    Label("Add Meeting", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if meetings.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.title)
                        .foregroundStyle(.secondary)
                    Text("No meetings recorded")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else {
                VStack(spacing: 8) {
                    ForEach(meetings.prefix(5), id: \.id) { meeting in
                        MeetingRow(meeting: meeting, projectVM: projectVM)
                    }

                    if meetings.count > 5 {
                        Text("\(meetings.count - 5) more meetings...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.background)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
    }

    // MARK: - Milestones Section
    private var milestonesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Milestones")
                    .font(.headline)

                Spacer()

                Button {
                    showAddMilestone = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if milestoneTasks.isEmpty && !showAddMilestone {
                Text("No milestones")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 8) {
                    ForEach(milestoneTasks, id: \.id) { task in
                        MilestoneRow(task: task, taskVM: taskVM, onDelete: {
                            taskVM.deleteTask(task)
                        })
                    }

                    // Add milestone inline
                    if showAddMilestone {
                        HStack(spacing: 10) {
                            Image(systemName: "circle")
                                .font(.title3)
                                .foregroundStyle(.secondary)

                            TextField("New milestone...", text: $newMilestoneTitle)
                                .textFieldStyle(.plain)
                                .focused($isMilestoneFieldFocused)
                                .onSubmit {
                                    addMilestone()
                                }

                            Button {
                                addMilestone()
                            } label: {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                            .buttonStyle(.plain)
                            .disabled(newMilestoneTitle.isEmpty)

                            Button {
                                showAddMilestone = false
                                newMilestoneTitle = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(.quaternary.opacity(0.5))
                        )
                        .onAppear {
                            isMilestoneFieldFocused = true
                        }
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.background)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
    }

    private func addMilestone() {
        guard !newMilestoneTitle.isEmpty else { return }
        taskVM.createTask(in: project, title: newMilestoneTitle)
        newMilestoneTitle = ""
        showAddMilestone = false
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }
}

// MARK: - Supporting Views

struct StudentInfoCardContent: View {
    @ObservedObject var thesisData: ThesisData

    var body: some View {
        if thesisData.isDeleted || thesisData.managedObjectContext == nil {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 24) {
                    // Left column
                    VStack(alignment: .leading, spacing: 12) {
                        InfoRow(label: "Student", value: thesisData.studentName ?? "Not set", icon: "person")
                        InfoRow(label: "Email", value: thesisData.studentEmail ?? "Not set", icon: "envelope")
                    }

                    // Right column
                    VStack(alignment: .leading, spacing: 12) {
                        InfoRow(label: "Thesis Title", value: thesisData.thesisTitle ?? "Not set", icon: "doc.text")
                        if let endDate = thesisData.expectedEndDate {
                            InfoRow(label: "Expected End", value: formatDate(endDate), icon: "calendar")
                        } else {
                            InfoRow(label: "Expected End", value: "Not set", icon: "calendar")
                        }
                    }
                }

                if let notes = thesisData.notes, !notes.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(notes)
                            .font(.callout)
                    }
                }
            }
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.callout)
            }
        }
    }
}

struct StatItem: View {
    let count: Int
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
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

struct MeetingRow: View {
    @ObservedObject var meeting: Meeting
    @ObservedObject var projectVM: ProjectViewModel
    @State private var isExpanded = false
    @State private var showEditSheet = false

    var body: some View {
        if meeting.isDeleted || meeting.managedObjectContext == nil {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation { isExpanded.toggle() }
                } label: {
                    HStack {
                        Image(systemName: "calendar")
                            .font(.caption)
                            .foregroundStyle(.blue)

                        if let date = meeting.date {
                            Text(formatDate(date))
                                .font(.callout.bold())
                        }

                        Spacer()

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)

                if isExpanded {
                    VStack(alignment: .leading, spacing: 8) {
                        if let notes = meeting.notes, !notes.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Notes")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(notes)
                                    .font(.caption)
                            }
                        }

                        if let actionItems = meeting.actionItems, !actionItems.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Action Items")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(actionItems)
                                    .font(.caption)
                            }
                        }

                        HStack {
                            Spacer()
                            Button("Delete", role: .destructive) {
                                projectVM.deleteMeeting(meeting)
                            }
                            .font(.caption)
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                        }
                    }
                    .padding(.leading, 20)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary.opacity(0.5))
            )
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }
}

struct MilestoneRow: View {
    @ObservedObject var task: Task
    @ObservedObject var taskVM: TaskViewModel
    @Environment(\.managedObjectContext) private var viewContext
    var onDelete: (() -> Void)?

    @State private var isEditing = false
    @State private var editedTitle = ""

    private var isDone: Bool {
        task.isDeleted ? false : task.status == "done"
    }

    var body: some View {
        if task.isDeleted || task.managedObjectContext == nil {
            EmptyView()
        } else {
            HStack(spacing: 10) {
                Button {
                    task.status = isDone ? "todo" : "done"
                    try? viewContext.save()
                } label: {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isDone ? .green : .secondary)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    if isEditing {
                        TextField("Milestone", text: $editedTitle)
                            .textFieldStyle(.plain)
                            .font(.callout)
                            .onSubmit {
                                saveEdit()
                            }
                            .onExitCommand {
                                isEditing = false
                            }
                    } else {
                        Text(task.title ?? "Milestone")
                            .font(.callout)
                            .strikethrough(isDone)
                            .foregroundStyle(isDone ? .secondary : .primary)
                    }

                    if let notes = task.notes, !notes.isEmpty, !isEditing {
                        Text(notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if isEditing {
                    Button {
                        saveEdit()
                    } label: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)

                    Button {
                        isEditing = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .contextMenu {
                Button {
                    editedTitle = task.title ?? ""
                    isEditing = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }

                Divider()

                Button(role: .destructive) {
                    onDelete?()
                } label: {
                    Label("Delete Milestone", systemImage: "trash")
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isDone ? .green.opacity(0.1) : (isEditing ? Color(nsColor: .controlBackgroundColor) : .clear))
            )
        }
    }

    private func saveEdit() {
        if !editedTitle.isEmpty {
            task.title = editedTitle
            try? viewContext.save()
        }
        isEditing = false
    }
}

// MARK: - Thesis Description Tab
struct ThesisDescriptionTab: View {
    var thesisData: ThesisData?
    @ObservedObject var projectVM: ProjectViewModel
    @Environment(\.managedObjectContext) private var viewContext

    @State private var isEditingDescription = false
    @State private var editedDescription = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Thesis Title Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Thesis Title")
                            .font(.headline)
                        Spacer()
                    }

                    if let title = thesisData?.thesisTitle, !title.isEmpty {
                        Text(title)
                            .font(.title3)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.quaternary.opacity(0.5))
                            )
                    } else {
                        Text("No title set")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.quaternary.opacity(0.5))
                            )
                    }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.background)
                        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
                )

                // Description Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Topic Description")
                            .font(.headline)

                        Spacer()

                        if isEditingDescription {
                            Button("Cancel") {
                                isEditingDescription = false
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("Save") {
                                saveDescription()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        } else {
                            Button {
                                editedDescription = thesisData?.thesisDescription ?? ""
                                isEditingDescription = true
                            } label: {
                                Label("Edit", systemImage: "pencil")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    if isEditingDescription {
                        TextEditor(text: $editedDescription)
                            .font(.body)
                            .frame(minHeight: 200)
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.background)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.accentColor, lineWidth: 2)
                            )
                    } else {
                        if let description = thesisData?.thesisDescription, !description.isEmpty {
                            Text(description)
                                .font(.body)
                                .padding()
                                .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(.quaternary.opacity(0.5))
                                )
                        } else {
                            VStack(spacing: 12) {
                                Image(systemName: "doc.text")
                                    .font(.title)
                                    .foregroundStyle(.secondary)
                                Text("No description yet")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                Text("Click Edit to add a description of the thesis topic, research questions, methodology, etc.")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.quaternary.opacity(0.5))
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

                // Notes Section
                VStack(alignment: .leading, spacing: 12) {
                    Text("Supervisor Notes")
                        .font(.headline)

                    if let notes = thesisData?.notes, !notes.isEmpty {
                        Text(notes)
                            .font(.callout)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.quaternary.opacity(0.5))
                            )
                    } else {
                        Text("No notes")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(.quaternary.opacity(0.5))
                            )
                    }
                }
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.background)
                        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
                )
            }
            .padding(24)
        }
    }

    private func saveDescription() {
        thesisData?.thesisDescription = editedDescription
        try? viewContext.save()
        isEditingDescription = false
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var selectedItem: SidebarItem? = .today

        var body: some View {
            let context = PersistenceController.preview.container.viewContext
            let project = Project(context: context)
            project.id = UUID()
            project.name = "Test Thesis"
            project.projectType = "thesis_supervision"
            project.color = "#007AFF"

            return ThesisOverviewView(
                project: project,
                projectVM: ProjectViewModel(context: context),
                taskVM: TaskViewModel(context: context),
                selectedItem: $selectedItem
            )
            .frame(width: 800, height: 600)
        }
    }
    return PreviewWrapper()
}
