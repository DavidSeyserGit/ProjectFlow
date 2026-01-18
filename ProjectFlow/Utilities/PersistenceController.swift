import CoreData

struct PersistenceController {
    static let shared = PersistenceController()

    static var preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext

        // Create sample project
        let project = Project(context: viewContext)
        project.id = UUID()
        project.name = "Sample Project"
        project.color = "#007AFF"
        project.createdAt = Date()

        // Create sample tasks
        let statuses = ["todo", "inProgress", "done"]
        let titles = ["Design mockups", "Build UI components", "Write tests", "Deploy to TestFlight", "Fix bugs"]

        for (index, title) in titles.enumerated() {
            let task = Task(context: viewContext)
            task.id = UUID()
            task.title = title
            task.status = statuses[index % 3]
            task.priority = Int16(index % 4)
            task.order = Int32(index)
            task.project = project
        }

        do {
            try viewContext.save()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
        return result
    }()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "ProjectFlow")

        if inMemory {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }

        container.loadPersistentStores { _, error in
            if let error = error as NSError? {
                fatalError("Unresolved error \(error), \(error.userInfo)")
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    func save() {
        let context = container.viewContext
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                let nsError = error as NSError
                print("Unresolved error \(nsError), \(nsError.userInfo)")
            }
        }
    }
}
