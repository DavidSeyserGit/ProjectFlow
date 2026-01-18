import SwiftUI
import CoreData

struct QuickCaptureView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) private var dismiss

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Project.createdAt, ascending: false)]
    )
    private var projects: FetchedResults<Project>

    @State private var title = ""
    @State private var notes = ""
    @State private var selectedProject: Project?
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @State private var priority: Int16 = 0

    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "bolt.circle.fill")
                    .foregroundStyle(.yellow)
                Text("Quick Capture")
                    .font(.headline)
                Spacer()
                Text("⌘⇧Space")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .background(.ultraThinMaterial)

            VStack(spacing: 16) {
                // Title
                TextField("What's on your mind?", text: $title, axis: .vertical)
                    .font(.title3)
                    .textFieldStyle(.plain)
                    .focused($titleFocused)
                    .lineLimit(1...3)

                // Quick options row
                HStack(spacing: 12) {
                    // Project picker
                    Menu {
                        Button("No project") {
                            selectedProject = nil
                        }
                        Divider()
                        ForEach(projects) { project in
                            Button {
                                selectedProject = project
                            } label: {
                                HStack {
                                    Circle()
                                        .fill(Color(hex: project.color ?? "#007AFF"))
                                        .frame(width: 8, height: 8)
                                    Text(project.name ?? "Untitled")
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if let project = selectedProject {
                                Circle()
                                    .fill(Color(hex: project.color ?? "#007AFF"))
                                    .frame(width: 8, height: 8)
                                Text(project.name ?? "Untitled")
                            } else {
                                Image(systemName: "folder")
                                Text("Project")
                            }
                        }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.gray.opacity(0.15)))
                    }
                    .buttonStyle(.plain)

                    // Due date toggle
                    Button {
                        hasDueDate.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: hasDueDate ? "calendar.badge.checkmark" : "calendar")
                            if hasDueDate {
                                Text(formatDate(dueDate))
                            } else {
                                Text("Due date")
                            }
                        }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(hasDueDate ? Color.accentColor.opacity(0.2) : Color.gray.opacity(0.15)))
                    }
                    .buttonStyle(.plain)

                    // Priority
                    Menu {
                        ForEach([0, 1, 2, 3] as [Int16], id: \.self) { p in
                            Button {
                                priority = p
                            } label: {
                                HStack {
                                    if p > 0 {
                                        Circle()
                                            .fill(priorityColor(p))
                                            .frame(width: 8, height: 8)
                                    }
                                    Text(priorityName(p))
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if priority > 0 {
                                Circle()
                                    .fill(priorityColor(priority))
                                    .frame(width: 8, height: 8)
                            } else {
                                Image(systemName: "flag")
                            }
                            Text(priority > 0 ? priorityName(priority) : "Priority")
                        }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(priority > 0 ? priorityColor(priority).opacity(0.2) : Color.gray.opacity(0.15)))
                    }
                    .buttonStyle(.plain)

                    Spacer()
                }

                // Date picker (if enabled)
                if hasDueDate {
                    DatePicker("Due", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                }

                // Notes (expandable)
                DisclosureGroup("Add notes") {
                    TextEditor(text: $notes)
                        .font(.body)
                        .frame(height: 60)
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding()

            Divider()

            // Actions
            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Save") {
                    saveTask()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(title.isEmpty)
            }
            .padding()
        }
        .frame(width: 400)
        .onAppear {
            titleFocused = true
            // Default to first project
            selectedProject = projects.first
        }
    }

    private func saveTask() {
        let task = Task(context: viewContext)
        task.id = UUID()
        task.title = title
        task.notes = notes.isEmpty ? nil : notes
        task.status = "todo"
        task.priority = priority
        task.dueDate = hasDueDate ? dueDate : nil
        task.project = selectedProject

        do {
            try viewContext.save()
            dismiss()
        } catch {
            print("Error saving task: \(error)")
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter.string(from: date)
    }

    private func priorityColor(_ p: Int16) -> Color {
        switch p {
        case 1: return .blue
        case 2: return .yellow
        case 3: return .red
        default: return .gray
        }
    }

    private func priorityName(_ p: Int16) -> String {
        switch p {
        case 1: return "Low"
        case 2: return "Medium"
        case 3: return "High"
        default: return "None"
        }
    }
}

#Preview {
    QuickCaptureView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
