import Foundation
import UniformTypeIdentifiers

@MainActor
class ResourceStorageManager: ObservableObject {
    static let shared = ResourceStorageManager()

    private let fileManager = FileManager.default

    // MARK: - Supported File Types

    static let supportedTypes: [UTType] = [
        .image,
        .pdf,
        .plainText,
        .rtf,
        .rtfd,
        .html,
        .json,
        .xml,
        .sourceCode,
        .data
    ]

    static let maxFileSize: Int64 = 100 * 1024 * 1024 // 100MB

    // MARK: - Directory Management

    /// Base directory: ~/Library/Application Support/ProjectFlow/Resources
    var resourcesDirectory: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ProjectFlow/Resources", isDirectory: true)
    }

    /// Get directory for a specific project
    func projectDirectory(for projectID: UUID) -> URL {
        resourcesDirectory.appendingPathComponent(projectID.uuidString, isDirectory: true)
    }

    /// Ensure the project directory exists
    func ensureDirectoryExists(for projectID: UUID) throws -> URL {
        let directory = projectDirectory(for: projectID)
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return directory
    }

    // MARK: - File Operations

    /// Copy a file to the resources directory
    /// Returns: (localPath, fileSize, mimeType)
    func copyFile(from sourceURL: URL, projectID: UUID, resourceID: UUID) throws -> (localPath: String, fileSize: Int64, mimeType: String) {
        // Ensure we have access to the file
        let accessing = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        // Validate the file
        let validation = try validateFile(at: sourceURL)
        guard validation.isSupported else {
            throw ResourceError.unsupportedFileType
        }

        // Create destination directory
        let projectDir = try ensureDirectoryExists(for: projectID)

        // Build destination path
        let fileExtension = sourceURL.pathExtension
        let destinationFileName = resourceID.uuidString + (fileExtension.isEmpty ? "" : ".\(fileExtension)")
        let destinationURL = projectDir.appendingPathComponent(destinationFileName)

        // Copy the file
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: sourceURL, to: destinationURL)

        // Return relative path (projectID/filename)
        let localPath = "\(projectID.uuidString)/\(destinationFileName)"

        return (localPath, validation.size, validation.mimeType)
    }

    /// Delete a file from the resources directory
    func deleteFile(localPath: String) throws {
        let fileURL = fileURL(for: localPath)
        if fileManager.fileExists(atPath: fileURL.path) {
            try fileManager.removeItem(at: fileURL)
        }
    }

    /// Get full URL for a local path
    func fileURL(for localPath: String) -> URL {
        resourcesDirectory.appendingPathComponent(localPath)
    }

    /// Check if a file exists
    func fileExists(localPath: String) -> Bool {
        fileManager.fileExists(atPath: fileURL(for: localPath).path)
    }

    // MARK: - Validation

    /// Validate a file before importing
    func validateFile(at url: URL) throws -> (size: Int64, mimeType: String, isSupported: Bool) {
        // Get file attributes
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        let fileSize = (attributes[.size] as? Int64) ?? 0

        // Check size
        if fileSize > Self.maxFileSize {
            throw ResourceError.fileTooLarge(size: fileSize, maxSize: Self.maxFileSize)
        }

        // Determine MIME type
        let mimeType = mimeType(for: url)

        // Check if supported
        let isSupported = isFileTypeSupported(url)

        return (fileSize, mimeType, isSupported)
    }

    /// Check if a file type is supported
    func isFileTypeSupported(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else {
            return true // Allow unknown types
        }

        for supportedType in Self.supportedTypes {
            if type.conforms(to: supportedType) {
                return true
            }
        }

        // Also allow common document types
        let allowedExtensions = ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "keynote", "zip", "md"]
        return allowedExtensions.contains(url.pathExtension.lowercased())
    }

    /// Get MIME type for a file
    func mimeType(for url: URL) -> String {
        if let type = UTType(filenameExtension: url.pathExtension) {
            return type.preferredMIMEType ?? "application/octet-stream"
        }
        return "application/octet-stream"
    }

    // MARK: - Cleanup

    /// Delete all resources for a project
    func deleteProjectResources(projectID: UUID) throws {
        let projectDir = projectDirectory(for: projectID)
        if fileManager.fileExists(atPath: projectDir.path) {
            try fileManager.removeItem(at: projectDir)
        }
    }

    /// Clean up orphaned files that aren't in the valid paths set
    func cleanupOrphanedFiles(validPaths: Set<String>) throws {
        guard fileManager.fileExists(atPath: resourcesDirectory.path) else { return }

        let projectDirs = try fileManager.contentsOfDirectory(at: resourcesDirectory, includingPropertiesForKeys: nil)

        for projectDir in projectDirs {
            guard projectDir.hasDirectoryPath else { continue }

            let files = try fileManager.contentsOfDirectory(at: projectDir, includingPropertiesForKeys: nil)

            for file in files {
                let relativePath = "\(projectDir.lastPathComponent)/\(file.lastPathComponent)"
                if !validPaths.contains(relativePath) {
                    try fileManager.removeItem(at: file)
                }
            }

            // Remove empty project directories
            let remainingFiles = try fileManager.contentsOfDirectory(at: projectDir, includingPropertiesForKeys: nil)
            if remainingFiles.isEmpty {
                try fileManager.removeItem(at: projectDir)
            }
        }
    }
}

// MARK: - Errors

enum ResourceError: LocalizedError {
    case fileTooLarge(size: Int64, maxSize: Int64)
    case unsupportedFileType
    case fileNotFound
    case copyFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .fileTooLarge(let size, let maxSize):
            return "File is too large (\(formatBytes(size))). Maximum size is \(formatBytes(maxSize))."
        case .unsupportedFileType:
            return "This file type is not supported."
        case .fileNotFound:
            return "The file could not be found."
        case .copyFailed(let underlying):
            return "Failed to copy file: \(underlying.localizedDescription)"
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
