import SwiftUI

struct IdeaGroupBox: View {
    @ObservedObject var group: IdeaGroup
    @ObservedObject var ideaVM: IdeaCanvasViewModel

    @State private var isEditing = false
    @State private var editedTitle = ""
    @State private var currentPosition: CGPoint = .zero
    @State private var isDragging = false

    private let groupColors = [
        "#007AFF",  // Blue
        "#34C759",  // Green
        "#FF9500",  // Orange
        "#FF3B30",  // Red
        "#AF52DE",  // Purple
        "#5856D6"   // Indigo
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Background
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(hex: group.color ?? "#007AFF").opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(hex: group.color ?? "#007AFF").opacity(0.4), lineWidth: 2)
                        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 4]))
                )

            // Title bar
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    if isEditing {
                        TextField("Group name", text: $editedTitle)
                            .textFieldStyle(.plain)
                            .font(.caption.bold())
                            .onSubmit {
                                ideaVM.updateGroup(group, title: editedTitle)
                                isEditing = false
                            }
                            .onExitCommand {
                                isEditing = false
                            }
                    } else {
                        Text(group.title?.isEmpty == false ? group.title! : "Untitled Group")
                            .font(.caption.bold())
                            .foregroundStyle(Color(hex: group.color ?? "#007AFF"))
                            .onTapGesture(count: 2) {
                                editedTitle = group.title ?? ""
                                isEditing = true
                            }
                    }

                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                Spacer()
            }
        }
        .frame(width: group.width, height: group.height)
        .position(currentPosition)
        .gesture(dragGesture)
        .contextMenu {
            Menu("Color") {
                ForEach(groupColors, id: \.self) { color in
                    Button {
                        ideaVM.updateGroup(group, color: color)
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(hex: color))
                                .frame(width: 12, height: 12)
                            Text(colorName(for: color))
                            if group.color == color {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Button {
                editedTitle = group.title ?? ""
                isEditing = true
            } label: {
                Label("Rename", systemImage: "pencil")
            }

            Divider()

            Button {
                ideaVM.deleteGroup(group, deleteIdeas: false)
            } label: {
                Label("Ungroup", systemImage: "rectangle.on.rectangle.slash")
            }

            Button(role: .destructive) {
                ideaVM.deleteGroup(group, deleteIdeas: true)
            } label: {
                Label("Delete Group & Ideas", systemImage: "trash")
            }
        }
        .onAppear {
            currentPosition = CGPoint(x: group.positionX + group.width / 2, y: group.positionY + group.height / 2)
        }
        .onChange(of: group.positionX) { _, newX in
            if !isDragging {
                currentPosition.x = newX + group.width / 2
            }
        }
        .onChange(of: group.positionY) { _, newY in
            if !isDragging {
                currentPosition.y = newY + group.height / 2
            }
        }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                isDragging = true
                currentPosition = CGPoint(
                    x: group.positionX + group.width / 2 + value.translation.width,
                    y: group.positionY + group.height / 2 + value.translation.height
                )
            }
            .onEnded { value in
                isDragging = false
                let newX = group.positionX + value.translation.width
                let newY = group.positionY + value.translation.height
                ideaVM.moveGroup(group, to: CGPoint(x: newX, y: newY))
            }
    }

    private func colorName(for hex: String) -> String {
        switch hex {
        case "#007AFF": return "Blue"
        case "#34C759": return "Green"
        case "#FF9500": return "Orange"
        case "#FF3B30": return "Red"
        case "#AF52DE": return "Purple"
        case "#5856D6": return "Indigo"
        default: return "Custom"
        }
    }
}
