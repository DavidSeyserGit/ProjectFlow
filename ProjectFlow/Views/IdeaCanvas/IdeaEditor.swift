import SwiftUI

struct IdeaEditor: View {
    @ObservedObject var idea: Idea
    @ObservedObject var ideaVM: IdeaCanvasViewModel
    var tagVM: TagViewModel?
    @Environment(\.dismiss) private var dismiss

    @State private var content: String = ""
    @State private var selectedColor: String = "#FFEB3B"
    @State private var newTagName: String = ""

    // Sticky note color palette
    private let stickyColors = [
        "#FFEB3B",  // Yellow
        "#A5D6A7",  // Green
        "#90CAF9",  // Blue
        "#F48FB1",  // Pink
        "#FFCC80",  // Orange
        "#CE93D8"   // Purple
    ]

    private var ideaTags: [Tag] {
        ideaVM.tags(for: idea)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Edit Idea")
                    .font(.headline)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Content text editor
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Content")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextEditor(text: $content)
                            .font(.body)
                            .frame(minHeight: 150)
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color(hex: selectedColor).opacity(0.3))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                            )
                    }

                    // Color picker
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Color")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 12) {
                            ForEach(stickyColors, id: \.self) { color in
                                Button {
                                    selectedColor = color
                                    ideaVM.updateIdea(idea, color: color)
                                } label: {
                                    Circle()
                                        .fill(Color(hex: color))
                                        .frame(width: 32, height: 32)
                                        .overlay(
                                            Circle()
                                                .stroke(selectedColor == color ? Color.primary : Color.clear, lineWidth: 3)
                                        )
                                        .overlay(
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.primary)
                                                .opacity(selectedColor == color ? 1 : 0)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Tags section
                    if let tagVM = tagVM {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Tags")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            // Quick tag creation
                            HStack {
                                TextField("New tag...", text: $newTagName)
                                    .textFieldStyle(.plain)
                                    .padding(8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(Color.secondary.opacity(0.1))
                                    )
                                    .onSubmit {
                                        createAndAddTag(tagVM: tagVM)
                                    }

                                Button {
                                    createAndAddTag(tagVM: tagVM)
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                }
                                .buttonStyle(.plain)
                                .disabled(newTagName.trimmingCharacters(in: .whitespaces).isEmpty)
                            }

                            let allTags = tagVM.allTags()

                            if !allTags.isEmpty {
                                FlowLayout(spacing: 8) {
                                    ForEach(allTags, id: \.id) { tag in
                                        TagChip(
                                            tag: tag,
                                            isSelected: ideaVM.hasTag(tag, on: idea),
                                            onTap: {
                                                ideaVM.toggleTag(tag, on: idea)
                                            }
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }

            Divider()

            // Footer
            HStack {
                Spacer()

                Button("Done") {
                    saveAndDismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding()
        }
        .frame(width: 400, height: 450)
        .onAppear {
            content = idea.content ?? ""
            selectedColor = idea.color ?? "#FFEB3B"
        }
        .onChange(of: content) { _, newValue in
            ideaVM.updateIdea(idea, content: newValue)
        }
    }

    private func saveAndDismiss() {
        ideaVM.updateIdea(idea, content: content, color: selectedColor)
        dismiss()
    }

    private func createAndAddTag(tagVM: TagViewModel) {
        let name = newTagName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }

        // Create the tag with a random color
        let colors = ["#007AFF", "#34C759", "#FF9500", "#FF3B30", "#AF52DE", "#5856D6"]
        let randomColor = colors.randomElement() ?? "#007AFF"
        let tag = tagVM.createTag(name: name, color: randomColor)

        // Add it to the idea
        ideaVM.addTag(tag, to: idea)

        // Clear the field
        newTagName = ""
    }
}

// MARK: - Tag Chip
struct TagChip: View {
    let tag: Tag
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(hex: tag.color ?? "#007AFF"))
                    .frame(width: 8, height: 8)
                Text(tag.name ?? "Tag")
                    .font(.caption)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(isSelected
                          ? Color(hex: tag.color ?? "#007AFF").opacity(0.25)
                          : Color.secondary.opacity(0.1))
            )
            .overlay(
                Capsule()
                    .stroke(isSelected ? Color(hex: tag.color ?? "#007AFF") : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Flow Layout
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = layout(in: proposal.width ?? 0, subviews: subviews)
        return CGSize(width: proposal.width ?? 0, height: result.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(in: bounds.width, subviews: subviews)

        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.origin.x, y: bounds.minY + frame.origin.y),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func layout(in width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)

            if x + size.width > width && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }

            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }

        return (frames, y + rowHeight)
    }
}
