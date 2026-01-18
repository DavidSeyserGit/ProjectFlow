import SwiftUI

struct ResourceEmptyState: View {
    @Binding var showFilePicker: Bool
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.badge.plus")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                Text("No Resources")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text("Drop files here or click to add")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button {
                showFilePicker = true
            } label: {
                Label("Add Files", systemImage: "plus")
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    style: StrokeStyle(lineWidth: 2, dash: [8, 4])
                )
                .foregroundStyle(isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.3))
        )
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isDropTargeted ? Color.accentColor.opacity(0.05) : Color.clear)
        )
        .onDrop(of: ResourceStorageManager.supportedTypes, isTargeted: $isDropTargeted) { _ in
            // Handled by parent view
            false
        }
    }
}

#Preview {
    ResourceEmptyState(showFilePicker: .constant(false))
        .padding()
}
