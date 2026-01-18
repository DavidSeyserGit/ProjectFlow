import SwiftUI
import CoreData

struct IdeaCanvasView: View {
    @ObservedObject var project: Project
    @ObservedObject var ideaVM: IdeaCanvasViewModel
    @ObservedObject var taskVM: TaskViewModel
    var tagVM: TagViewModel?

    @FetchRequest private var ideas: FetchedResults<Idea>

    @State private var mouseLocation: CGPoint = .zero
    @State private var showDeleteConfirmation = false
    @State private var showHelp = false

    // Sticky note color palette
    private let stickyColors = [
        "#FFEB3B",  // Yellow
        "#A5D6A7",  // Green
        "#90CAF9",  // Blue
        "#F48FB1",  // Pink
        "#FFCC80",  // Orange
        "#CE93D8"   // Purple
    ]

    init(project: Project, ideaVM: IdeaCanvasViewModel, taskVM: TaskViewModel, tagVM: TagViewModel?) {
        self.project = project
        self.ideaVM = ideaVM
        self.taskVM = taskVM
        self.tagVM = tagVM

        // Set up fetch request for ideas in this project
        _ideas = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \Idea.order, ascending: true)],
            predicate: NSPredicate(format: "project == %@", project),
            animation: .default
        )
    }

    private var connections: [IdeaConnection] {
        ideaVM.connections(for: project)
    }

    private var groups: [IdeaGroup] {
        ideaVM.groups(for: project)
    }

    private let canvasWidth: CGFloat = 3000
    private let canvasHeight: CGFloat = 2000

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Canvas background - fills entire canvas
            canvasBackground
                .frame(width: canvasWidth, height: canvasHeight)

            // Groups (drawn behind everything except background)
            ForEach(groups, id: \.objectID) { group in
                IdeaGroupBox(group: group, ideaVM: ideaVM)
            }

            // Connection lines (drawn behind ideas)
            ConnectionsOverlay(connections: connections, ideaVM: ideaVM)
                .frame(width: canvasWidth, height: canvasHeight)

            // Preview line when connecting
            if ideaVM.isConnecting, let startIdea = ideaVM.connectionStartIdea {
                ConnectionPreviewLine(
                    from: CGPoint(x: startIdea.positionX, y: startIdea.positionY),
                    to: mouseLocation
                )
                .frame(width: canvasWidth, height: canvasHeight)
            }

            // Ideas
            ForEach(ideas, id: \.objectID) { idea in
                IdeaCard(
                    idea: idea,
                    ideaVM: ideaVM,
                    taskVM: taskVM,
                    tagVM: tagVM,
                    isSelected: ideaVM.isSelected(idea),
                    onConnectionTap: {
                        handleConnectionTap(idea)
                    }
                )
            }
        }
        .frame(width: canvasWidth, height: canvasHeight)
        .onContinuousHover { phase in
            // Only track mouse when connecting
            guard ideaVM.isConnecting else { return }
            switch phase {
            case .active(let location):
                mouseLocation = location
            case .ended:
                break
            }
        }
        .toolbar {
            toolbarContent
        }
        .sheet(item: $ideaVM.editingIdea) { idea in
            IdeaEditor(idea: idea, ideaVM: ideaVM, tagVM: tagVM)
        }
        .confirmationDialog(
            "Delete \(ideaVM.selectedIdeas.count) ideas?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                ideaVM.deleteSelectedIdeas(in: project)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This action cannot be undone.")
        }
        .focusable()
        .onKeyPress(.escape) {
            if ideaVM.isConnecting {
                ideaVM.isConnecting = false
                ideaVM.connectionStartIdea = nil
                return .handled
            }
            return .ignored
        }
        .onKeyPress("c", phases: .down) { keyPress in
            guard keyPress.modifiers.contains(.option) else { return .ignored }
            ideaVM.isConnecting.toggle()
            if !ideaVM.isConnecting {
                ideaVM.connectionStartIdea = nil
            }
            return .handled
        }
        .onKeyPress("g", phases: .down) { keyPress in
            guard keyPress.modifiers.contains(.option) else { return .ignored }
            if !ideaVM.selectedIdeas.isEmpty {
                ideaVM.createGroupFromSelected(in: project)
                return .handled
            }
            return .ignored
        }
    }

    private var canvasBackground: some View {
        Color(NSColor.windowBackgroundColor)
            .overlay(dotGrid)
            .gesture(
                SpatialTapGesture()
                    .onEnded { event in
                        ideaVM.clearSelection()

                        if ideaVM.isConnecting {
                            ideaVM.isConnecting = false
                            ideaVM.connectionStartIdea = nil
                        } else {
                            let idea = ideaVM.createIdea(in: project, at: event.location)
                            ideaVM.editingIdea = idea
                        }
                    }
            )
    }

    private var dotGrid: some View {
        Canvas { context, size in
            let spacing: CGFloat = 30
            let dotSize: CGFloat = 2

            for x in stride(from: 0, to: size.width, by: spacing) {
                for y in stride(from: 0, to: size.height, by: spacing) {
                    let dot = Path(ellipseIn: CGRect(
                        x: x - dotSize / 2,
                        y: y - dotSize / 2,
                        width: dotSize,
                        height: dotSize
                    ))
                    context.fill(dot, with: .color(.secondary.opacity(0.2)))
                }
            }
        }
        .drawingGroup() // Rasterize for better performance
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            // New idea button with color picker
            Menu {
                ForEach(stickyColors, id: \.self) { color in
                    Button {
                        let idea = ideaVM.createIdea(in: project, at: CGPoint(x: 400, y: 300), color: color)
                        ideaVM.editingIdea = idea
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(hex: color))
                                .frame(width: 12, height: 12)
                            Text(colorName(for: color))
                        }
                    }
                }
            } label: {
                Label("New Idea", systemImage: "plus.square.fill")
            }
            .help("Add a new idea")

            // Connection mode toggle
            Toggle(isOn: Binding(
                get: { ideaVM.isConnecting },
                set: { newValue in
                    ideaVM.isConnecting = newValue
                    if !newValue {
                        ideaVM.connectionStartIdea = nil
                    }
                }
            )) {
                Label("Connect", systemImage: "arrow.triangle.branch")
            }
            .toggleStyle(.button)
            .help(ideaVM.isConnecting ? "Click ideas to chain-connect them. Press Esc to exit." : "Enable connection mode (⌥C)")

            // Auto-layout button
            Button {
                ideaVM.autoLayout(for: project, canvasWidth: canvasWidth, canvasHeight: canvasHeight)
            } label: {
                Label("Auto Layout", systemImage: "rectangle.3.group")
            }
            .help("Automatically arrange ideas")

            // Help button
            Button {
                showHelp.toggle()
            } label: {
                Label("Help", systemImage: "questionmark.circle")
            }
            .help("Show shortcuts and tips")
            .popover(isPresented: $showHelp) {
                CanvasHelpView()
            }

            Divider()

            // Selection info and actions
            if !ideaVM.selectedIdeas.isEmpty {
                Text("\(ideaVM.selectedIdeas.count) selected")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    ideaVM.createGroupFromSelected(in: project)
                } label: {
                    Label("Group", systemImage: "rectangle.3.group")
                }
                .help("Create a group from selected ideas (G)")

                Button {
                    ideaVM.convertSelectedToTasks(in: project, using: taskVM, tagVM: tagVM)
                } label: {
                    Label("Convert to Tasks", systemImage: "checklist")
                }
                .help("Convert selected ideas to tasks")

                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .help("Delete selected ideas")
            }
        }
    }

    private func handleConnectionTap(_ idea: Idea) {
        if let startIdea = ideaVM.connectionStartIdea {
            // Create connection from start to this idea
            ideaVM.createConnection(from: startIdea, to: idea)
            // Chain: set this idea as the new start so you can keep connecting
            ideaVM.connectionStartIdea = idea
            // Stay in connection mode - click canvas background or press Esc to exit
        } else {
            // First tap - set as start
            ideaVM.connectionStartIdea = idea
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

// MARK: - Help View

struct CanvasHelpView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Canvas Shortcuts & Tips")
                .font(.headline)
                .padding(.bottom, 4)

            // Keyboard shortcuts
            VStack(alignment: .leading, spacing: 8) {
                Text("Keyboard Shortcuts")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)

                ShortcutRow(key: "⌥C", description: "Toggle connection mode")
                ShortcutRow(key: "⌥G", description: "Group selected ideas")
                ShortcutRow(key: "Esc", description: "Exit connection mode")
            }

            Divider()

            // Mouse actions
            VStack(alignment: .leading, spacing: 8) {
                Text("Mouse Actions")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)

                TipRow(icon: "cursorarrow.click", text: "Click canvas to create new idea")
                TipRow(icon: "cursorarrow.click.2", text: "Click idea to edit")
                TipRow(icon: "command", text: "Cmd + Click to select multiple")
                TipRow(icon: "hand.draw", text: "Drag idea to reposition")
                TipRow(icon: "contextualmenu.and.cursorarrow", text: "Right-click for options")
            }

            Divider()

            // Tips
            VStack(alignment: .leading, spacing: 8) {
                Text("Tips")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)

                TipRow(icon: "arrow.triangle.branch", text: "In connect mode, click ideas to chain-connect them")
                TipRow(icon: "line.diagonal", text: "Right-click connections to change style/color")
                TipRow(icon: "rectangle.3.group", text: "Use Auto Layout to organize ideas")
                TipRow(icon: "square.on.square", text: "Drag a group to move all its ideas")
            }
        }
        .padding(16)
        .frame(width: 280)
    }
}

struct ShortcutRow: View {
    let key: String
    let description: String

    var body: some View {
        HStack(spacing: 12) {
            Text(key)
                .font(.system(.caption, design: .monospaced).bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.secondary.opacity(0.15))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                )

            Text(description)
                .font(.caption)

            Spacer()
        }
    }
}

struct TipRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 16)

            Text(text)
                .font(.caption)

            Spacer()
        }
    }
}
