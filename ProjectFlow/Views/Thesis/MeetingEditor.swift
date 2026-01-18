import SwiftUI

struct MeetingEditor: View {
    var project: Project
    @ObservedObject var projectVM: ProjectViewModel
    @Binding var isPresented: Bool

    // For editing an existing meeting
    var existingMeeting: Meeting?

    @State private var date: Date = Date()
    @State private var notes: String = ""
    @State private var actionItems: String = ""

    private var isEditing: Bool {
        existingMeeting != nil
    }

    var body: some View {
        VStack(spacing: 20) {
            Text(isEditing ? "Edit Meeting" : "New Meeting")
                .font(.headline)

            Form {
                Section("Date") {
                    DatePicker("Meeting Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(height: 120)

                    Text("Record key discussion points and decisions")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Action Items") {
                    TextEditor(text: $actionItems)
                        .frame(height: 100)

                    Text("Tasks and next steps for the student")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                if isEditing {
                    Button("Delete", role: .destructive) {
                        if let meeting = existingMeeting {
                            projectVM.deleteMeeting(meeting)
                        }
                        isPresented = false
                    }
                }

                Button(isEditing ? "Save" : "Add Meeting") {
                    saveOrCreate()
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal)
        }
        .padding()
        .frame(width: 450, height: 480)
        .onAppear {
            loadData()
        }
    }

    private func loadData() {
        guard let meeting = existingMeeting else { return }

        date = meeting.date ?? Date()
        notes = meeting.notes ?? ""
        actionItems = meeting.actionItems ?? ""
    }

    private func saveOrCreate() {
        if let meeting = existingMeeting {
            // Update existing
            projectVM.updateMeeting(
                meeting,
                date: date,
                notes: notes.isEmpty ? nil : notes,
                actionItems: actionItems.isEmpty ? nil : actionItems
            )
        } else {
            // Create new
            projectVM.addMeeting(
                to: project,
                date: date,
                notes: notes,
                actionItems: actionItems
            )
        }
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    let project = Project(context: context)
    project.id = UUID()
    project.name = "Test Project"

    return MeetingEditor(
        project: project,
        projectVM: ProjectViewModel(context: context),
        isPresented: .constant(true)
    )
}
