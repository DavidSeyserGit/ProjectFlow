import SwiftUI
import CoreData

enum AgentRequestStatus: String, CaseIterable {
    case pending = "pending"
    case processing = "processing"
    case completed = "completed"
    case failed = "failed"

    var displayName: String {
        switch self {
        case .pending: return "Pending"
        case .processing: return "Processing"
        case .completed: return "Completed"
        case .failed: return "Failed"
        }
    }

    var icon: String {
        switch self {
        case .pending: return "clock"
        case .processing: return "arrow.triangle.2.circlepath"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .pending: return .orange
        case .processing: return .blue
        case .completed: return .green
        case .failed: return .red
        }
    }
}

@MainActor
class AgentRequestViewModel: ObservableObject {
    @Published var requests: [AgentRequest] = []

    private let viewContext: NSManagedObjectContext

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.viewContext = context
        cleanupOldRequests()
        fetchRequests()
    }

    // MARK: - Fetching

    func fetchRequests() {
        // Refresh context to pick up external database changes (from Python agent)
        viewContext.refreshAllObjects()

        let request: NSFetchRequest<AgentRequest> = AgentRequest.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \AgentRequest.createdAt, ascending: false)]
        request.fetchLimit = 50

        do {
            requests = try viewContext.fetch(request)
        } catch {
            print("Error fetching agent requests: \(error)")
        }
    }

    // MARK: - Cleanup

    /// Removes requests from previous days and keeps only the newest 3
    private func cleanupOldRequests() {
        let request: NSFetchRequest<AgentRequest> = AgentRequest.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \AgentRequest.createdAt, ascending: false)]

        do {
            let allRequests = try viewContext.fetch(request)
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())

            for (index, agentRequest) in allRequests.enumerated() {
                let requestDate = agentRequest.createdAt ?? Date.distantPast
                let requestDay = calendar.startOfDay(for: requestDate)

                // Delete if from a previous day OR if beyond the newest 3
                if requestDay < today || index >= 3 {
                    viewContext.delete(agentRequest)
                }
            }

            save()
        } catch {
            print("Error cleaning up agent requests: \(error)")
        }
    }

    func pendingRequests() -> [AgentRequest] {
        requests.filter { $0.status == AgentRequestStatus.pending.rawValue }
    }

    func processingRequests() -> [AgentRequest] {
        requests.filter { $0.status == AgentRequestStatus.processing.rawValue }
    }

    func completedRequests() -> [AgentRequest] {
        requests.filter { $0.status == AgentRequestStatus.completed.rawValue }
    }

    func failedRequests() -> [AgentRequest] {
        requests.filter { $0.status == AgentRequestStatus.failed.rawValue }
    }

    func recentRequests(limit: Int = 10) -> [AgentRequest] {
        Array(requests.prefix(limit))
    }

    // MARK: - CRUD Operations

    @discardableResult
    func submitRequest(prompt: String, project: Project? = nil) -> AgentRequest {
        let request = AgentRequest(context: viewContext)
        request.id = UUID()
        request.prompt = prompt
        request.status = AgentRequestStatus.pending.rawValue
        request.createdAt = Date()
        request.targetProject = project

        save()
        fetchRequests()
        return request
    }

    func cancelRequest(_ request: AgentRequest) {
        // Only allow canceling pending requests
        guard request.status == AgentRequestStatus.pending.rawValue else { return }

        viewContext.delete(request)
        save()
        fetchRequests()
    }

    func retryRequest(_ request: AgentRequest) {
        // Only allow retrying failed requests
        guard request.status == AgentRequestStatus.failed.rawValue else { return }

        request.status = AgentRequestStatus.pending.rawValue
        request.errorMessage = nil
        request.processedAt = nil
        request.completedAt = nil

        save()
        fetchRequests()
    }

    func deleteRequest(_ request: AgentRequest) {
        viewContext.delete(request)
        save()
        fetchRequests()
    }

    // MARK: - Status Updates (for agent service to use)

    func markAsProcessing(_ request: AgentRequest) {
        request.status = AgentRequestStatus.processing.rawValue
        request.processedAt = Date()
        save()
        fetchRequests()
    }

    func markAsCompleted(_ request: AgentRequest, resultNotes: String? = nil) {
        request.status = AgentRequestStatus.completed.rawValue
        request.completedAt = Date()
        request.resultNotes = resultNotes
        save()
        fetchRequests()
    }

    func markAsFailed(_ request: AgentRequest, error: String) {
        request.status = AgentRequestStatus.failed.rawValue
        request.completedAt = Date()
        request.errorMessage = error
        save()
        fetchRequests()
    }

    // MARK: - Task Linking

    func linkTask(_ task: Task, to request: AgentRequest) {
        task.agentRequest = request
        task.createdByAgent = true
        save()
    }

    func tasksCreated(by request: AgentRequest) -> [Task] {
        guard let tasks = request.createdTasks as? Set<Task> else { return [] }
        return tasks.sorted { ($0.order) < ($1.order) }
    }

    // MARK: - Helpers

    func status(for request: AgentRequest) -> AgentRequestStatus {
        AgentRequestStatus(rawValue: request.status ?? "pending") ?? .pending
    }

    private func save() {
        do {
            try viewContext.save()
        } catch {
            print("Error saving agent request: \(error)")
        }
    }
}
