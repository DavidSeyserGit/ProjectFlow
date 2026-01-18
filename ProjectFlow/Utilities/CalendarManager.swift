import SwiftUI

@MainActor
class CalendarManager: ObservableObject {
    static let shared = CalendarManager()

    private let subscriptionManager = CalendarSubscriptionManager.shared

    @Published var events: [CalendarEvent] = []
    @Published var isLoading = false
    @Published var hasSubscriptions = false

    init() {
        updateHasSubscriptions()
    }

    func updateHasSubscriptions() {
        hasSubscriptions = !subscriptionManager.fetchSubscriptions().isEmpty
    }

    func loadTodayEvents() {
        events = subscriptionManager.todayEvents()
    }

    func loadEvents(from startDate: Date, to endDate: Date) -> [CalendarEvent] {
        return subscriptionManager.events(from: startDate, to: endDate)
    }

    func loadWeekEvents() -> [Date: [CalendarEvent]] {
        let calendar = Calendar.current
        let startOfWeek = calendar.startOfDay(for: Date())
        let endOfWeek = calendar.date(byAdding: .day, value: 7, to: startOfWeek)!

        return subscriptionManager.eventsGroupedByDate(from: startOfWeek, to: endOfWeek)
    }

    func refreshAll() async {
        isLoading = true
        await subscriptionManager.refreshAll()
        loadTodayEvents()
        updateHasSubscriptions()
        isLoading = false
    }
}

// MARK: - Calendar Event View
struct CalendarEventRow: View {
    let event: CalendarEvent

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: event.color))
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.callout)
                    .lineLimit(1)

                if !event.isAllDay {
                    Text(formatTime(event.startDate, to: event.endDate))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if event.isAllDay {
                Text("All day")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.quaternary))
            }
        }
        .padding(.vertical, 4)
    }

    private func formatTime(_ start: Date, to end: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return "\(formatter.string(from: start)) - \(formatter.string(from: end))"
    }
}
