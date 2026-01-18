import SwiftUI

struct ResourceRow: View {
    @ObservedObject var resource: Resource
    @ObservedObject var resourceVM: ResourceViewModel
    @State private var isHovering = false
    @State private var isEditing = false
    @State private var editedName = ""

    var body: some View {
        HStack(spacing: 12) {
            ResourceTypeIcon(resource: resource)

            VStack(alignment: .leading, spacing: 2) {
                if isEditing {
                    TextField("Name", text: $editedName, onCommit: {
                        resourceVM.renameResource(resource, newName: editedName)
                        isEditing = false
                    })
                    .textFieldStyle(.plain)
                    .font(.callout.weight(.medium))
                } else {
                    Text(displayName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    Text(formatFileSize(resource.fileSize))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if let date = resource.createdAt {
                        Text(formatResourceDate(date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            if isHovering {
                HStack(spacing: 4) {
                    Button {
                        resourceVM.openResource(resource)
                    } label: {
                        Image(systemName: "arrow.up.forward.square")
                    }
                    .buttonStyle(.plain)
                    .help("Open")

                    Button {
                        resourceVM.revealInFinder(resource)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.plain)
                    .help("Reveal in Finder")
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovering ? Color.primary.opacity(0.05) : Color.clear)
        )
        .onHover { isHovering = $0 }
        .onTapGesture(count: 2) {
            resourceVM.openResource(resource)
        }
        .contextMenu {
            ResourceContextMenu(resource: resource, resourceVM: resourceVM, isEditing: $isEditing, editedName: $editedName)
        }
    }

    private var displayName: String {
        let name = resource.fileName ?? "Unknown"
        let ext = resource.fileExtension ?? ""
        return ext.isEmpty ? name : "\(name).\(ext)"
    }
}
