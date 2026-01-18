import SwiftUI
import CoreData

struct TagsView: View {
    @ObservedObject var tagVM: TagViewModel
    @Binding var selectedItem: SidebarItem?

    @State private var showCreateTag = false
    @State private var newTagName = ""
    @State private var newTagColor = "#007AFF"
    @State private var editingTag: Tag?

    private let colors = ["#007AFF", "#34C759", "#FF9500", "#FF3B30", "#AF52DE", "#5856D6", "#FF2D55", "#00C7BE", "#8E8E93"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tags")
                            .font(.largeTitle.bold())
                        Text("Manage and organize your task tags")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        showCreateTag = true
                    } label: {
                        Label("New Tag", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }

                // Tags Grid
                let tags = tagVM.allTags()
                if tags.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tag")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        Text("No tags yet")
                            .font(.headline)
                        Text("Create tags to organize your tasks")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Create First Tag") {
                            showCreateTag = true
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 16)], spacing: 16) {
                        ForEach(tags, id: \.id) { tag in
                            TagCard(tag: tag, tagVM: tagVM, onSelect: {
                                selectedItem = .tag(tag)
                            }, onEdit: {
                                editingTag = tag
                            })
                        }
                    }
                }
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $showCreateTag) {
            CreateTagSheet(
                tagVM: tagVM,
                isPresented: $showCreateTag,
                colors: colors
            )
        }
        .sheet(item: $editingTag) { tag in
            EditTagSheet(
                tag: tag,
                tagVM: tagVM,
                isPresented: Binding(
                    get: { editingTag != nil },
                    set: { if !$0 { editingTag = nil } }
                ),
                colors: colors
            )
        }
    }
}

struct TagCard: View {
    @ObservedObject var tag: Tag
    @ObservedObject var tagVM: TagViewModel
    let onSelect: () -> Void
    let onEdit: () -> Void

    @State private var isHovering = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        if tag.isDeleted || tag.managedObjectContext == nil {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Circle()
                        .fill(Color(hex: tag.color ?? "#007AFF"))
                        .frame(width: 16, height: 16)

                    Text(tag.name ?? "Unnamed")
                        .font(.headline)

                    Spacer()

                    if isHovering {
                        Button {
                            onEdit()
                        } label: {
                            Image(systemName: "pencil")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                HStack {
                    let taskCount = tagVM.taskCount(for: tag)
                    let openCount = tagVM.openTaskCount(for: tag)

                    Text("\(taskCount) task\(taskCount == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if openCount > 0 && openCount != taskCount {
                        Text("(\(openCount) open)")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    Spacer()
                }
            }
            .padding()
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(.background)
                    .shadow(color: .black.opacity(isHovering ? 0.12 : 0.06), radius: isHovering ? 8 : 4, y: 2)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color(hex: tag.color ?? "#007AFF").opacity(0.3), lineWidth: 2)
            )
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isHovering = hovering
                }
            }
            .onTapGesture {
                onSelect()
            }
            .contextMenu {
                Button {
                    onSelect()
                } label: {
                    Label("View Tasks", systemImage: "list.bullet")
                }

                Button {
                    onEdit()
                } label: {
                    Label("Edit Tag", systemImage: "pencil")
                }

                Divider()

                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete Tag", systemImage: "trash")
                }
            }
            .alert("Delete Tag?", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    tagVM.deleteTag(tag)
                }
            } message: {
                Text("This will remove the tag from all tasks. This action cannot be undone.")
            }
        }
    }
}

struct CreateTagSheet: View {
    @ObservedObject var tagVM: TagViewModel
    @Binding var isPresented: Bool
    let colors: [String]

    @State private var name = ""
    @State private var selectedColor = "#007AFF"

    var body: some View {
        VStack(spacing: 20) {
            Text("New Tag")
                .font(.headline)

            TextField("Tag name", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 250)

            VStack(alignment: .leading, spacing: 8) {
                Text("Color")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    ForEach(colors, id: \.self) { color in
                        Circle()
                            .fill(Color(hex: color))
                            .frame(width: 28, height: 28)
                            .overlay {
                                if selectedColor == color {
                                    Image(systemName: "checkmark")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                }
                            }
                            .onTapGesture {
                                selectedColor = color
                            }
                    }
                }
            }

            HStack {
                Button("Cancel") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Create") {
                    if !name.isEmpty {
                        tagVM.createTag(name: name, color: selectedColor)
                        isPresented = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty)
            }
        }
        .padding(24)
    }
}

struct EditTagSheet: View {
    @ObservedObject var tag: Tag
    @ObservedObject var tagVM: TagViewModel
    @Binding var isPresented: Bool
    let colors: [String]

    @State private var name: String = ""
    @State private var selectedColor: String = "#007AFF"

    var body: some View {
        VStack(spacing: 20) {
            Text("Edit Tag")
                .font(.headline)

            TextField("Tag name", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 250)

            VStack(alignment: .leading, spacing: 8) {
                Text("Color")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    ForEach(colors, id: \.self) { color in
                        Circle()
                            .fill(Color(hex: color))
                            .frame(width: 28, height: 28)
                            .overlay {
                                if selectedColor == color {
                                    Image(systemName: "checkmark")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                }
                            }
                            .onTapGesture {
                                selectedColor = color
                            }
                    }
                }
            }

            HStack {
                Button("Cancel") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    if !name.isEmpty {
                        tagVM.updateTag(tag, name: name, color: selectedColor)
                        isPresented = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty)
            }
        }
        .padding(24)
        .onAppear {
            name = tag.name ?? ""
            selectedColor = tag.color ?? "#007AFF"
        }
    }
}

#Preview {
    struct PreviewWrapper: View {
        @State private var selectedItem: SidebarItem? = .tags

        var body: some View {
            TagsView(
                tagVM: TagViewModel(context: PersistenceController.preview.container.viewContext),
                selectedItem: $selectedItem
            )
        }
    }
    return PreviewWrapper()
}
