import SwiftUI

struct ResourceContextMenu: View {
    let resource: Resource
    @ObservedObject var resourceVM: ResourceViewModel
    @Binding var isEditing: Bool
    @Binding var editedName: String

    var body: some View {
        Button {
            resourceVM.openResource(resource)
        } label: {
            Label("Open", systemImage: "arrow.up.forward.square")
        }

        Button {
            resourceVM.revealInFinder(resource)
        } label: {
            Label("Reveal in Finder", systemImage: "folder")
        }

        Divider()

        Button {
            editedName = resource.fileName ?? ""
            isEditing = true
        } label: {
            Label("Rename", systemImage: "pencil")
        }

        if let url = resourceVM.fileURL(for: resource) {
            ShareLink(item: url) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }

        Divider()

        Button(role: .destructive) {
            resourceVM.deleteResource(resource)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}
