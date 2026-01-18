import SwiftUI
import CoreData
import UniformTypeIdentifiers

enum ResourceType: String, CaseIterable {
    case image
    case pdf
    case document
    case code
    case other

    var icon: String {
        switch self {
        case .image: return "photo"
        case .pdf: return "doc.text"
        case .document: return "doc"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .other: return "doc.fill"
        }
    }

    var displayName: String {
        switch self {
        case .image: return "Images"
        case .pdf: return "PDFs"
        case .document: return "Documents"
        case .code: return "Code"
        case .other: return "Other"
        }
    }

    var color: Color {
        switch self {
        case .image: return .purple
        case .pdf: return .red
        case .document: return .blue
        case .code: return .green
        case .other: return .gray
        }
    }

    static func from(mimeType: String) -> ResourceType {
        let mime = mimeType.lowercased()

        if mime.hasPrefix("image/") {
            return .image
        } else if mime == "application/pdf" {
            return .pdf
        } else if mime.hasPrefix("text/") {
            if mime.contains("html") || mime.contains("css") || mime.contains("javascript") {
                return .code
            }
            return .document
        } else if mime.contains("document") || mime.contains("word") || mime.contains("presentation") || mime.contains("spreadsheet") {
            return .document
        } else if mime.contains("json") || mime.contains("xml") || mime.contains("script") {
            return .code
        }

        return .other
    }

    static func from(fileExtension: String) -> ResourceType {
        let ext = fileExtension.lowercased()

        let imageExtensions = ["png", "jpg", "jpeg", "gif", "heic", "webp", "tiff", "bmp", "svg"]
        let pdfExtensions = ["pdf"]
        let documentExtensions = ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "keynote", "rtf", "txt", "md"]
        let codeExtensions = ["swift", "py", "js", "ts", "html", "css", "json", "xml", "yaml", "yml", "sh", "rb", "go", "rs", "java", "kt", "c", "cpp", "h"]

        if imageExtensions.contains(ext) { return .image }
        if pdfExtensions.contains(ext) { return .pdf }
        if documentExtensions.contains(ext) { return .document }
        if codeExtensions.contains(ext) { return .code }

        return .other
    }
}

@MainActor
class ResourceViewModel: ObservableObject {
    @Published var isImporting = false
    @Published var error: String?

    private let viewContext: NSManagedObjectContext
    private let storageManager = ResourceStorageManager.shared

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.viewContext = context
    }

    // MARK: - CRUD Operations

    func fetchResources(for project: Project) -> [Resource] {
        guard let resources = project.resources as? Set<Resource> else { return [] }
        return resources.sorted { ($0.createdAt ?? Date.distantPast) > ($1.createdAt ?? Date.distantPast) }
    }

    func resourceCount(for project: Project) -> Int {
        (project.resources as? Set<Resource>)?.count ?? 0
    }

    func addResource(to project: Project, from url: URL) async throws {
        guard let projectID = project.id else {
            throw ResourceError.fileNotFound
        }

        let resourceID = UUID()

        // Copy file and get metadata
        let (localPath, fileSize, mimeType) = try storageManager.copyFile(
            from: url,
            projectID: projectID,
            resourceID: resourceID
        )

        // Create Core Data entity
        let resource = Resource(context: viewContext)
        resource.id = resourceID
        resource.fileName = url.deletingPathExtension().lastPathComponent
        resource.fileExtension = url.pathExtension
        resource.fileSize = fileSize
        resource.mimeType = mimeType
        resource.localPath = localPath
        resource.createdAt = Date()
        resource.project = project

        save()
    }

    func addResources(to project: Project, from urls: [URL]) async throws {
        for url in urls {
            try await addResource(to: project, from: url)
        }
    }

    func updateResource(_ resource: Resource, notes: String?) {
        resource.notes = notes
        save()
    }

    func renameResource(_ resource: Resource, newName: String) {
        resource.fileName = newName
        save()
    }

    func deleteResource(_ resource: Resource) {
        // Delete file from disk
        if let localPath = resource.localPath {
            try? storageManager.deleteFile(localPath: localPath)
        }

        // Delete Core Data entity
        viewContext.delete(resource)
        save()
    }

    func deleteResources(_ resources: [Resource]) {
        for resource in resources {
            if let localPath = resource.localPath {
                try? storageManager.deleteFile(localPath: localPath)
            }
            viewContext.delete(resource)
        }
        save()
    }

    // MARK: - Queries

    func resourcesByType(for project: Project) -> [ResourceType: [Resource]] {
        let resources = fetchResources(for: project)
        var grouped: [ResourceType: [Resource]] = [:]

        for resource in resources {
            let type = ResourceType.from(fileExtension: resource.fileExtension ?? "")
            if grouped[type] == nil {
                grouped[type] = []
            }
            grouped[type]?.append(resource)
        }

        return grouped
    }

    func totalSize(for project: Project) -> Int64 {
        let resources = fetchResources(for: project)
        return resources.reduce(0) { $0 + $1.fileSize }
    }

    func search(query: String, in project: Project) -> [Resource] {
        guard !query.isEmpty else { return fetchResources(for: project) }

        let resources = fetchResources(for: project)
        let lowercasedQuery = query.lowercased()

        return resources.filter { resource in
            (resource.fileName?.lowercased().contains(lowercasedQuery) ?? false) ||
            (resource.fileExtension?.lowercased().contains(lowercasedQuery) ?? false) ||
            (resource.notes?.lowercased().contains(lowercasedQuery) ?? false)
        }
    }

    // MARK: - File Actions

    func openResource(_ resource: Resource) {
        guard let localPath = resource.localPath else { return }
        let url = storageManager.fileURL(for: localPath)
        NSWorkspace.shared.open(url)
    }

    func revealInFinder(_ resource: Resource) {
        guard let localPath = resource.localPath else { return }
        let url = storageManager.fileURL(for: localPath)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func fileURL(for resource: Resource) -> URL? {
        guard let localPath = resource.localPath else { return nil }
        let url = storageManager.fileURL(for: localPath)
        return storageManager.fileExists(localPath: localPath) ? url : nil
    }

    // MARK: - Import Helpers

    func canImport(_ providers: [NSItemProvider]) -> Bool {
        providers.contains { provider in
            ResourceStorageManager.supportedTypes.contains { type in
                provider.hasItemConformingToTypeIdentifier(type.identifier)
            }
        }
    }

    func importFromProviders(_ providers: [NSItemProvider], to project: Project) async throws {
        for provider in providers {
            for type in ResourceStorageManager.supportedTypes {
                if provider.hasItemConformingToTypeIdentifier(type.identifier) {
                    if let url = try await loadURL(from: provider, type: type) {
                        try await addResource(to: project, from: url)
                    }
                    break
                }
            }
        }
    }

    private func loadURL(from provider: NSItemProvider, type: UTType) async throws -> URL? {
        return try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else if let url = url {
                    // Copy to temp location since the provided URL is temporary
                    let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(url.lastPathComponent)
                    try? FileManager.default.removeItem(at: tempURL)
                    do {
                        try FileManager.default.copyItem(at: url, to: tempURL)
                        continuation.resume(returning: tempURL)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Persistence

    private func save() {
        do {
            try viewContext.save()
        } catch {
            print("Error saving: \(error)")
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Formatting Helpers

func formatFileSize(_ bytes: Int64) -> String {
    let formatter = ByteCountFormatter()
    formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
    formatter.countStyle = .file
    return formatter.string(fromByteCount: bytes)
}

func formatResourceDate(_ date: Date) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter.localizedString(for: date, relativeTo: Date())
}
