import SwiftUI
import UniformTypeIdentifiers
import CoreData

struct ResourceListView: View {
    @ObservedObject var project: Project
    @ObservedObject var resourceVM: ResourceViewModel
    @State private var showFilePicker = false
    @State private var searchText = ""
    @State private var groupByType = false
    @State private var isDropTargeted = false
    @State private var importError: String?

    private func getResources() -> [Resource] {
        if searchText.isEmpty {
            return resourceVM.fetchResources(for: project)
        } else {
            return resourceVM.search(query: searchText, in: project)
        }
    }

    private func getGroupedResources() -> [ResourceType: [Resource]] {
        resourceVM.resourcesByType(for: project)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerView

            if !getResources().isEmpty || !searchText.isEmpty {
                searchBar
            }

            if getResources().isEmpty && searchText.isEmpty {
                ResourceEmptyState(showFilePicker: $showFilePicker)
            } else if getResources().isEmpty {
                noSearchResults
            } else if groupByType {
                groupedList
            } else {
                flatList
            }

            if let error = importError {
                errorBanner(error)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isDropTargeted ? Color.accentColor.opacity(0.05) : Color(.windowBackgroundColor))
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: ResourceStorageManager.supportedTypes,
            allowsMultipleSelection: true
        ) { result in
            handleFileImport(result)
        }
        .onDrop(of: ResourceStorageManager.supportedTypes, isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
            return true
        }
    }

    // MARK: - Subviews

    private var headerView: some View {
        HStack {
            Text("Resources")
                .font(.headline)

            Spacer()

            if !getResources().isEmpty {
                Text("\(getResources().count) file\(getResources().count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(formatFileSize(resourceVM.totalSize(for: project)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                showFilePicker = true
            } label: {
                Label("Add", systemImage: "plus")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var searchBar: some View {
        HStack {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search resources...", text: $searchText)
                    .textFieldStyle(.plain)

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color.primary.opacity(0.05))
            .cornerRadius(8)

            Toggle(isOn: $groupByType) {
                Image(systemName: "square.grid.2x2")
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .help("Group by type")
        }
    }

    private var flatList: some View {
        let resourceList = getResources()
        return ScrollView {
            LazyVStack(spacing: 4) {
                ForEach(0..<resourceList.count, id: \.self) { index in
                    ResourceRow(resource: resourceList[index], resourceVM: resourceVM)
                }
            }
        }
    }

    private var groupedList: some View {
        let grouped = getGroupedResources()
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(ResourceType.allCases, id: \.self) { type in
                    if let typeResources = grouped[type], !typeResources.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: type.icon)
                                    .foregroundStyle(type.color)
                                Text(type.displayName)
                                    .font(.subheadline.weight(.medium))
                                Text("(\(typeResources.count))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            ForEach(0..<typeResources.count, id: \.self) { index in
                                ResourceRow(resource: typeResources[index], resourceVM: resourceVM)
                            }
                        }
                    }
                }
            }
        }
    }

    private var noSearchResults: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title)
                .foregroundStyle(.secondary)
            Text("No resources matching \"\(searchText)\"")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 100)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .font(.caption)
            Spacer()
            Button("Dismiss") {
                importError = nil
            }
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
        }
        .padding(8)
        .background(Color.yellow.opacity(0.1))
        .cornerRadius(8)
    }

    // MARK: - File Handling

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            importFiles(urls)
        case .failure(let error):
            importError = error.localizedDescription
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) {
        _Concurrency.Task {
            do {
                try await resourceVM.importFromProviders(providers, to: project)
            } catch {
                await MainActor.run {
                    importError = error.localizedDescription
                }
            }
        }
    }

    private func importFiles(_ urls: [URL]) {
        _Concurrency.Task {
            do {
                try await resourceVM.addResources(to: project, from: urls)
            } catch {
                await MainActor.run {
                    importError = error.localizedDescription
                }
            }
        }
    }
}
