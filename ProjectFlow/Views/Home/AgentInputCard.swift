import SwiftUI

struct AgentInputCard: View {
    @ObservedObject var agentVM: AgentRequestViewModel
    let availableProjects: [Project]

    @State private var promptText = ""
    @State private var selectedProject: Project?
    @State private var isSubmitting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Image(systemName: "cpu")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text("Submit Request to Agent")
                    .font(.headline)
                Spacer()
            }

            // Prompt Input
            VStack(alignment: .leading, spacing: 8) {
                Text("What would you like help with?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextEditor(text: $promptText)
                    .font(.body)
                    .frame(minHeight: 100, maxHeight: 200)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                    )
            }

            // Project Picker & Submit
            HStack(spacing: 12) {
                // Project picker
                VStack(alignment: .leading, spacing: 4) {
                    Text("Target Project (Optional)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Picker("Project", selection: $selectedProject) {
                        Text("No specific project").tag(nil as Project?)
                        ForEach(availableProjects, id: \.objectID) { project in
                            Text(project.name ?? "Untitled").tag(project as Project?)
                        }
                    }
                    .labelsHidden()
                    .frame(minWidth: 200)
                }

                Spacer()

                // Character count
                Text("\(promptText.count) characters")
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                // Submit button
                Button {
                    submitRequest()
                } label: {
                    HStack {
                        if isSubmitting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "paperplane.fill")
                        }
                        Text("Send to Agent")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.primary)
                .disabled(promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmitting)
                .keyboardShortcut(.return, modifiers: .command)
            }

            // Hint
            HStack {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                Text("Tip: Be specific about what you need. The agent will break down complex requests into actionable tasks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }

    private func submitRequest() {
        let trimmedPrompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { return }

        isSubmitting = true

        // Submit the request
        agentVM.submitRequest(prompt: trimmedPrompt, project: selectedProject)

        // Clear the form
        promptText = ""
        selectedProject = nil
        isSubmitting = false
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    return AgentInputCard(
        agentVM: AgentRequestViewModel(context: context),
        availableProjects: []
    )
    .frame(width: 600)
    .padding()
}
