import SwiftUI

struct ThesisStudentEditor: View {
    var thesisData: ThesisData?
    @ObservedObject var projectVM: ProjectViewModel
    @Binding var isPresented: Bool

    @State private var studentName: String = ""
    @State private var studentEmail: String = ""
    @State private var thesisTitle: String = ""
    @State private var expectedEndDate: Date = Date()
    @State private var hasEndDate: Bool = false
    @State private var notes: String = ""
    @State private var selectedStatus: StudentStatus = .onTrack

    var body: some View {
        VStack(spacing: 20) {
            Text("Student Information")
                .font(.headline)

            Form {
                Section("Student Details") {
                    TextField("Student Name", text: $studentName)
                    TextField("Email", text: $studentEmail)
                        .textContentType(.emailAddress)
                    TextField("Thesis Title", text: $thesisTitle)
                }

                Section("Timeline") {
                    Toggle("Set Expected End Date", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker("Expected End Date", selection: $expectedEndDate, displayedComponents: .date)
                    }
                }

                Section("Status") {
                    Picker("Status", selection: $selectedStatus) {
                        ForEach(StudentStatus.allCases, id: \.self) { status in
                            HStack {
                                Image(systemName: status.icon)
                                    .foregroundStyle(status.color)
                                Text(status.displayName)
                            }
                            .tag(status)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(height: 100)
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") {
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Save") {
                    saveChanges()
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal)
        }
        .padding()
        .frame(width: 450, height: 500)
        .onAppear {
            loadData()
        }
    }

    private func loadData() {
        guard let data = thesisData else { return }

        studentName = data.studentName ?? ""
        studentEmail = data.studentEmail ?? ""
        thesisTitle = data.thesisTitle ?? ""
        notes = data.notes ?? ""

        if let endDate = data.expectedEndDate {
            expectedEndDate = endDate
            hasEndDate = true
        }

        if let statusString = data.status,
           let status = StudentStatus(rawValue: statusString) {
            selectedStatus = status
        }
    }

    private func saveChanges() {
        guard let data = thesisData else { return }

        projectVM.updateThesisData(
            data,
            studentName: studentName.isEmpty ? nil : studentName,
            studentEmail: studentEmail.isEmpty ? nil : studentEmail,
            thesisTitle: thesisTitle.isEmpty ? nil : thesisTitle,
            expectedEndDate: hasEndDate ? expectedEndDate : nil,
            notes: notes.isEmpty ? nil : notes
        )

        // Update status
        if let project = data.project {
            projectVM.setStudentStatus(project, status: selectedStatus)
        }
    }
}

#Preview {
    ThesisStudentEditor(
        thesisData: nil,
        projectVM: ProjectViewModel(),
        isPresented: .constant(true)
    )
}
