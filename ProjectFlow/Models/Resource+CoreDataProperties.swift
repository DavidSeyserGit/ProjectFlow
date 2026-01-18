import Foundation
import CoreData

extension Resource {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<Resource> {
        return NSFetchRequest<Resource>(entityName: "Resource")
    }

    @NSManaged public var createdAt: Date?
    @NSManaged public var fileExtension: String?
    @NSManaged public var fileName: String?
    @NSManaged public var fileSize: Int64
    @NSManaged public var id: UUID?
    @NSManaged public var localPath: String?
    @NSManaged public var mimeType: String?
    @NSManaged public var notes: String?
    @NSManaged public var project: Project?
}

extension Resource: Identifiable {
}
