import SwiftUI
import CoreData

@MainActor
class TagViewModel: ObservableObject {
    private let viewContext: NSManagedObjectContext

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.viewContext = context
    }

    // MARK: - Tag CRUD

    @discardableResult
    func createTag(name: String, color: String = "#007AFF") -> Tag {
        let tag = Tag(context: viewContext)
        tag.id = UUID()
        tag.name = name
        tag.color = color
        save()
        return tag
    }

    func updateTag(_ tag: Tag, name: String? = nil, color: String? = nil) {
        if let name = name {
            tag.name = name
        }
        if let color = color {
            tag.color = color
        }
        save()
    }

    func deleteTag(_ tag: Tag) {
        // Remove tag from all tasks first
        if let tasks = tag.tasks as? Set<Task> {
            for task in tasks {
                removeTag(tag, from: task)
            }
        }
        viewContext.delete(tag)
        save()
    }

    func allTags() -> [Tag] {
        let request: NSFetchRequest<Tag> = Tag.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Tag.name, ascending: true)]

        do {
            return try viewContext.fetch(request)
        } catch {
            print("Error fetching tags: \(error)")
            return []
        }
    }

    func tag(byName name: String) -> Tag? {
        let request: NSFetchRequest<Tag> = Tag.fetchRequest()
        request.predicate = NSPredicate(format: "name ==[c] %@", name)
        request.fetchLimit = 1

        do {
            return try viewContext.fetch(request).first
        } catch {
            print("Error fetching tag by name: \(error)")
            return nil
        }
    }

    // MARK: - Task-Tag Relationships

    func addTag(_ tag: Tag, to task: Task) {
        let taskTags = task.mutableSetValue(forKey: "tags")
        taskTags.add(tag)
        save()
    }

    func removeTag(_ tag: Tag, from task: Task) {
        let taskTags = task.mutableSetValue(forKey: "tags")
        taskTags.remove(tag)
        save()
    }

    func toggleTag(_ tag: Tag, on task: Task) {
        if hasTag(tag, on: task) {
            removeTag(tag, from: task)
        } else {
            addTag(tag, to: task)
        }
    }

    func hasTag(_ tag: Tag, on task: Task) -> Bool {
        guard let tags = task.tags as? Set<Tag> else { return false }
        return tags.contains(tag)
    }

    func tags(for task: Task) -> [Tag] {
        guard let tags = task.tags as? Set<Tag> else { return [] }
        return tags.sorted { ($0.name ?? "") < ($1.name ?? "") }
    }

    func tasks(with tag: Tag) -> [Task] {
        guard let tasks = tag.tasks as? Set<Task> else { return [] }
        return tasks.sorted { ($0.title ?? "") < ($1.title ?? "") }
    }

    func openTasks(with tag: Tag) -> [Task] {
        tasks(with: tag).filter { $0.status != "done" }
    }

    func taskCount(for tag: Tag) -> Int {
        (tag.tasks as? Set<Task>)?.count ?? 0
    }

    func openTaskCount(for tag: Tag) -> Int {
        openTasks(with: tag).count
    }

    // MARK: - Persistence

    private func save() {
        do {
            try viewContext.save()
        } catch {
            print("Error saving: \(error)")
        }
    }
}
