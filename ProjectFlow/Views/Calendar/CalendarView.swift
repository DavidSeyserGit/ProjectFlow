import SwiftUI
import CoreData

enum CalendarDisplayMode: String, CaseIterable {
    case week = "Week"
    case month = "Month"

    var icon: String {
        switch self {
        case .week: return "calendar.day.timeline.left"
        case .month: return "calendar"
        }
    }
}

struct CalendarView: View {
    @StateObject private var calendarManager = CalendarSubscriptionManager.shared
    @State private var displayMode: CalendarDisplayMode = .week
    @State private var selectedDate = Date()
    @State private var showingSubscriptions = false
    @State private var showTasks = true

    // Fetch all tasks with due dates
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Task.dueDate, ascending: true)],
        predicate: NSPredicate(format: "dueDate != nil"),
        animation: .default
    )
    private var tasksWithDueDates: FetchedResults<Task>

    private let calendar = Calendar.current

    // Convert tasks to CalendarEvents for unified display
    private var taskEvents: [CalendarEvent] {
        tasksWithDueDates.compactMap { task -> CalendarEvent? in
            guard let dueDate = task.dueDate else { return nil }

            let status = TaskStatus(rawValue: task.status ?? "todo") ?? .todo
            let priority = TaskPriority(rawValue: task.priority) ?? .none

            // Use project color or priority color or default gray
            let color: String
            if let projectColor = task.project?.color {
                color = projectColor
            } else if priority != .none {
                color = priority.hexColor
            } else {
                color = "#8E8E93" // Gray for tasks
            }

            // Tasks are shown as 1-hour blocks at their due time
            let endDate = calendar.date(byAdding: .hour, value: 1, to: dueDate) ?? dueDate

            let projectName = task.project?.name ?? ""
            let title = projectName.isEmpty ? (task.title ?? "Task") : "[\(projectName)] \(task.title ?? "Task")"

            return CalendarEvent(
                id: "task-\(task.id?.uuidString ?? UUID().uuidString)",
                title: title,
                startDate: dueDate,
                endDate: endDate,
                isAllDay: false,
                location: nil,
                notes: task.notes,
                color: color,
                subscriptionId: UUID() // Placeholder for tasks
            )
        }
    }

    // Combined events from calendar subscriptions and tasks
    private var allEvents: [CalendarEvent] {
        var events = calendarManager.events
        if showTasks {
            events.append(contentsOf: taskEvents)
        }
        return events.sorted { $0.startDate < $1.startDate }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header with navigation and mode switcher
            calendarHeader

            Divider()

            // Calendar content - show even without subscriptions if we have tasks
            if calendarManager.fetchSubscriptions().isEmpty && tasksWithDueDates.isEmpty {
                emptyState
            } else {
                switch displayMode {
                case .week:
                    WeekCalendarView(
                        selectedDate: $selectedDate,
                        events: allEvents
                    )
                case .month:
                    MonthCalendarView(
                        selectedDate: $selectedDate,
                        events: allEvents
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $showingSubscriptions) {
            CalendarSubscriptionsView(calendarManager: calendarManager)
        }
        .task {
            await calendarManager.refreshAll()
        }
    }

    // MARK: - Header

    private var calendarHeader: some View {
        HStack(spacing: 16) {
            // Date navigation - clearly labeled
            HStack(spacing: 4) {
                Button {
                    navigateDate(by: -1)
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.bordered)
                .help("Go to previous \(displayMode.rawValue.lowercased())")

                Button {
                    withAnimation {
                        selectedDate = Date()
                    }
                } label: {
                    Text("Go to Today")
                        .font(.caption)
                }
                .buttonStyle(.bordered)

                Button {
                    navigateDate(by: 1)
                } label: {
                    Label("Next", systemImage: "chevron.right")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.bordered)
                .help("Go to next \(displayMode.rawValue.lowercased())")
            }

            // Current date display
            Text(headerDateText)
                .font(.headline)

            Spacer()

            // Loading indicator with label
            if calendarManager.isLoading {
                HStack(spacing: 4) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Loading...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Toggle to show/hide tasks
            Toggle(isOn: $showTasks) {
                Label("Tasks", systemImage: "checkmark.circle")
                    .font(.caption)
            }
            .toggleStyle(.button)
            .help(showTasks ? "Hide project tasks" : "Show project tasks")

            // Mode switcher
            Picker("", selection: $displayMode) {
                ForEach(CalendarDisplayMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 140)

            // Refresh button with label
            Button {
                _Concurrency.Task {
                    await calendarManager.refreshAll()
                }
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(calendarManager.isLoading)
            .help("Refresh calendar events")

            // Subscriptions button with clear label
            Button {
                showingSubscriptions = true
            } label: {
                Label("Manage Calendars", systemImage: "gear")
            }
            .buttonStyle(.bordered)
            .help("Add or remove calendar subscriptions")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    private static let dayYearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d, yyyy"
        return formatter
    }()

    private static let monthYearFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    private var headerDateText: String {
        switch displayMode {
        case .week:
            let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: selectedDate))!
            let weekEnd = calendar.date(byAdding: .day, value: 6, to: weekStart)!
            let startStr = Self.monthDayFormatter.string(from: weekStart)
            let endStr = Self.dayYearFormatter.string(from: weekEnd)
            return "\(startStr) - \(endStr)"
        case .month:
            return Self.monthYearFormatter.string(from: selectedDate)
        }
    }

    private func navigateDate(by amount: Int) {
        withAnimation {
            switch displayMode {
            case .week:
                selectedDate = calendar.date(byAdding: .weekOfYear, value: amount, to: selectedDate) ?? selectedDate
            case .month:
                selectedDate = calendar.date(byAdding: .month, value: amount, to: selectedDate) ?? selectedDate
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            Text("No Calendars Added")
                .font(.title2.bold())

            Text("Add a calendar subscription to see your events.\nYou can add calendars from Google, Outlook, iCloud, or any service that provides ICS URLs.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)

            Button {
                showingSubscriptions = true
            } label: {
                Label("Add Calendar", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Week Calendar View

struct WeekCalendarView: View {
    @Binding var selectedDate: Date
    let events: [CalendarEvent]

    private let calendar = Calendar.current
    private let hourHeight: CGFloat = 40
    private let timeColumnWidth: CGFloat = 50

    private var weekDays: [Date] {
        let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: selectedDate))!
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }

    private func allDayEventsForDay(_ day: Date) -> [CalendarEvent] {
        eventsForDay(day).filter { $0.isAllDay }
    }

    private func timedEventsForDay(_ day: Date) -> [CalendarEvent] {
        eventsForDay(day).filter { !$0.isAllDay }
    }

    private var hasAnyAllDayEvents: Bool {
        weekDays.contains { !allDayEventsForDay($0).isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Day headers
            dayHeaders

            // All-day events section (if any)
            if hasAnyAllDayEvents {
                Divider()
                allDayEventsSection
            }

            Divider()

            // Time grid with timed events only
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(spacing: 0) {
                        // Time column
                        timeColumn

                        // Day columns (timed events only)
                        ForEach(weekDays, id: \.self) { day in
                            DayColumn(
                                date: day,
                                events: timedEventsForDay(day),
                                hourHeight: hourHeight,
                                isToday: calendar.isDateInToday(day)
                            )
                        }
                    }
                }
                .onAppear {
                    // Scroll to 7am on appear
                    proxy.scrollTo(7, anchor: .top)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var allDayEventsSection: some View {
        HStack(spacing: 0) {
            // Label column
            Text("All Day")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: timeColumnWidth, alignment: .trailing)
                .padding(.trailing, 4)

            // All-day events for each day
            ForEach(weekDays, id: \.self) { day in
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(allDayEventsForDay(day)) { event in
                        AllDayEventBadge(event: event)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
            }
        }
        .padding(.vertical, 4)
        .background(.background)
    }

    private var dayHeaders: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 50)

            ForEach(weekDays, id: \.self) { day in
                VStack(spacing: 2) {
                    Text(dayName(day))
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Text(dayNumber(day))
                        .font(.callout.bold())
                        .foregroundStyle(calendar.isDateInToday(day) ? .white : .primary)
                        .frame(width: 28, height: 28)
                        .background {
                            if calendar.isDateInToday(day) {
                                Circle().fill(.blue)
                            }
                        }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
        .frame(height: 56)
        .background(.background)
    }

    private var timeColumn: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(formatHour(hour))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(width: timeColumnWidth, height: hourHeight, alignment: .topTrailing)
                    .padding(.trailing, 4)
                    .id(hour)
            }
        }
    }

    private func eventsForDay(_ day: Date) -> [CalendarEvent] {
        let dayStart = calendar.startOfDay(for: day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
        return events.filter { event in
            event.startDate < dayEnd && event.endDate > dayStart
        }
    }

    private func dayName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter.string(from: date).uppercased()
    }

    private func dayNumber(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    private func formatHour(_ hour: Int) -> String {
        if hour == 0 { return "12 AM" }
        if hour < 12 { return "\(hour) AM" }
        if hour == 12 { return "12 PM" }
        return "\(hour - 12) PM"
    }
}

// MARK: - All Day Event Badge

struct AllDayEventBadge: View {
    let event: CalendarEvent
    @State private var showingDetail = false

    var body: some View {
        Button {
            showingDetail = true
        } label: {
            Text(event.title)
                .font(.caption2)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(hex: event.color).opacity(0.3))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(Color(hex: event.color), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showingDetail) {
            EventDetailPopover(event: event)
        }
    }
}

// MARK: - Day Column

struct DayColumn: View {
    let date: Date
    let events: [CalendarEvent]
    let hourHeight: CGFloat
    let isToday: Bool

    private let calendar = Calendar.current

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Hour grid lines
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { _ in
                    Rectangle()
                        .fill(.quaternary)
                        .frame(height: 1)
                        .frame(maxWidth: .infinity)
                        .frame(height: hourHeight, alignment: .top)
                }
            }

            // Current time line
            if isToday {
                currentTimeLine
            }

            // Events
            ForEach(events) { event in
                EventBlock(
                    event: event,
                    dayStart: calendar.startOfDay(for: date),
                    hourHeight: hourHeight
                )
            }
        }
        .frame(maxWidth: .infinity)
        .background(isToday ? Color.blue.opacity(0.03) : Color.clear)
    }

    private var currentTimeLine: some View {
        let now = Date()
        let dayStart = calendar.startOfDay(for: date)
        let minutesSinceStart = calendar.dateComponents([.minute], from: dayStart, to: now).minute ?? 0
        let offset = CGFloat(minutesSinceStart) / 60.0 * hourHeight

        return HStack(spacing: 0) {
            Circle()
                .fill(.red)
                .frame(width: 8, height: 8)
            Rectangle()
                .fill(.red)
                .frame(height: 2)
        }
        .offset(y: offset - 4)
    }
}

// MARK: - Event Block

struct EventBlock: View {
    let event: CalendarEvent
    let dayStart: Date
    let hourHeight: CGFloat

    @State private var showingDetail = false

    private let calendar = Calendar.current

    private var topOffset: CGFloat {
        let eventStart = max(event.startDate, dayStart)
        let minutesSinceStart = calendar.dateComponents([.minute], from: dayStart, to: eventStart).minute ?? 0
        return CGFloat(minutesSinceStart) / 60.0 * hourHeight
    }

    private var height: CGFloat {
        let eventStart = max(event.startDate, dayStart)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
        let eventEnd = min(event.endDate, dayEnd)
        let duration = calendar.dateComponents([.minute], from: eventStart, to: eventEnd).minute ?? 0
        return max(20, CGFloat(duration) / 60.0 * hourHeight)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Spacer to push event down to correct position
            Color.clear.frame(height: topOffset)

            // The actual event block
            Button {
                showingDetail = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.caption.bold())
                        .lineLimit(2)

                    if !event.isAllDay {
                        Text(formatTime(event.startDate))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: height, alignment: .top)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(hex: event.color).opacity(0.3))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color(hex: event.color), lineWidth: 2)
                        .opacity(0.5)
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 2)
            .popover(isPresented: $showingDetail) {
                EventDetailPopover(event: event)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}

// MARK: - Event Detail Popover

struct EventDetailPopover: View {
    let event: CalendarEvent
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with color bar
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: event.color))
                    .frame(width: 4)

                Text(event.title)
                    .font(.headline)
            }

            Divider()

            // Time
            Label {
                if event.isAllDay {
                    Text("All day")
                } else {
                    Text("\(formatDateTime(event.startDate)) - \(formatDateTime(event.endDate))")
                }
            } icon: {
                Image(systemName: "clock")
                    .foregroundStyle(.secondary)
            }
            .font(.callout)

            // Location
            if let location = event.location, !location.isEmpty {
                Label {
                    Text(location)
                } icon: {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
            }

            // Description
            if let notes = event.notes, !notes.isEmpty {
                Divider()

                Text(notes)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(5)
            }

            Divider()

            HStack {
                Spacer()
                Button("Close") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 300, alignment: .leading)
    }

    private func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d, h:mm a"
        return formatter.string(from: date)
    }
}

// MARK: - Month Calendar View

struct MonthCalendarView: View {
    @Binding var selectedDate: Date
    let events: [CalendarEvent]

    private let calendar = Calendar.current
    private let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private var monthDays: [[Date?]] {
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: selectedDate))!
        let monthRange = calendar.range(of: .day, in: .month, for: selectedDate)!

        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leadingEmptyDays = firstWeekday - 1

        var days: [Date?] = Array(repeating: nil, count: leadingEmptyDays)
        for day in monthRange {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) {
                days.append(date)
            }
        }

        // Pad to complete last week
        while days.count % 7 != 0 {
            days.append(nil)
        }

        // Split into weeks
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Weekday headers
            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day)
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
            }
            .background(.quaternary.opacity(0.3))

            // Calendar grid
            VStack(spacing: 1) {
                ForEach(monthDays.indices, id: \.self) { weekIndex in
                    HStack(spacing: 1) {
                        ForEach(0..<7, id: \.self) { dayIndex in
                            if let date = monthDays[weekIndex][dayIndex] {
                                MonthDayCell(
                                    date: date,
                                    events: eventsForDay(date),
                                    isToday: calendar.isDateInToday(date),
                                    isSelected: calendar.isDate(date, inSameDayAs: selectedDate)
                                )
                                .onTapGesture {
                                    selectedDate = date
                                }
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                }
            }
            .background(.quaternary.opacity(0.2))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func eventsForDay(_ day: Date) -> [CalendarEvent] {
        let dayStart = calendar.startOfDay(for: day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
        return events.filter { event in
            event.startDate < dayEnd && event.endDate > dayStart
        }
    }
}

// MARK: - Month Day Cell

struct MonthDayCell: View {
    let date: Date
    let events: [CalendarEvent]
    let isToday: Bool
    let isSelected: Bool

    private let calendar = Calendar.current

    // Separate tasks from calendar events - tasks come first
    private var tasks: [CalendarEvent] {
        events.filter { $0.id.hasPrefix("task-") }
    }

    private var calendarEvents: [CalendarEvent] {
        events.filter { !$0.id.hasPrefix("task-") }
    }

    // Show tasks first, then calendar events
    private var sortedEvents: [CalendarEvent] {
        tasks + calendarEvents
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Day number
            HStack {
                Text("\(calendar.component(.day, from: date))")
                    .font(.callout.bold())
                    .foregroundStyle(isToday ? .white : .primary)
                    .frame(width: 28, height: 28)
                    .background {
                        if isToday {
                            Circle().fill(.blue)
                        }
                    }

                Spacer()

                // Task count badge if there are tasks
                if !tasks.isEmpty {
                    HStack(spacing: 2) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                        Text("\(tasks.count)")
                            .font(.caption2.bold())
                    }
                    .foregroundStyle(.orange)
                }
            }

            // Events (show up to 4, tasks first and highlighted)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(sortedEvents.prefix(4)) { event in
                    let isTask = event.id.hasPrefix("task-")

                    HStack(spacing: 4) {
                        if isTask {
                            Image(systemName: "checkmark.circle")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Color(hex: event.color))
                        } else {
                            Circle()
                                .fill(Color(hex: event.color))
                                .frame(width: 6, height: 6)
                        }

                        Text(event.title)
                            .font(.caption2)
                            .fontWeight(isTask ? .semibold : .regular)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, isTask ? 4 : 0)
                    .padding(.vertical, isTask ? 2 : 0)
                    .background(
                        RoundedRectangle(cornerRadius: 3)
                            .fill(isTask ? Color(hex: event.color).opacity(0.2) : Color.clear)
                    )
                }

                if events.count > 4 {
                    Text("+\(events.count - 4) more")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(minHeight: 80)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
        )
        .background(.background)
    }
}

#Preview {
    CalendarView()
}
