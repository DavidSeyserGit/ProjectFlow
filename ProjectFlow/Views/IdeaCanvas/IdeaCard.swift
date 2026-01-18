import SwiftUI
import AppKit

struct IdeaCard: View {
    @ObservedObject var idea: Idea
    @ObservedObject var ideaVM: IdeaCanvasViewModel
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?
    var isSelected: Bool
    var onConnectionTap: () -> Void

    @State private var isHovering = false
    @State private var currentPosition: CGPoint = .zero
    @State private var isDragging = false
    @Environment(\.colorScheme) private var colorScheme

    private var ideaTags: [Tag] {
        ideaVM.tags(for: idea)
    }

    // Sticky note color palette
    private let stickyColors = [
        "#FFEB3B",  // Yellow
        "#A5D6A7",  // Green
        "#90CAF9",  // Blue
        "#F48FB1",  // Pink
        "#FFCC80",  // Orange
        "#CE93D8"   // Purple
    ]

    var body: some View {
        cardContent
            .padding(12)
            .frame(width: idea.width)
            .frame(minHeight: 80)
            .background(cardBackground)
            .overlay(selectionOverlay)
            .scaleEffect(isDragging ? 1.02 : 1.0)
            .position(currentPosition)
            .gesture(dragGesture)
            .onTapGesture(perform: handleTap)
            .onHover { hovering in
                isHovering = hovering
            }
            .contextMenu {
                contextMenuContent
            }
            .onAppear {
                currentPosition = CGPoint(x: idea.positionX, y: idea.positionY)
            }
            .onChange(of: idea.positionX) { _, newX in
                if !isDragging {
                    currentPosition.x = newX
                }
            }
            .onChange(of: idea.positionY) { _, newY in
                if !isDragging {
                    currentPosition.y = newY
                }
            }
    }

    @ViewBuilder
    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            if idea.content?.isEmpty == false {
                Text(idea.content!)
                    .font(.system(size: 14))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(nil)
            } else {
                Text("Click to edit...")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !ideaTags.isEmpty {
                tagsView
            }
        }
    }

    @ViewBuilder
    private var tagsView: some View {
        HStack(spacing: 6) {
            ForEach(ideaTags.prefix(3), id: \.id) { tag in
                tagPill(for: tag)
            }
            if ideaTags.count > 3 {
                Text("+\(ideaTags.count - 3)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func tagPill(for tag: Tag) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color(hex: tag.color ?? "#007AFF"))
                .frame(width: 6, height: 6)
            Text(tag.name ?? "")
                .font(.caption2)
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(Color(hex: tag.color ?? "#007AFF").opacity(0.2))
        )
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color(hex: idea.color ?? "#FFEB3B"))
            .shadow(
                color: .black.opacity(isHovering || isDragging ? 0.25 : 0.15),
                radius: isHovering || isDragging ? 8 : 4,
                x: 2,
                y: isHovering || isDragging ? 4 : 2
            )
    }

    private var selectionOverlay: some View {
        RoundedRectangle(cornerRadius: 4)
            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 3)
    }

    private func handleTap() {
        if ideaVM.isConnecting {
            onConnectionTap()
        } else if NSEvent.modifierFlags.contains(.command) {
            ideaVM.toggleSelection(idea)
        } else {
            ideaVM.editingIdea = idea
        }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                isDragging = true
                currentPosition = CGPoint(
                    x: idea.positionX + value.translation.width,
                    y: idea.positionY + value.translation.height
                )
            }
            .onEnded { value in
                isDragging = false
                let newX = idea.positionX + value.translation.width
                let newY = idea.positionY + value.translation.height
                ideaVM.moveIdea(idea, to: CGPoint(x: newX, y: newY))
            }
    }

    @ViewBuilder
    private var contextMenuContent: some View {
        Button {
            ideaVM.editingIdea = idea
        } label: {
            Label("Edit", systemImage: "pencil")
        }

        Divider()

        Button {
            ideaVM.convertToTask(idea, using: taskVM, tagVM: tagVM)
        } label: {
            Label("Convert to Task", systemImage: "checklist")
        }

        Divider()

        Menu("Color") {
            ForEach(stickyColors, id: \.self) { color in
                Button {
                    ideaVM.updateIdea(idea, color: color)
                } label: {
                    HStack {
                        Circle()
                            .fill(Color(hex: color))
                            .frame(width: 12, height: 12)
                        Text(colorName(for: color))
                    }
                }
            }
        }

        if let tagVM = tagVM {
            Menu("Tags") {
                let allTags = tagVM.allTags()
                if allTags.isEmpty {
                    Text("No tags created yet")
                } else {
                    ForEach(allTags, id: \.id) { tag in
                        Button {
                            ideaVM.toggleTag(tag, on: idea)
                        } label: {
                            HStack {
                                Circle()
                                    .fill(Color(hex: tag.color ?? "#007AFF"))
                                    .frame(width: 8, height: 8)
                                Text(tag.name ?? "Tag")
                                Spacer()
                                if ideaVM.hasTag(tag, on: idea) {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }
        }

        Divider()

        Button(role: .destructive) {
            ideaVM.deleteIdea(idea)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private func colorName(for hex: String) -> String {
        switch hex {
        case "#FFEB3B": return "Yellow"
        case "#A5D6A7": return "Green"
        case "#90CAF9": return "Blue"
        case "#F48FB1": return "Pink"
        case "#FFCC80": return "Orange"
        case "#CE93D8": return "Purple"
        default: return "Custom"
        }
    }
}
