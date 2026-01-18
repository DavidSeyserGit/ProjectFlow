import SwiftUI
import CoreData

struct CalendarSubscriptionsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var calendarManager: CalendarSubscriptionManager

    @State private var isAddingCalendar = false
    @State private var newCalendarName = ""
    @State private var newCalendarURL = ""
    @State private var newCalendarColor = "#007AFF"

    @State private var editingSubscription: CalendarSubscription?
    @State private var editName = ""
    @State private var editColor = "#007AFF"

    private let colors = ["#007AFF", "#34C759", "#FF9500", "#FF3B30", "#AF52DE", "#5856D6", "#FF2D55", "#00C7BE"]

    var body: some View {
        VStack(spacing: 0) {
            // Header - Clear title
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Manage Calendar Subscriptions")
                        .font(.headline)
                    Text("Add calendars from Google, Outlook, or iCloud")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    isAddingCalendar = true
                } label: {
                    Label("Add New", systemImage: "plus")
                }
                .buttonStyle(.bordered)
            }
            .padding()

            Divider()

            // Subscriptions list
            if calendarManager.fetchSubscriptions().isEmpty {
                emptyState
            } else {
                subscriptionsList
            }

            Divider()

            // Footer with clear actions
            HStack {
                Button {
                    _Concurrency.Task {
                        await calendarManager.refreshAll()
                    }
                } label: {
                    Label("Refresh All Calendars", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(calendarManager.isLoading)
                .help("Fetch latest events from all calendars")

                if calendarManager.isLoading {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text("Loading...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 8)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Text("Done")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 500, height: 450)
        .sheet(isPresented: $isAddingCalendar) {
            addCalendarSheet
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(.blue)

            Text("No Calendars Added Yet")
                .font(.headline)

            VStack(spacing: 8) {
                Text("To add a calendar:")
                    .font(.callout.bold())

                VStack(alignment: .leading, spacing: 4) {
                    Label("1. Go to your calendar settings (Google/Outlook/iCloud)", systemImage: "1.circle.fill")
                    Label("2. Find 'Secret address in iCal format' or 'ICS URL'", systemImage: "2.circle.fill")
                    Label("3. Copy the URL and paste it below", systemImage: "3.circle.fill")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 320)

            Button {
                isAddingCalendar = true
            } label: {
                Label("Add My First Calendar", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var subscriptionsList: some View {
        // Using subscriptionsVersion to trigger refresh when data changes
        let _ = calendarManager.subscriptionsVersion

        return List {
            ForEach(calendarManager.fetchSubscriptions(), id: \.objectID) { subscription in
                SubscriptionRow(
                    subscription: subscription,
                    colors: colors,
                    onToggle: {
                        calendarManager.toggleSubscription(subscription)
                    },
                    onEdit: { name, color in
                        calendarManager.updateSubscription(subscription, name: name, color: color)
                    },
                    onDelete: {
                        calendarManager.removeSubscription(subscription)
                    },
                    onRefresh: {
                        _Concurrency.Task {
                            await calendarManager.refreshSubscription(subscription)
                        }
                    }
                )
            }
        }
        .listStyle(.inset)
    }

    private var addCalendarSheet: some View {
        VStack(spacing: 20) {
            Text("Add New Calendar")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                Text("Calendar Name")
                    .font(.caption.bold())

                TextField("e.g., Work Calendar, Personal, etc.", text: $newCalendarName)
                    .textFieldStyle(.roundedBorder)

                Text("Give your calendar a recognizable name")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Calendar URL (ICS format)")
                    .font(.caption.bold())

                TextField("Paste the ICS URL here", text: $newCalendarURL)
                    .textFieldStyle(.roundedBorder)

                Text("Find this in your calendar's settings under 'Secret address in iCal format'")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Choose a Color")
                    .font(.caption.bold())

                HStack(spacing: 12) {
                    ForEach(colors, id: \.self) { color in
                        Circle()
                            .fill(Color(hex: color))
                            .frame(width: 28, height: 28)
                            .overlay {
                                if newCalendarColor == color {
                                    Image(systemName: "checkmark")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                }
                            }
                            .onTapGesture {
                                newCalendarColor = color
                            }
                    }
                }

                Text("This color will show on your calendar events")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Divider()

            HStack {
                Button("Cancel") {
                    resetAddForm()
                    isAddingCalendar = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    addCalendar()
                } label: {
                    Label("Add Calendar", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(newCalendarName.isEmpty || newCalendarURL.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 450)
    }

    private func addCalendar() {
        calendarManager.addSubscription(
            name: newCalendarName,
            url: newCalendarURL,
            color: newCalendarColor
        )
        resetAddForm()
        isAddingCalendar = false
    }

    private func resetAddForm() {
        newCalendarName = ""
        newCalendarURL = ""
        newCalendarColor = "#007AFF"
    }
}

struct SubscriptionRow: View {
    @ObservedObject var subscription: CalendarSubscription
    let colors: [String]
    let onToggle: () -> Void
    let onEdit: (String, String) -> Void
    let onDelete: () -> Void
    let onRefresh: () -> Void

    @State private var isEditingName = false
    @State private var editName = ""
    @State private var selectedColor: Color

    init(subscription: CalendarSubscription, colors: [String], onToggle: @escaping () -> Void, onEdit: @escaping (String, String) -> Void, onDelete: @escaping () -> Void, onRefresh: @escaping () -> Void) {
        self.subscription = subscription
        self.colors = colors
        self.onToggle = onToggle
        self.onEdit = onEdit
        self.onDelete = onDelete
        self.onRefresh = onRefresh
        self._selectedColor = State(initialValue: Color(hex: subscription.color ?? "#007AFF"))
    }

    var body: some View {
        HStack(spacing: 12) {
            // Color picker - native macOS color wheel
            ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                .labelsHidden()
                .frame(width: 24, height: 24)
                .help("Click to change color")
                .onChange(of: selectedColor) { _, newColor in
                    let hexColor = newColor.toHex()
                    onEdit(subscription.name ?? "", hexColor)
                }

            // Name and status
            VStack(alignment: .leading, spacing: 2) {
                Text(subscription.name ?? "Unnamed Calendar")
                    .font(.body.bold())

                if let lastFetched = subscription.lastFetched {
                    Text("Last synced: \(lastFetched, style: .relative) ago")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Never synced")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            // Rename button
            Button {
                editName = subscription.name ?? ""
                isEditingName = true
            } label: {
                Label("Rename", systemImage: "pencil")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Rename calendar")
            .popover(isPresented: $isEditingName) {
                renamePopover
            }

            // Enable/disable toggle with label
            HStack(spacing: 4) {
                Text(subscription.isEnabled ? "On" : "Off")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("", isOn: Binding(
                    get: { subscription.isEnabled },
                    set: { _ in onToggle() }
                ))
                .labelsHidden()
            }
            .help(subscription.isEnabled ? "Click to hide this calendar" : "Click to show this calendar")

            // Refresh button
            Button {
                onRefresh()
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Refresh this calendar")

            // Delete button
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Remove", systemImage: "trash")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Remove this calendar")
        }
        .padding(.vertical, 6)
        .opacity(subscription.isEnabled ? 1.0 : 0.6)
    }

    private var renamePopover: some View {
        VStack(spacing: 12) {
            Text("Rename Calendar")
                .font(.headline)

            TextField("Calendar name", text: $editName)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
                .onSubmit {
                    if !editName.isEmpty {
                        onEdit(editName, subscription.color ?? "#007AFF")
                        isEditingName = false
                    }
                }

            HStack {
                Button("Cancel") {
                    isEditingName = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Save") {
                    onEdit(editName, subscription.color ?? "#007AFF")
                    isEditingName = false
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(editName.isEmpty)
            }
        }
        .padding()
    }
}

#Preview {
    CalendarSubscriptionsView(calendarManager: CalendarSubscriptionManager.shared)
}
