import SwiftUI
import CoreData

struct ProjectSidebar: View {
    @Environment(\.managedObjectContext) private var viewContext
    @ObservedObject var projectVM: ProjectViewModel

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Project.createdAt, ascending: false)],
        animation: .default
    )
    private var projects: FetchedResults<Project>

    @State private var isAddingProject = false
    @State private var newProjectName = ""

    var body: some View {
        List(selection: $projectVM.selectedProject) {
            Section("Projects") {
                ForEach(projects) { project in
                    ProjectRow(project: project)
                        .tag(project)
                        .contextMenu {
                            Button("Delete", role: .destructive) {
                                projectVM.deleteProject(project)
                            }
                        }
                }
            }
        }
        .listStyle(.sidebar)
        .frame(minWidth: 200)
        .toolbar {
            ToolbarItem {
                Button(action: { isAddingProject = true }) {
                    Image(systemName: "plus")
                }
                .help("New Project")
            }
        }
        .sheet(isPresented: $isAddingProject) {
            NewProjectSheet(
                projectVM: projectVM,
                isPresented: $isAddingProject
            )
        }
        .navigationTitle("Projects")
    }
}

struct ProjectRow: View {
    @ObservedObject var project: Project
    @State private var isEditing = false
    @State private var editedName = ""

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color(hex: project.color ?? "#007AFF"))
                .frame(width: 10, height: 10)

            if isEditing {
                TextField("Project name", text: $editedName, onCommit: {
                    project.name = editedName
                    isEditing = false
                })
                .textFieldStyle(.plain)
            } else {
                Text(project.name ?? "Untitled")
                    .onTapGesture(count: 2) {
                        editedName = project.name ?? ""
                        isEditing = true
                    }
            }

            Spacer()

            Text("\(project.tasks?.count ?? 0)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct NewProjectSheet: View {
    @ObservedObject var projectVM: ProjectViewModel
    @Binding var isPresented: Bool
    var parentProject: Project?

    @State private var name = ""
    @State private var selectedColor = "#007AFF"
    @State private var selectedType: ProjectType = .default
    @State private var selectedTemplate: ProjectTemplate = .blank

    private let colors = ["#007AFF", "#34C759", "#FF9500", "#FF3B30", "#AF52DE", "#5856D6"]

    private var isSubproject: Bool {
        parentProject != nil
    }

    private var titleText: String {
        if let parent = parentProject {
            return "New Subproject in \(parent.name ?? "Project")"
        }
        return "New Project"
    }

    var body: some View {
        VStack(spacing: 20) {
            Text(titleText)
                .font(.headline)

            if isSubproject, let parent = parentProject {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill")
                        .foregroundStyle(.secondary)
                    Text("Parent: \(parent.name ?? "Project")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            TextField(isSubproject ? "Subproject name" : "Project name", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 300)

            // Project type picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Project Type")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    ForEach(ProjectType.allCases, id: \.self) { type in
                        Button {
                            selectedType = type
                        } label: {
                            VStack(spacing: 6) {
                                Image(systemName: type.icon)
                                    .font(.title2)
                                Text(type.displayName)
                                    .font(.caption)
                            }
                            .frame(width: 120, height: 70)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(selectedType == type ? Color.accentColor.opacity(0.2) : Color.clear)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(selectedType == type ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(selectedType.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            // Template picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Start from Template")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(ProjectTemplate.allCases) { template in
                                Button {
                                    selectedTemplate = template
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: template.icon)
                                            .font(.title3)
                                        Text(template.displayName)
                                            .font(.caption2)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 90, height: 55)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(selectedTemplate == template ? Color.accentColor.opacity(0.2) : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(selectedTemplate == template ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if selectedTemplate != .blank {
                        Text(selectedTemplate.description)
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Text("\(selectedTemplate.tasks.count) tasks will be created")
                            .font(.caption2)
                            .foregroundStyle(.blue)
                    }
                }

            // Color picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Color")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    ForEach(colors, id: \.self) { color in
                        Circle()
                            .fill(Color(hex: color))
                            .frame(width: 24, height: 24)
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
                        projectVM.createProject(name: name, color: selectedColor, parent: parentProject, type: selectedType, template: selectedTemplate)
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
            // Inherit parent color by default for subprojects
            if let parent = parentProject, let parentColor = parent.color {
                selectedColor = parentColor
            }
        }
    }
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 122, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    func toHex() -> String {
        guard let components = NSColor(self).usingColorSpace(.sRGB) else {
            return "#007AFF"
        }
        let r = Int(components.redComponent * 255)
        let g = Int(components.greenComponent * 255)
        let b = Int(components.blueComponent * 255)
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

#Preview {
    ProjectSidebar(projectVM: ProjectViewModel())
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
