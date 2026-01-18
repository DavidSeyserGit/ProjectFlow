import SwiftUI
import CoreData

@MainActor
class CalendarSubscriptionManager: ObservableObject {
    static let shared = CalendarSubscriptionManager()

    @Published var events: [CalendarEvent] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published private(set) var subscriptionsVersion = 0  // Triggers view refresh

    private let viewContext: NSManagedObjectContext

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.viewContext = context
    }

    /// Call this to notify views that subscriptions have changed
    private func notifySubscriptionsChanged() {
        subscriptionsVersion += 1
    }

    // MARK: - Subscription Management

    func fetchSubscriptions() -> [CalendarSubscription] {
        let request: NSFetchRequest<CalendarSubscription> = CalendarSubscription.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \CalendarSubscription.name, ascending: true)]

        do {
            return try viewContext.fetch(request)
        } catch {
            print("Error fetching subscriptions: \(error)")
            return []
        }
    }

    func addSubscription(name: String, url: String, color: String) {
        let subscription = CalendarSubscription(context: viewContext)
        subscription.id = UUID()
        subscription.name = name
        subscription.url = url
        subscription.color = color
        subscription.isEnabled = true

        save()
        notifySubscriptionsChanged()

        // Fetch events for the new subscription
        _Concurrency.Task {
            await refreshSubscription(subscription)
        }
    }

    func removeSubscription(_ subscription: CalendarSubscription) {
        // Remove events from this subscription
        events.removeAll { $0.subscriptionId == subscription.id }

        viewContext.delete(subscription)
        save()
        notifySubscriptionsChanged()
    }

    func toggleSubscription(_ subscription: CalendarSubscription) {
        subscription.isEnabled.toggle()
        save()
        notifySubscriptionsChanged()

        if subscription.isEnabled {
            _Concurrency.Task {
                await refreshSubscription(subscription)
            }
        } else {
            // Remove events from disabled subscription
            events.removeAll { $0.subscriptionId == subscription.id }
        }
    }

    func updateSubscription(_ subscription: CalendarSubscription, name: String, color: String) {
        subscription.name = name
        subscription.color = color
        save()
        notifySubscriptionsChanged()

        // Update event colors in memory
        if let subId = subscription.id {
            for i in events.indices where events[i].subscriptionId == subId {
                events[i] = CalendarEvent(
                    id: events[i].id,
                    title: events[i].title,
                    startDate: events[i].startDate,
                    endDate: events[i].endDate,
                    isAllDay: events[i].isAllDay,
                    location: events[i].location,
                    notes: events[i].notes,
                    color: color,
                    subscriptionId: subId
                )
            }
        }
    }

    // MARK: - Event Fetching

    func refreshAll() async {
        isLoading = true
        error = nil
        events = []

        let subscriptions = fetchSubscriptions().filter { $0.isEnabled }

        await withTaskGroup(of: [CalendarEvent].self) { group in
            for subscription in subscriptions {
                group.addTask {
                    await self.fetchEvents(for: subscription)
                }
            }

            for await fetchedEvents in group {
                events.append(contentsOf: fetchedEvents)
            }
        }

        // Sort events by start date
        events.sort { $0.startDate < $1.startDate }

        isLoading = false
    }

    func refreshSubscription(_ subscription: CalendarSubscription) async {
        guard subscription.isEnabled else { return }

        // Remove old events from this subscription
        events.removeAll { $0.subscriptionId == subscription.id }

        // Fetch new events
        let fetchedEvents = await fetchEvents(for: subscription)
        events.append(contentsOf: fetchedEvents)

        // Sort events by start date
        events.sort { $0.startDate < $1.startDate }
    }

    private func fetchEvents(for subscription: CalendarSubscription) async -> [CalendarEvent] {
        guard let urlString = subscription.url,
              let url = URL(string: urlString),
              let subscriptionId = subscription.id,
              let color = subscription.color else {
            return []
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                await MainActor.run {
                    self.error = "Failed to fetch calendar: HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)"
                }
                return []
            }

            guard let icsContent = String(data: data, encoding: .utf8) else {
                await MainActor.run {
                    self.error = "Invalid calendar data"
                }
                return []
            }

            // Update last fetched date
            await MainActor.run {
                subscription.lastFetched = Date()
                self.save()
            }

            // Parse and return events
            return ICSParser.parse(icsContent, subscriptionId: subscriptionId, color: color)

        } catch {
            await MainActor.run {
                self.error = "Network error: \(error.localizedDescription)"
            }
            return []
        }
    }

    // MARK: - Event Queries

    func todayEvents() -> [CalendarEvent] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        return events.filter { event in
            // Event starts today, or spans across today
            (event.startDate >= startOfDay && event.startDate < endOfDay) ||
            (event.startDate < startOfDay && event.endDate > startOfDay)
        }
    }

    func events(from startDate: Date, to endDate: Date) -> [CalendarEvent] {
        return events.filter { event in
            // Event overlaps with the date range
            event.startDate < endDate && event.endDate > startDate
        }
    }

    func eventsGroupedByDate(from startDate: Date, to endDate: Date) -> [Date: [CalendarEvent]] {
        let calendar = Calendar.current
        var grouped: [Date: [CalendarEvent]] = [:]

        let filteredEvents = events(from: startDate, to: endDate)

        for event in filteredEvents {
            let dayStart = calendar.startOfDay(for: event.startDate)
            if grouped[dayStart] == nil {
                grouped[dayStart] = []
            }
            grouped[dayStart]?.append(event)
        }

        return grouped
    }

    // MARK: - Persistence

    private func save() {
        do {
            try viewContext.save()
        } catch {
            print("Error saving: \(error)")
        }
    }
}
