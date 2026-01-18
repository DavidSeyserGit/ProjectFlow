import SwiftUI
import CoreData

@MainActor
class IdeaCanvasViewModel: ObservableObject {
    @Published var selectedIdeas: Set<UUID> = []
    @Published var isConnecting: Bool = false
    @Published var connectionStartIdea: Idea? = nil
    @Published var editingIdea: Idea? = nil

    private let viewContext: NSManagedObjectContext

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.viewContext = context
    }

    // MARK: - Idea CRUD

    @discardableResult
    func createIdea(in project: Project, at position: CGPoint, color: String = "#FFEB3B") -> Idea {
        let idea = Idea(context: viewContext)
        idea.id = UUID()
        idea.content = ""
        idea.color = color
        idea.positionX = position.x
        idea.positionY = position.y
        idea.width = 200
        idea.createdAt = Date()
        idea.order = nextOrder(for: project)
        idea.project = project
        save()
        return idea
    }

    func updateIdea(_ idea: Idea, content: String? = nil, color: String? = nil) {
        if let content = content {
            idea.content = content
        }
        if let color = color {
            idea.color = color
        }
        save()
    }

    func moveIdea(_ idea: Idea, to position: CGPoint) {
        idea.positionX = position.x
        idea.positionY = position.y
        save()
    }

    func deleteIdea(_ idea: Idea) {
        // Remove from selection if selected
        if let id = idea.id {
            selectedIdeas.remove(id)
        }
        viewContext.delete(idea)
        save()
    }

    func deleteSelectedIdeas(in project: Project) {
        let ideasToDelete = ideas(for: project).filter { idea in
            guard let id = idea.id else { return false }
            return selectedIdeas.contains(id)
        }
        for idea in ideasToDelete {
            viewContext.delete(idea)
        }
        selectedIdeas.removeAll()
        save()
    }

    // MARK: - Connections

    func createConnection(from: Idea, to: Idea) {
        // Prevent self-connections
        guard from != to else { return }
        // Prevent duplicate connections
        guard !connectionExists(from: from, to: to) else { return }

        let connection = IdeaConnection(context: viewContext)
        connection.id = UUID()
        connection.fromIdea = from
        connection.toIdea = to
        connection.createdAt = Date()
        save()
    }

    func deleteConnection(_ connection: IdeaConnection) {
        viewContext.delete(connection)
        save()
    }

    func updateConnection(_ connection: IdeaConnection, lineStyle: String? = nil, color: String? = nil, lineWidth: Double? = nil) {
        if let lineStyle = lineStyle {
            connection.lineStyle = lineStyle
        }
        if let color = color {
            connection.color = color
        }
        if let lineWidth = lineWidth {
            connection.lineWidth = lineWidth
        }
        save()
    }

    func connectionExists(from: Idea, to: Idea) -> Bool {
        // Check both directions
        let fromConnections = from.connectionsFrom as? Set<IdeaConnection> ?? []
        let toConnections = from.connectionsTo as? Set<IdeaConnection> ?? []

        for conn in fromConnections {
            if conn.toIdea == to { return true }
        }
        for conn in toConnections {
            if conn.fromIdea == to { return true }
        }
        return false
    }

    func connections(for project: Project) -> [IdeaConnection] {
        let allIdeas = ideas(for: project)
        var allConnections: Set<IdeaConnection> = []

        for idea in allIdeas {
            if let fromConns = idea.connectionsFrom as? Set<IdeaConnection> {
                allConnections.formUnion(fromConns)
            }
        }

        return Array(allConnections)
    }

    // MARK: - Auto Layout

    func autoLayout(for project: Project, canvasWidth: CGFloat = 3000, canvasHeight: CGFloat = 2000) {
        let allIdeas = ideas(for: project)
        guard allIdeas.count > 1 else { return }

        let allConnections = connections(for: project)

        // Calculate grid layout with spacing
        let columns = max(1, Int(sqrt(Double(allIdeas.count))))
        let spacing: CGFloat = 280
        let startX: CGFloat = 200
        let startY: CGFloat = 150

        // Sort by connections - ideas with more connections go to center
        let connectionCounts = allIdeas.map { idea -> (Idea, Int) in
            let fromCount = (idea.connectionsFrom as? Set<IdeaConnection>)?.count ?? 0
            let toCount = (idea.connectionsTo as? Set<IdeaConnection>)?.count ?? 0
            return (idea, fromCount + toCount)
        }.sorted { $0.1 > $1.1 }

        // Position ideas in a grid, most connected in center
        var positions: [(Idea, CGPoint)] = []
        for (index, (idea, _)) in connectionCounts.enumerated() {
            let row = index / columns
            let col = index % columns
            let x = startX + CGFloat(col) * spacing
            let y = startY + CGFloat(row) * spacing
            positions.append((idea, CGPoint(x: x, y: y)))
        }

        // Apply force-directed adjustments for connected ideas
        for _ in 0..<50 {
            for connection in allConnections {
                guard let fromIdea = connection.fromIdea,
                      let toIdea = connection.toIdea,
                      let fromIndex = positions.firstIndex(where: { $0.0 == fromIdea }),
                      let toIndex = positions.firstIndex(where: { $0.0 == toIdea }) else { continue }

                let fromPos = positions[fromIndex].1
                let toPos = positions[toIndex].1
                let dx = toPos.x - fromPos.x
                let dy = toPos.y - fromPos.y
                let distance = sqrt(dx * dx + dy * dy)

                // Pull connected ideas closer (ideal distance ~200)
                let idealDistance: CGFloat = 220
                if distance > idealDistance {
                    let force = (distance - idealDistance) * 0.05
                    let nx = dx / distance
                    let ny = dy / distance
                    positions[fromIndex].1.x += nx * force
                    positions[fromIndex].1.y += ny * force
                    positions[toIndex].1.x -= nx * force
                    positions[toIndex].1.y -= ny * force
                }
            }

            // Push overlapping ideas apart
            for i in 0..<positions.count {
                for j in (i+1)..<positions.count {
                    let dx = positions[j].1.x - positions[i].1.x
                    let dy = positions[j].1.y - positions[i].1.y
                    let distance = sqrt(dx * dx + dy * dy)
                    let minDistance: CGFloat = 240

                    if distance < minDistance && distance > 0 {
                        let force = (minDistance - distance) * 0.3
                        let nx = dx / distance
                        let ny = dy / distance
                        positions[i].1.x -= nx * force
                        positions[i].1.y -= ny * force
                        positions[j].1.x += nx * force
                        positions[j].1.y += ny * force
                    }
                }
            }
        }

        // Apply final positions with bounds checking
        for (idea, pos) in positions {
            idea.positionX = max(100, min(canvasWidth - 100, pos.x))
            idea.positionY = max(80, min(canvasHeight - 80, pos.y))
        }

        // Update group bounding boxes to fit their new idea positions
        for group in groups(for: project) {
            updateGroupBounds(group)
        }

        save()
    }

    // MARK: - Selection

    func toggleSelection(_ idea: Idea) {
        guard let id = idea.id else { return }
        if selectedIdeas.contains(id) {
            selectedIdeas.remove(id)
        } else {
            selectedIdeas.insert(id)
        }
    }

    func selectAll(in project: Project) {
        for idea in ideas(for: project) {
            if let id = idea.id {
                selectedIdeas.insert(id)
            }
        }
    }

    func clearSelection() {
        selectedIdeas.removeAll()
    }

    func isSelected(_ idea: Idea) -> Bool {
        guard let id = idea.id else { return false }
        return selectedIdeas.contains(id)
    }

    // MARK: - Conversion to Tasks

    func convertToTask(_ idea: Idea, using taskVM: TaskViewModel, tagVM: TagViewModel?) {
        guard let project = idea.project else { return }

        // Use content as title, or "New Task" if empty
        let title = (idea.content?.isEmpty == false) ? idea.content! : "New Task"

        taskVM.createTask(in: project, title: title, status: .todo)

        // Find the newly created task and copy tags
        if let tagVM = tagVM,
           let ideaTags = idea.tags as? Set<Tag>,
           !ideaTags.isEmpty {
            let tasks = taskVM.tasks(for: project, status: .todo)
            if let newTask = tasks.last {
                for tag in ideaTags {
                    tagVM.addTag(tag, to: newTask)
                }
            }
        }
    }

    func convertSelectedToTasks(in project: Project, using taskVM: TaskViewModel, tagVM: TagViewModel?) {
        let ideasToConvert = ideas(for: project).filter { idea in
            guard let id = idea.id else { return false }
            return selectedIdeas.contains(id)
        }

        for idea in ideasToConvert {
            convertToTask(idea, using: taskVM, tagVM: tagVM)
        }

        clearSelection()
    }

    // MARK: - Tags

    func addTag(_ tag: Tag, to idea: Idea) {
        let ideaTags = idea.mutableSetValue(forKey: "tags")
        ideaTags.add(tag)
        save()
    }

    func removeTag(_ tag: Tag, from idea: Idea) {
        let ideaTags = idea.mutableSetValue(forKey: "tags")
        ideaTags.remove(tag)
        save()
    }

    func toggleTag(_ tag: Tag, on idea: Idea) {
        if hasTag(tag, on: idea) {
            removeTag(tag, from: idea)
        } else {
            addTag(tag, to: idea)
        }
    }

    func hasTag(_ tag: Tag, on idea: Idea) -> Bool {
        guard let tags = idea.tags as? Set<Tag> else { return false }
        return tags.contains(tag)
    }

    func tags(for idea: Idea) -> [Tag] {
        guard let tags = idea.tags as? Set<Tag> else { return [] }
        return tags.sorted { ($0.name ?? "") < ($1.name ?? "") }
    }

    // MARK: - Groups

    @discardableResult
    func createGroup(in project: Project, title: String = "", color: String = "#007AFF") -> IdeaGroup {
        let group = IdeaGroup(context: viewContext)
        group.id = UUID()
        group.title = title
        group.color = color
        group.createdAt = Date()
        group.project = project
        group.positionX = 200
        group.positionY = 200
        group.width = 300
        group.height = 200
        save()
        return group
    }

    func createGroupFromSelected(in project: Project, title: String = "") -> IdeaGroup? {
        let selectedIdeaList = ideas(for: project).filter { idea in
            guard let id = idea.id else { return false }
            return selectedIdeas.contains(id)
        }
        guard !selectedIdeaList.isEmpty else { return nil }

        // Idea positions are CENTER points, so calculate actual edges
        // Card width is idea.width, card height is approximately 80-100
        let cardHeight: CGFloat = 90

        // Calculate bounding box from actual card edges
        let minX = selectedIdeaList.map { $0.positionX - $0.width / 2 }.min() ?? 100
        let minY = selectedIdeaList.map { $0.positionY - cardHeight / 2 }.min() ?? 100
        let maxX = selectedIdeaList.map { $0.positionX + $0.width / 2 }.max() ?? 400
        let maxY = selectedIdeaList.map { $0.positionY + cardHeight / 2 }.max() ?? 300

        let padding: CGFloat = 30
        let titleHeight: CGFloat = 30

        let group = IdeaGroup(context: viewContext)
        group.id = UUID()
        group.title = title
        group.color = "#007AFF"
        group.createdAt = Date()
        group.project = project
        group.positionX = minX - padding
        group.positionY = minY - padding - titleHeight
        group.width = (maxX - minX) + padding * 2
        group.height = (maxY - minY) + padding * 2 + titleHeight

        // Add ideas to group
        for idea in selectedIdeaList {
            idea.group = group
        }

        save()
        clearSelection()
        return group
    }

    func updateGroup(_ group: IdeaGroup, title: String? = nil, color: String? = nil) {
        if let title = title {
            group.title = title
        }
        if let color = color {
            group.color = color
        }
        save()
    }

    func resizeGroup(_ group: IdeaGroup, width: CGFloat, height: CGFloat) {
        group.width = max(200, width)
        group.height = max(150, height)
        save()
    }

    func moveGroup(_ group: IdeaGroup, to position: CGPoint) {
        let dx = position.x - group.positionX
        let dy = position.y - group.positionY
        group.positionX = position.x
        group.positionY = position.y

        // Move all ideas in the group
        if let ideas = group.ideas as? Set<Idea> {
            for idea in ideas {
                idea.positionX += dx
                idea.positionY += dy
            }
        }
        save()
    }

    func deleteGroup(_ group: IdeaGroup, deleteIdeas: Bool = false) {
        if deleteIdeas {
            if let ideas = group.ideas as? Set<Idea> {
                for idea in ideas {
                    viewContext.delete(idea)
                }
            }
        } else {
            // Just ungroup - remove ideas from group
            if let ideas = group.ideas as? Set<Idea> {
                for idea in ideas {
                    idea.group = nil
                }
            }
        }
        viewContext.delete(group)
        save()
    }

    func groups(for project: Project) -> [IdeaGroup] {
        guard let groups = project.ideaGroups as? Set<IdeaGroup> else { return [] }
        return groups.sorted { ($0.createdAt ?? Date()) < ($1.createdAt ?? Date()) }
    }

    func updateGroupBounds(_ group: IdeaGroup) {
        guard let ideas = group.ideas as? Set<Idea>, !ideas.isEmpty else { return }

        // Idea positions are CENTER points, calculate actual card edges
        let cardHeight: CGFloat = 90

        let minX = ideas.map { $0.positionX - $0.width / 2 }.min() ?? 100
        let minY = ideas.map { $0.positionY - cardHeight / 2 }.min() ?? 100
        let maxX = ideas.map { $0.positionX + $0.width / 2 }.max() ?? 400
        let maxY = ideas.map { $0.positionY + cardHeight / 2 }.max() ?? 300

        let padding: CGFloat = 30
        let titleHeight: CGFloat = 30

        group.positionX = minX - padding
        group.positionY = minY - padding - titleHeight
        group.width = (maxX - minX) + padding * 2
        group.height = (maxY - minY) + padding * 2 + titleHeight
    }

    // MARK: - Query Helpers

    func ideas(for project: Project) -> [Idea] {
        guard let ideas = project.ideas as? Set<Idea> else { return [] }
        return ideas.sorted { $0.order < $1.order }
    }

    func findIdea(by id: UUID) -> Idea? {
        let request: NSFetchRequest<Idea> = Idea.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1

        do {
            return try viewContext.fetch(request).first
        } catch {
            print("Error fetching idea: \(error)")
            return nil
        }
    }

    private func nextOrder(for project: Project) -> Int32 {
        let existingIdeas = ideas(for: project)
        return (existingIdeas.last?.order ?? -1) + 1
    }

    private func save() {
        do {
            try viewContext.save()
        } catch {
            print("Error saving: \(error)")
        }
    }
}
