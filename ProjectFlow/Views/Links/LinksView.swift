import SwiftUI
import CoreData

struct LinksView: View {
    @ObservedObject var projectVM: ProjectViewModel
    @Binding var selectedItem: SidebarItem?

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Project.name, ascending: true)],
        animation: .default
    )
    private var allProjects: FetchedResults<Project>

    // Get unique link pairs (avoid showing A↔B and B↔A)
    private var uniqueLinkPairs: [(Project, Project)] {
        var pairs: [(Project, Project)] = []
        var seen: Set<String> = []

        for project in allProjects {
            for linked in projectVM.linkedProjects(for: project) {
                // Create a unique key for this pair (sorted by id to ensure consistency)
                let id1 = project.id?.uuidString ?? ""
                let id2 = linked.id?.uuidString ?? ""
                let key = id1 < id2 ? "\(id1)-\(id2)" : "\(id2)-\(id1)"

                if !seen.contains(key) {
                    seen.insert(key)
                    pairs.append((project, linked))
                }
            }
        }

        return pairs
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack(spacing: 12) {
                    Image(systemName: "link.circle.fill")
                        .font(.title)
                        .foregroundStyle(.blue)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Project Links")
                            .font(.title2.bold())

                        Text("\(uniqueLinkPairs.count) connection\(uniqueLinkPairs.count == 1 ? "" : "s")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }

                if uniqueLinkPairs.isEmpty {
                    emptyState
                } else {
                    // Link cards in a grid
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 280, maximum: 400), spacing: 12)], spacing: 12) {
                        ForEach(uniqueLinkPairs, id: \.0.id) { pair in
                            LinkCard(
                                project1: pair.0,
                                project2: pair.1,
                                projectVM: projectVM,
                                selectedItem: $selectedItem
                            )
                        }
                    }
                }

                Spacer(minLength: 20)

                // Quick tip
                HStack(spacing: 8) {
                    Image(systemName: "lightbulb")
                        .foregroundStyle(.yellow)
                    Text("Right-click a project in the sidebar to create links")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "link.badge.plus")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)

            Text("No links yet")
                .font(.headline)
                .foregroundStyle(.secondary)

            Text("Right-click a project → Link to Project")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

// MARK: - Link Card (shows one connection as a card)
struct LinkCard: View {
    @ObservedObject var project1: Project
    @ObservedObject var project2: Project
    @ObservedObject var projectVM: ProjectViewModel
    @Binding var selectedItem: SidebarItem?

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 0) {
            // Project 1
            Button {
                selectedItem = .project(project1)
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color(hex: project1.color ?? "#007AFF"))
                        .frame(width: 10, height: 10)
                    Text(project1.name ?? "Project")
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .buttonStyle(.plain)

            // Connection line with icon
            HStack(spacing: 8) {
                Rectangle()
                    .fill(.blue.opacity(0.3))
                    .frame(width: 2, height: 16)

                Image(systemName: "link")
                    .font(.caption2)
                    .foregroundStyle(.blue)

                Rectangle()
                    .fill(.blue.opacity(0.3))
                    .frame(height: 2)
            }
            .padding(.leading, 18)
            .padding(.trailing, 14)

            // Project 2
            Button {
                selectedItem = .project(project2)
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color(hex: project2.color ?? "#007AFF"))
                        .frame(width: 10, height: 10)
                    Text(project2.name ?? "Project")
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(.background)
                .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(.quaternary, lineWidth: 1)
        )
        .overlay(alignment: .topTrailing) {
            // Unlink button (show on hover)
            if isHovering {
                Button {
                    projectVM.unlinkProjects(project1, project2)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(8)
                .help("Remove link")
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

#Preview {
    LinksView(
        projectVM: ProjectViewModel(),
        selectedItem: .constant(nil)
    )
    .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
