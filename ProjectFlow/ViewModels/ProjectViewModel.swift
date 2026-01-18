import SwiftUI
import CoreData

// MARK: - Project Type Enum
enum ProjectType: String, CaseIterable {
    case `default` = "default"
    case thesisSupervision = "thesis_supervision"

    var displayName: String {
        switch self {
        case .default: return "Regular Project"
        case .thesisSupervision: return "Thesis Supervision"
        }
    }

    var icon: String {
        switch self {
        case .default: return "folder"
        case .thesisSupervision: return "graduationcap"
        }
    }

    var description: String {
        switch self {
        case .default: return "Standard project with tasks and kanban board"
        case .thesisSupervision: return "Track student thesis progress, meetings, and milestones"
        }
    }
}

// MARK: - Project Template
struct ProjectTemplateTask {
    let title: String
    let notes: String?
    let status: String

    init(_ title: String, notes: String? = nil, status: String = "todo") {
        self.title = title
        self.notes = notes
        self.status = status
    }
}

enum ProjectTemplate: String, CaseIterable, Identifiable {
    case blank = "blank"
    case research = "research"
    case software = "software"
    case event = "event"
    case course = "course"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blank: return "Blank Project"
        case .research: return "Research Project"
        case .software: return "Software Development"
        case .event: return "Event Planning"
        case .course: return "Course / Semester"
        }
    }

    var icon: String {
        switch self {
        case .blank: return "doc"
        case .research: return "book.closed"
        case .software: return "chevron.left.forwardslash.chevron.right"
        case .event: return "calendar.badge.clock"
        case .course: return "studentdesk"
        }
    }

    var description: String {
        switch self {
        case .blank: return "Start fresh with an empty project"
        case .research: return "Literature review, methodology, analysis, writing phases"
        case .software: return "Planning, development, testing, deployment pipeline"
        case .event: return "Timeline with key milestones for event organization"
        case .course: return "Weekly structure with assignments and exams"
        }
    }

    var tasks: [ProjectTemplateTask] {
        switch self {
        case .blank:
            return []

        case .research:
            return [
                ProjectTemplateTask("Define research question", notes: "Clearly articulate the main research question and sub-questions"),
                ProjectTemplateTask("Literature review", notes: "Search and review relevant papers and publications"),
                ProjectTemplateTask("Develop methodology", notes: "Design the research methodology and approach"),
                ProjectTemplateTask("Data collection", notes: "Gather data according to the methodology"),
                ProjectTemplateTask("Data analysis", notes: "Analyze collected data"),
                ProjectTemplateTask("Write first draft", notes: "Complete initial draft of the paper/thesis"),
                ProjectTemplateTask("Revisions", notes: "Incorporate feedback and refine"),
                ProjectTemplateTask("Final submission", notes: "Prepare and submit final version")
            ]

        case .software:
            return [
                ProjectTemplateTask("Requirements gathering", notes: "Document functional and non-functional requirements"),
                ProjectTemplateTask("Technical design", notes: "Architecture and technical specifications"),
                ProjectTemplateTask("Set up development environment", notes: "Configure tools, repos, CI/CD"),
                ProjectTemplateTask("Core implementation", notes: "Build the main functionality"),
                ProjectTemplateTask("Write tests", notes: "Unit tests, integration tests"),
                ProjectTemplateTask("Code review", notes: "Peer review and refactoring"),
                ProjectTemplateTask("Testing & QA", notes: "Manual testing and bug fixes"),
                ProjectTemplateTask("Documentation", notes: "User docs, API docs, README"),
                ProjectTemplateTask("Deployment", notes: "Deploy to production"),
                ProjectTemplateTask("Post-launch monitoring", notes: "Monitor and address issues")
            ]

        case .event:
            return [
                ProjectTemplateTask("Define event goals", notes: "Purpose, target audience, success metrics"),
                ProjectTemplateTask("Set date and venue", notes: "Book location, confirm date"),
                ProjectTemplateTask("Create budget", notes: "Estimate costs and allocate funds"),
                ProjectTemplateTask("Plan agenda/program", notes: "Schedule, speakers, activities"),
                ProjectTemplateTask("Send invitations", notes: "Guest list, invites, RSVPs"),
                ProjectTemplateTask("Arrange catering", notes: "Food, beverages, dietary requirements"),
                ProjectTemplateTask("Prepare materials", notes: "Presentations, handouts, signage"),
                ProjectTemplateTask("Technical setup", notes: "AV equipment, projectors, microphones"),
                ProjectTemplateTask("Final walkthrough", notes: "Day-before checklist"),
                ProjectTemplateTask("Post-event follow-up", notes: "Thank you notes, feedback survey")
            ]

        case .course:
            return [
                ProjectTemplateTask("Review syllabus", notes: "Understand course structure and expectations"),
                ProjectTemplateTask("Set up study schedule", notes: "Block time for classes, study, assignments"),
                ProjectTemplateTask("Week 1-4: Foundation", notes: "Core concepts and introductory material"),
                ProjectTemplateTask("Assignment 1"),
                ProjectTemplateTask("Week 5-8: Deep dive", notes: "Advanced topics and applications"),
                ProjectTemplateTask("Midterm exam"),
                ProjectTemplateTask("Assignment 2"),
                ProjectTemplateTask("Week 9-12: Specialization", notes: "Elective topics and project work"),
                ProjectTemplateTask("Final project/paper"),
                ProjectTemplateTask("Final exam"),
                ProjectTemplateTask("Course review", notes: "Consolidate learnings, fill gaps")
            ]
        }
    }
}

// MARK: - Student Status Enum
enum StudentStatus: String, CaseIterable {
    case onTrack = "on_track"
    case atRisk = "at_risk"
    case behind = "behind"

    var displayName: String {
        switch self {
        case .onTrack: return "On Track"
        case .atRisk: return "At Risk"
        case .behind: return "Behind"
        }
    }

    var color: Color {
        switch self {
        case .onTrack: return .green
        case .atRisk: return .orange
        case .behind: return .red
        }
    }

    var icon: String {
        switch self {
        case .onTrack: return "checkmark.circle.fill"
        case .atRisk: return "exclamationmark.triangle.fill"
        case .behind: return "xmark.circle.fill"
        }
    }
}

@MainActor
class ProjectViewModel: ObservableObject {
    @Published var selectedProject: Project?

    private let viewContext: NSManagedObjectContext

    // Cache for frequently accessed queries (invalidated on save)
    private var rootProjectsCache: [Project]?
    private var thesisProjectsCache: [Project]?

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.viewContext = context
    }

    /// Invalidate all caches - call after any data modification
    private func invalidateCaches() {
        rootProjectsCache = nil
        thesisProjectsCache = nil
    }

    // MARK: - Create Projects

    func createProject(name: String, color: String = "#007AFF", parent: Project? = nil, type: ProjectType = .default, template: ProjectTemplate = .blank) {
        let project = Project(context: viewContext)
        project.id = UUID()
        project.name = name
        project.color = color
        project.createdAt = Date()
        project.isExpanded = true
        project.order = nextOrder(for: parent)
        project.projectType = type.rawValue

        if let parent = parent {
            project.parent = parent
            // Inherit color from parent if not specified
            if color == "#007AFF" {
                project.color = parent.color
            }
            // Note: type is NOT inherited - user can choose type for subprojects
        }

        save()

        // Apply template tasks
        if template != .blank {
            applyTemplate(template, to: project)
        }

        // Create thesis data and milestones for thesis supervision projects
        if type == .thesisSupervision {
            createThesisData(for: project)
            createThesisMilestones(for: project)
        }

        selectedProject = project
    }

    func createSubproject(name: String, in parent: Project) {
        createProject(name: name, color: parent.color ?? "#007AFF", parent: parent)
    }

    // MARK: - Project Type Helpers

    func isThesisSupervision(_ project: Project) -> Bool {
        project.projectType == ProjectType.thesisSupervision.rawValue
    }

    func projectType(for project: Project) -> ProjectType {
        guard let typeString = project.projectType,
              let type = ProjectType(rawValue: typeString) else {
            return .default
        }
        return type
    }

    // MARK: - Delete Projects

    func deleteProject(_ project: Project) {
        if selectedProject == project {
            selectedProject = nil
        }

        // Remove all links to/from this project before deleting
        let linked = linkedProjects(for: project)
        for linkedProject in linked {
            unlinkProjects(project, linkedProject)
        }

        viewContext.delete(project)
        save()
    }

    // MARK: - Update Projects

    func updateProject(_ project: Project, name: String? = nil, color: String? = nil) {
        if let name = name {
            project.name = name
        }
        if let color = color {
            project.color = color
        }
        save()
    }

    func toggleExpanded(_ project: Project) {
        project.isExpanded.toggle()
        save()
    }

    // MARK: - Move Projects

    func moveProject(_ project: Project, to newParent: Project?) {
        // Prevent moving a project into itself or its descendants
        if let newParent = newParent {
            if project == newParent || isDescendant(newParent, of: project) {
                return
            }
        }

        project.parent = newParent
        project.order = nextOrder(for: newParent)
        save()
    }

    private func isDescendant(_ potentialDescendant: Project, of ancestor: Project) -> Bool {
        let children = (ancestor.children as? Set<Project>) ?? []
        if children.contains(potentialDescendant) {
            return true
        }
        for child in children {
            if isDescendant(potentialDescendant, of: child) {
                return true
            }
        }
        return false
    }

    // MARK: - Query Helpers

    /// Get all tasks from a project and all its subprojects recursively
    func allTasks(for project: Project) -> [Task] {
        var tasks: [Task] = []

        // Add direct tasks
        if let projectTasks = project.tasks as? Set<Task> {
            tasks.append(contentsOf: projectTasks)
        }

        // Add tasks from all children recursively
        if let children = project.children as? Set<Project> {
            for child in children {
                tasks.append(contentsOf: allTasks(for: child))
            }
        }

        return tasks
    }

    /// Get tasks filtered by status from project and all subprojects
    func allTasks(for project: Project, status: TaskStatus) -> [Task] {
        allTasks(for: project).filter { $0.status == status.rawValue }
    }

    /// Check if a project has any subprojects
    func hasChildren(_ project: Project) -> Bool {
        guard let children = project.children as? Set<Project> else { return false }
        return !children.isEmpty
    }

    /// Get sorted children of a project
    func sortedChildren(of project: Project) -> [Project] {
        guard let children = project.children as? Set<Project> else { return [] }
        return children.sorted { $0.order < $1.order }
    }

    /// Get root-level projects (no parent) - cached for performance
    func rootProjects() -> [Project] {
        if let cached = rootProjectsCache {
            return cached
        }

        let request: NSFetchRequest<Project> = Project.fetchRequest()
        request.predicate = NSPredicate(format: "parent == nil")
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Project.order, ascending: true)]

        do {
            let projects = try viewContext.fetch(request)
            rootProjectsCache = projects
            return projects
        } catch {
            print("Error fetching root projects: \(error)")
            return []
        }
    }

    /// Get the depth level of a project in the hierarchy
    func depth(of project: Project) -> Int {
        var depth = 0
        var current = project
        while let parent = current.parent {
            depth += 1
            current = parent
        }
        return depth
    }

    // MARK: - Statistics for Overview

    struct ProjectStats {

        let totalTasks: Int
        let todoCount: Int
        let inProgressCount: Int
        let doneCount: Int
        let overdueCount: Int
        let subprojectCount: Int

        var completionPercentage: Double {
            guard totalTasks > 0 else { return 0 }
            return Double(doneCount) / Double(totalTasks) * 100
        }
    }

    func stats(for project: Project) -> ProjectStats {
        let tasks = allTasks(for: project)
        let now = Date()

        // Single-pass counting instead of 4 separate filter operations
        var todoCount = 0
        var inProgressCount = 0
        var doneCount = 0
        var overdueCount = 0

        for task in tasks {
            switch task.status {
            case "todo":
                todoCount += 1
                if let due = task.dueDate, due < now {
                    overdueCount += 1
                }
            case "inProgress":
                inProgressCount += 1
                if let due = task.dueDate, due < now {
                    overdueCount += 1
                }
            case "done":
                doneCount += 1
            default:
                break
            }
        }

        let subprojectCount = countAllDescendants(of: project)

        return ProjectStats(
            totalTasks: tasks.count,
            todoCount: todoCount,
            inProgressCount: inProgressCount,
            doneCount: doneCount,
            overdueCount: overdueCount,
            subprojectCount: subprojectCount
        )
    }

    private func countAllDescendants(of project: Project) -> Int {
        guard let children = project.children as? Set<Project> else { return 0 }
        var count = children.count
        for child in children {
            count += countAllDescendants(of: child)
        }
        return count
    }

    // MARK: - Project Linking (many-to-many relationships)

    /// Link two projects together (bidirectional)
    func linkProjects(_ project1: Project, _ project2: Project) {
        // Don't link a project to itself
        guard project1 != project2 else { return }

        // Add the link (Core Data handles the inverse automatically)
        let linked1 = project1.mutableSetValue(forKey: "linkedProjects")
        linked1.add(project2)

        save()
    }

    /// Unlink two projects
    func unlinkProjects(_ project1: Project, _ project2: Project) {
        let linked1 = project1.mutableSetValue(forKey: "linkedProjects")
        linked1.remove(project2)

        // Also remove from the inverse in case it was added there
        let linked2 = project2.mutableSetValue(forKey: "linkedProjects")
        linked2.remove(project1)

        save()
    }

    /// Get all projects linked to this project (from both directions)
    func linkedProjects(for project: Project) -> [Project] {
        var linked: Set<Project> = []

        // Projects this one links to
        if let outgoing = project.linkedProjects as? Set<Project> {
            linked.formUnion(outgoing)
        }

        // Projects that link to this one
        if let incoming = project.linkedBy as? Set<Project> {
            linked.formUnion(incoming)
        }

        return linked.sorted { ($0.name ?? "") < ($1.name ?? "") }
    }

    /// Check if two projects are linked
    func areLinked(_ project1: Project, _ project2: Project) -> Bool {
        linkedProjects(for: project1).contains(project2)
    }

    /// Get all projects except the given one (for link picker)
    func allProjectsExcept(_ project: Project) -> [Project] {
        let request: NSFetchRequest<Project> = Project.fetchRequest()
        request.predicate = NSPredicate(format: "id != %@", project.id! as CVarArg)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Project.name, ascending: true)]

        do {
            return try viewContext.fetch(request)
        } catch {
            print("Error fetching projects: \(error)")
            return []
        }
    }

    // MARK: - Ordering

    private func nextOrder(for parent: Project?) -> Int32 {
        if let parent = parent {
            let children = sortedChildren(of: parent)
            return (children.last?.order ?? -1) + 1
        } else {
            let roots = rootProjects()
            return (roots.last?.order ?? -1) + 1
        }
    }

    // MARK: - Template Application

    private func applyTemplate(_ template: ProjectTemplate, to project: Project) {
        for (index, templateTask) in template.tasks.enumerated() {
            let task = Task(context: viewContext)
            task.id = UUID()
            task.title = templateTask.title
            task.notes = templateTask.notes
            task.status = templateTask.status
            task.order = Int32(index)
            task.priority = 0
            task.project = project
        }
        save()
    }

    // MARK: - Persistence

    private func save() {
        invalidateCaches()
        do {
            try viewContext.save()
        } catch {
            print("Error saving: \(error)")
        }
    }

    // MARK: - Thesis Data Management

    /// Create thesis data for a project
    func createThesisData(for project: Project) {
        let thesisData = ThesisData(context: viewContext)
        thesisData.id = UUID()
        thesisData.status = StudentStatus.onTrack.rawValue
        thesisData.project = project
        save()
    }

    /// Update thesis data
    func updateThesisData(
        _ thesisData: ThesisData,
        studentName: String? = nil,
        studentEmail: String? = nil,
        thesisTitle: String? = nil,
        expectedEndDate: Date? = nil,
        notes: String? = nil
    ) {
        if let studentName = studentName {
            thesisData.studentName = studentName
        }
        if let studentEmail = studentEmail {
            thesisData.studentEmail = studentEmail
        }
        if let thesisTitle = thesisTitle {
            thesisData.thesisTitle = thesisTitle
        }
        if let expectedEndDate = expectedEndDate {
            thesisData.expectedEndDate = expectedEndDate
        }
        if let notes = notes {
            thesisData.notes = notes
        }
        save()
    }

    /// Set student status
    func setStudentStatus(_ project: Project, status: StudentStatus) {
        project.thesisData?.status = status.rawValue
        save()
    }

    /// Get student status for a project
    func studentStatus(for project: Project) -> StudentStatus {
        guard let statusString = project.thesisData?.status,
              let status = StudentStatus(rawValue: statusString) else {
            return .onTrack
        }
        return status
    }

    // MARK: - Meeting Management

    /// Add a meeting to a project
    func addMeeting(to project: Project, date: Date, notes: String, actionItems: String) {
        let meeting = Meeting(context: viewContext)
        meeting.id = UUID()
        meeting.date = date
        meeting.notes = notes
        meeting.actionItems = actionItems
        meeting.project = project
        save()
    }

    /// Update a meeting
    func updateMeeting(_ meeting: Meeting, date: Date? = nil, notes: String? = nil, actionItems: String? = nil) {
        if let date = date {
            meeting.date = date
        }
        if let notes = notes {
            meeting.notes = notes
        }
        if let actionItems = actionItems {
            meeting.actionItems = actionItems
        }
        save()
    }

    /// Delete a meeting
    func deleteMeeting(_ meeting: Meeting) {
        viewContext.delete(meeting)
        save()
    }

    /// Get all meetings for a project, sorted by date (newest first)
    func meetings(for project: Project) -> [Meeting] {
        guard let meetings = project.meetings as? Set<Meeting> else { return [] }
        return meetings.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Get the most recent meeting for a project
    func latestMeeting(for project: Project) -> Meeting? {
        meetings(for: project).first
    }

    // MARK: - Thesis Milestones

    /// Create standard thesis milestones as tasks
    func createThesisMilestones(for project: Project) {
        let milestones = [
            ("Proposal Approved", "Initial phase - thesis proposal accepted"),
            ("Literature Review Complete", "Research phase - comprehensive literature review done"),
            ("Methodology Defined", "Planning phase - research methodology established"),
            ("First Draft Submitted", "Writing phase - initial full draft submitted for review"),
            ("Revision Complete", "Refinement phase - incorporated feedback and revisions"),
            ("Defense Scheduled", "Final phase - thesis defense date set"),
            ("Thesis Submitted", "Completion - final thesis submitted")
        ]

        for (index, (title, notes)) in milestones.enumerated() {
            let task = Task(context: viewContext)
            task.id = UUID()
            task.title = title
            task.notes = notes
            task.status = "todo"
            task.priority = 0
            task.order = Int32(index)
            task.project = project
        }

        save()
    }

    // MARK: - Thesis Dashboard Helpers

    /// Get all thesis supervision projects - cached for performance
    func allThesisProjects() -> [Project] {
        if let cached = thesisProjectsCache {
            return cached
        }

        let request: NSFetchRequest<Project> = Project.fetchRequest()
        request.predicate = NSPredicate(format: "projectType == %@", ProjectType.thesisSupervision.rawValue)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Project.name, ascending: true)]

        do {
            let projects = try viewContext.fetch(request)
            thesisProjectsCache = projects
            return projects
        } catch {
            print("Error fetching thesis projects: \(error)")
            return []
        }
    }

    /// Get thesis projects filtered by status
    func thesisProjects(withStatus status: StudentStatus) -> [Project] {
        allThesisProjects().filter { project in
            studentStatus(for: project) == status
        }
    }

    /// Get thesis projects that need attention (at risk or behind)
    func thesisProjectsNeedingAttention() -> [Project] {
        allThesisProjects().filter { project in
            let status = studentStatus(for: project)
            return status == .atRisk || status == .behind
        }
    }
}
