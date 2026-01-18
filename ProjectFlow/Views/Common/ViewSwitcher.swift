import SwiftUI

struct ViewSwitcher: View {
    @Binding var viewMode: ViewMode
    var showOverview: Bool = false

    private var availableModes: [ViewMode] {
        if showOverview {
            return ViewMode.allCases
        } else {
            return ViewMode.allCases.filter { $0 != .overview }
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            Text("View:")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.trailing, 4)

            ForEach(availableModes, id: \.self) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewMode = mode
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.icon)
                        Text(mode.rawValue)
                            .font(.caption)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(viewMode == mode ? Color.accentColor.opacity(0.2) : Color.clear)
                )
                .foregroundStyle(viewMode == mode ? .primary : .secondary)
                .help("\(mode.rawValue) view")
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
        )
        .onChange(of: showOverview) { _, newValue in
            // If overview is hidden and was selected, switch to kanban
            if !newValue && viewMode == .overview {
                viewMode = .kanban
            }
        }
    }
}

#Preview {
    VStack {
        ViewSwitcher(viewMode: .constant(.kanban), showOverview: false)
        ViewSwitcher(viewMode: .constant(.overview), showOverview: true)
    }
    .padding()
}
