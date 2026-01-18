import SwiftUI

struct AgentQueueView: View {
    @ObservedObject var agentVM: AgentRequestViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Text("Agent Activity")
                    .font(.headline)

                Spacer()

                // Status summary
                HStack(spacing: 12) {
                    if !agentVM.processingRequests().isEmpty {
                        HStack(spacing: 4) {
                            ProgressView()
                                .controlSize(.small)
                            Text("\(agentVM.processingRequests().count) processing")
                                .font(.caption)
                        }
                        .foregroundStyle(.blue)
                    }

                    if !agentVM.pendingRequests().isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                            Text("\(agentVM.pendingRequests().count) pending")
                                .font(.caption)
                        }
                        .foregroundStyle(.orange)
                    }
                }

                Button {
                    agentVM.fetchRequests()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh")
            }

            // Request list
            if agentVM.requests.isEmpty {
                EmptyQueueView()
            } else {
                VStack(spacing: 8) {
                    ForEach(agentVM.recentRequests(limit: 10), id: \.objectID) { request in
                        AgentRequestRow(request: request, agentVM: agentVM)
                    }
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }
}

struct EmptyQueueView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)

            Text("No agent requests yet")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Submit a request above to get started")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

struct AgentRequestRow: View {
    @ObservedObject var request: AgentRequest
    @ObservedObject var agentVM: AgentRequestViewModel

    @State private var isExpanded = false

    private var status: AgentRequestStatus {
        agentVM.status(for: request)
    }

    private var createdTasks: [Task] {
        agentVM.tasksCreated(by: request)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Main row
            HStack(spacing: 12) {
                // Status icon
                statusIcon

                // Prompt preview
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.prompt ?? "No prompt")
                        .lineLimit(isExpanded ? nil : 1)
                        .font(.body)

                    // Timestamp
                    if let createdAt = request.createdAt {
                        Text(formatDate(createdAt))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer()

                // Task count (if completed)
                if status == .completed && !createdTasks.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle")
                        Text("\(createdTasks.count) task\(createdTasks.count == 1 ? "" : "s")")
                    }
                    .font(.caption)
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.green.opacity(0.1)))
                }

                // Actions
                actionButtons
            }

            // Expanded content
            if isExpanded {
                expandedContent
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(status.color.opacity(0.3), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        Group {
            switch status {
            case .pending:
                Image(systemName: "clock")
                    .foregroundStyle(.orange)
            case .processing:
                ProgressView()
                    .controlSize(.small)
            case .completed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
        }
        .frame(width: 20)
    }

    @ViewBuilder
    private var actionButtons: some View {
        HStack(spacing: 8) {
            switch status {
            case .pending:
                Button {
                    agentVM.cancelRequest(request)
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Cancel request")

            case .failed:
                Button {
                    agentVM.retryRequest(request)
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Retry request")

            default:
                EmptyView()
            }

            // Expand/collapse chevron
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()

            // Full prompt
            VStack(alignment: .leading, spacing: 4) {
                Text("Request")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(request.prompt ?? "")
                    .font(.body)
            }

            // Result notes (if completed)
            if let resultNotes = request.resultNotes, !resultNotes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Agent Response")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(resultNotes)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }

            // Error message (if failed)
            if let errorMessage = request.errorMessage, !errorMessage.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Error")
                        .font(.caption)
                        .foregroundStyle(.red)
                    Text(errorMessage)
                        .font(.body)
                        .foregroundStyle(.red.opacity(0.8))
                }
            }

            // Created tasks
            if !createdTasks.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Created Tasks")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ForEach(createdTasks, id: \.objectID) { task in
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.square")
                                .font(.caption)
                                .foregroundStyle(.green)
                            Text(task.title ?? "Untitled")
                                .font(.subheadline)
                        }
                    }
                }
            }

            // Target project
            if let project = request.targetProject {
                HStack(spacing: 4) {
                    Text("Project:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(project.name ?? "Untitled")
                        .font(.caption)
                        .fontWeight(.medium)
                }
            }
        }
        .padding(.top, 8)
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

#Preview {
    let context = PersistenceController.preview.container.viewContext
    return AgentQueueView(agentVM: AgentRequestViewModel(context: context))
        .frame(width: 600)
        .padding()
}
