import SwiftUI
import CoreData

struct TodayView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @StateObject private var calendarManager = CalendarManager.shared
    @StateObject private var subscriptionManager = CalendarSubscriptionManager.shared

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Task.dueDate, ascending: true)],
        predicate: NSPredicate(format: "status != %@", "done")
    )
    private var allTasks: FetchedResults<Task>

    @State private var showingQuickSchedule = false
    @State private var taskToSchedule: Task?
    @State private var showingCalendarSettings = false

    private var overdueTasks: [Task] {
        let calendar = Calendar.current
        return allTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due < Date() && !calendar.isDateInToday(due)
        }
    }

    private var todayTasks: [Task] {
        allTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return Calendar.current.isDateInToday(due)
        }
    }

    private var noDueDateTasks: [Task] {
        allTasks.filter { $0.dueDate == nil }
    }

    private var topBacklogTasks: [Task] {
        Array(noDueDateTasks.prefix(5))
    }

    // Tasks due in the next 7 days (excluding today and overdue)
    private var upcomingWeekTasks: [Task] {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date()))!
        let weekFromNow = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date()))!

        return allTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due >= tomorrow && due < weekFromNow
        }.sorted { ($0.dueDate ?? Date()) < ($1.dueDate ?? Date()) }
    }

    // Tasks due in week 2 (days 8-14)
    private var upcomingTwoWeeksTasks: [Task] {
        let calendar = Calendar.current
        let weekFromNow = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date()))!
        let twoWeeksFromNow = calendar.date(byAdding: .day, value: 14, to: calendar.startOfDay(for: Date()))!

        return allTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due >= weekFromNow && due < twoWeeksFromNow
        }.sorted { ($0.dueDate ?? Date()) < ($1.dueDate ?? Date()) }
    }

    // Projects due in the next 7 days
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Project.dueDate, ascending: true)],
        predicate: NSPredicate(format: "dueDate != nil")
    )
    private var projectsWithDueDates: FetchedResults<Project>

    private var upcomingWeekProjects: [Project] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekFromNow = calendar.date(byAdding: .day, value: 7, to: today)!

        return projectsWithDueDates.filter { project in
            guard let due = project.dueDate else { return false }
            return due >= today && due < weekFromNow
        }
    }

    // Projects due in week 2 (days 8-14)
    private var upcomingTwoWeeksProjects: [Project] {
        let calendar = Calendar.current
        let weekFromNow = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date()))!
        let twoWeeksFromNow = calendar.date(byAdding: .day, value: 14, to: calendar.startOfDay(for: Date()))!

        return projectsWithDueDates.filter { project in
            guard let due = project.dueDate else { return false }
            return due >= weekFromNow && due < twoWeeksFromNow
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header with focus indicator
                headerView

                // Calendar setup prompt
                if !calendarManager.hasSubscriptions {
                    calendarSetupPrompt
                }

                // Due This Week / Two Weeks section - FIRST and most prominent (two columns)
                dueThisWeekSection

                // Overdue alert - prominent for ADHD
                if !overdueTasks.isEmpty {
                    overdueAlertSection
                }

                // Visual timeline showing calendar + tasks merged
                visualTimelineSection

                // Quick capture suggestion if empty
                if todayTasks.isEmpty && overdueTasks.isEmpty && subscriptionManager.events.isEmpty {
                    emptyDayView
                }

                // Backlog with quick "Do Today" action
                if !topBacklogTasks.isEmpty {
                    backlogSection
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            await calendarManager.refreshAll()
        }
        .sheet(item: $taskToSchedule) { task in
            QuickScheduleSheet(task: task, calendarManager: calendarManager)
        }
        .sheet(isPresented: $showingCalendarSettings) {
            CalendarSubscriptionsView(calendarManager: subscriptionManager)
        }
    }

    // MARK: - Calendar Setup Prompt
    private var calendarSetupPrompt: some View {
        HStack(spacing: 16) {
            Image(systemName: "calendar.badge.plus")
                .font(.title2)
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 4) {
                Text("Step 1: Connect Your Calendar")
                    .font(.headline)

                Text("See your Google Calendar, Outlook, or iCloud events right here in your timeline. No more switching apps!")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                showingCalendarSettings = true
            } label: {
                Label("Add Calendar Now", systemImage: "plus.circle.fill")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.blue.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                )
        )
    }

    // MARK: - Overdue Alert (High visibility for ADHD)
    private var overdueAlertSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.white)
                Text("\(overdueTasks.count) overdue task\(overdueTasks.count == 1 ? "" : "s")")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()

                Button {
                    // Reschedule all overdue to today
                    rescheduleAllOverdueToToday()
                } label: {
                    Text("Move all to today")
                        .font(.caption.bold())
                        .foregroundStyle(.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(.plain)
            }

            ForEach(overdueTasks) { task in
                OverdueTaskRow(task: task, onReschedule: {
                    rescheduleToToday(task)
                })
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.red)
        )
    }

    private func rescheduleToToday(_ task: Task) {
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        if let oldDue = task.dueDate {
            let timeComponents = calendar.dateComponents([.hour, .minute], from: oldDue)
            components.hour = timeComponents.hour
            components.minute = timeComponents.minute
        } else {
            components.hour = 17
            components.minute = 0
        }
        task.dueDate = calendar.date(from: components)
        try? viewContext.save()
    }

    private func rescheduleAllOverdueToToday() {
        for task in overdueTasks {
            rescheduleToToday(task)
        }
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Title row
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Home")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(formatDayHeader())
                        .font(.largeTitle.bold())
                }

                Spacer()

                Button {
                    showingCalendarSettings = true
                } label: {
                    Label("Manage Calendars", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(.bordered)
                .help("Add or manage your calendar subscriptions")
            }

            // Focus summary for ADHD - clear counts with labels
            HStack(spacing: 16) {
                FocusChip(
                    icon: "checkmark.circle",
                    count: todayTasks.count + overdueTasks.count,
                    label: "tasks to do",
                    color: .blue
                )
                FocusChip(
                    icon: "calendar",
                    count: subscriptionManager.todayEvents().count,
                    label: "calendar events",
                    color: .purple
                )
                if let nextItem = nextUpcomingItem() {
                    Spacer()
                    NextUpView(item: nextItem)
                }
            }
        }
    }

    private func nextUpcomingItem() -> TimelineItem? {
        let now = Date()
        return buildTimeline().first { item in
            item.time > now
        }
    }

    // MARK: - Visual Timeline (Calendar + Tasks merged)
    private var visualTimelineSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Today's Schedule", systemImage: "clock.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Spacer()

                if subscriptionManager.isLoading {
                    ProgressView()
                        .scaleEffect(0.7)
                }

                // Current time indicator
                Text(formatCurrentTime())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // Visual hour-by-hour timeline
            let timelineItems = buildTimeline()
            let todayEvents = subscriptionManager.todayEvents()

            if timelineItems.isEmpty && todayEvents.isEmpty {
                Text("No scheduled items - add tasks or connect your calendar")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                // Hour blocks from 8am to 8pm
                LazyVStack(spacing: 0) {
                    ForEach(8..<21) { hour in
                        HourBlock(
                            hour: hour,
                            timelineItems: timelineItems,
                            calendarEvents: todayEvents
                        )
                    }
                }
                .background(
                    // Current time line
                    GeometryReader { geo in
                        let hourHeight: CGFloat = 60
                        let calendar = Calendar.current
                        let hour = calendar.component(.hour, from: Date())
                        let minute = calendar.component(.minute, from: Date())
                        if hour >= 8 && hour < 21 {
                            let offset = CGFloat(hour - 8) * hourHeight + CGFloat(minute) / 60.0 * hourHeight
                            HStack(spacing: 4) {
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
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private func formatCurrentTime() -> String {
        Self.timeFormatter.string(from: Date())
    }

    // MARK: - Due This Week (Two Column Layout)
    private var dueThisWeekSection: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: 16) {
                // Left column - Due This Week
                dueThisWeekColumn

                // Right column - Due in Two Weeks
                dueInTwoWeeksColumn
            }
        }
        .frame(height: 220)
    }

    private var dueThisWeekColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Due This Week", systemImage: "calendar.badge.exclamationmark")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Text("\(upcomingWeekProjects.count + upcomingWeekTasks.count)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            if upcomingWeekProjects.isEmpty && upcomingWeekTasks.isEmpty {
                Text("Nothing due this week")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                // Projects due this week
                if !upcomingWeekProjects.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Projects")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)

                        ForEach(upcomingWeekProjects, id: \.objectID) { project in
                            DueProjectRow(project: project)
                        }
                    }
                }

                // Tasks due this week
                if !upcomingWeekTasks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tasks")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)

                        ForEach(upcomingWeekTasks.prefix(6), id: \.objectID) { task in
                            DueTaskRow(task: task)
                        }

                        if upcomingWeekTasks.count > 6 {
                            Text("+ \(upcomingWeekTasks.count - 6) more")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }

    private var dueInTwoWeeksColumn: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Due in Two Weeks", systemImage: "calendar")
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Text("\(upcomingTwoWeeksProjects.count + upcomingTwoWeeksTasks.count)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            if upcomingTwoWeeksProjects.isEmpty && upcomingTwoWeeksTasks.isEmpty {
                Text("Nothing due in week 2")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                // Projects due in two weeks
                if !upcomingTwoWeeksProjects.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Projects")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)

                        ForEach(upcomingTwoWeeksProjects, id: \.objectID) { project in
                            DueProjectRow(project: project)
                        }
                    }
                }

                // Tasks due in two weeks
                if !upcomingTwoWeeksTasks.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tasks")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)

                        ForEach(upcomingTwoWeeksTasks.prefix(6), id: \.objectID) { task in
                            DueTaskRow(task: task)
                        }

                        if upcomingTwoWeeksTasks.count > 6 {
                            Text("+ \(upcomingTwoWeeksTasks.count - 6) more")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }

    // MARK: - Backlog with Quick Schedule
    private var backlogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Backlog", systemImage: "tray.full")
                    .font(.headline)
                    .foregroundStyle(.gray)

                Spacer()

                Text("\(noDueDateTasks.count) unscheduled")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(topBacklogTasks) { task in
                BacklogTaskRow(task: task, onDoToday: {
                    scheduleForToday(task)
                }, onSchedule: {
                    taskToSchedule = task
                })
            }

            if noDueDateTasks.count > 5 {
                Text("+ \(noDueDateTasks.count - 5) more tasks")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private func scheduleForToday(_ task: Task) {
        // Find next available slot today
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = 17 // Default to 5 PM
        components.minute = 0
        task.dueDate = calendar.date(from: components)
        try? viewContext.save()
    }

    private var emptyDayView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)

            Text("Your day is clear!")
                .font(.title2.bold())

            Text("Use Command+Shift+Space to quickly capture tasks")
                .font(.body)
                .foregroundStyle(.secondary)

            if !noDueDateTasks.isEmpty {
                Button {
                    // Quick action: schedule top backlog task for today
                    if let firstTask = topBacklogTasks.first {
                        scheduleForToday(firstTask)
                    }
                } label: {
                    Label("Add a task from backlog", systemImage: "plus.circle")
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func formatDayHeader() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: Date())
    }

    // MARK: - Timeline Builder
    struct TimelineItem: Identifiable {
        let id = UUID()
        let time: Date
        let type: ItemType

        enum ItemType {
            case task(Task)
            case event(CalendarEvent)
        }
    }

    private func buildTimeline() -> [TimelineItem] {
        var items: [TimelineItem] = []

        // Add today's tasks
        for task in todayTasks {
            if let due = task.dueDate {
                items.append(TimelineItem(time: due, type: .task(task)))
            }
        }

        // Add calendar events
        for event in subscriptionManager.todayEvents() {
            items.append(TimelineItem(time: event.startDate, type: .event(event)))
        }

        return items.sorted { $0.time < $1.time }
    }
}

// MARK: - Supporting Views

struct FocusChip: View {
    let icon: String
    let count: Int
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
            Text("\(count)")
                .font(.headline.monospacedDigit())
            Text(label)
                .font(.caption)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(color.opacity(0.15))
        )
    }
}

struct NextUpView: View {
    let item: TodayView.TimelineItem

    var body: some View {
        HStack(spacing: 6) {
            Text("Next up:")
                .font(.caption)
                .foregroundStyle(.secondary)

            switch item.type {
            case .task(let task):
                Text(task.title ?? "Task")
                    .font(.caption.bold())
                    .lineLimit(1)
            case .event(let event):
                Text(event.title)
                    .font(.caption.bold())
                    .lineLimit(1)
            }

            Text("at \(formatTime(item.time))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(.orange.opacity(0.15))
        )
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}

struct HourBlock: View {
    let hour: Int
    let timelineItems: [TodayView.TimelineItem]
    let calendarEvents: [CalendarEvent]

    private var itemsInHour: [TodayView.TimelineItem] {
        timelineItems.filter { item in
            Calendar.current.component(.hour, from: item.time) == hour
        }
    }

    private var eventsInHour: [CalendarEvent] {
        calendarEvents.filter { event in
            let startHour = Calendar.current.component(.hour, from: event.startDate)
            let endHour = Calendar.current.component(.hour, from: event.endDate)
            return hour >= startHour && hour < endHour
        }
    }

    private var isCurrentHour: Bool {
        Calendar.current.component(.hour, from: Date()) == hour
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // Hour label
            Text(formatHour(hour))
                .font(.caption.monospacedDigit())
                .foregroundStyle(isCurrentHour ? .primary : .tertiary)
                .frame(width: 50, alignment: .trailing)

            // Content area
            VStack(alignment: .leading, spacing: 4) {
                // Calendar event blocks
                ForEach(eventsInHour, id: \.id) { event in
                    CalendarBlockView(event: event, hour: hour)
                }

                // Tasks in this hour
                ForEach(itemsInHour) { item in
                    if case .task(let task) = item.type {
                        CompactTaskRow(task: task)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 60, alignment: .top)
        .padding(.vertical, 2)
        .background(
            Rectangle()
                .fill(isCurrentHour ? Color.orange.opacity(0.05) : Color.clear)
        )
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func formatHour(_ hour: Int) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h a"
        var components = DateComponents()
        components.hour = hour
        let date = Calendar.current.date(from: components) ?? Date()
        return formatter.string(from: date)
    }
}

struct CalendarBlockView: View {
    let event: CalendarEvent
    let hour: Int

    private var isStartHour: Bool {
        Calendar.current.component(.hour, from: event.startDate) == hour
    }

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: event.color))
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 1) {
                if isStartHour {
                    Text(event.title)
                        .font(.caption.bold())
                        .lineLimit(1)

                    if !event.isAllDay {
                        Text(formatEventTime(event))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(hex: event.color).opacity(0.15))
        )
    }

    private func formatEventTime(_ event: CalendarEvent) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return "\(formatter.string(from: event.startDate)) - \(formatter.string(from: event.endDate))"
    }
}

struct CompactTaskRow: View {
    @ObservedObject var task: Task
    @Environment(\.managedObjectContext) private var viewContext

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation {
                    task.status = task.status == "done" ? "todo" : "done"
                    try? viewContext.save()
                }
            } label: {
                Image(systemName: status == .done ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(status == .done ? .green : .secondary)
            }
            .buttonStyle(.plain)

            if priority != .none {
                Circle()
                    .fill(priority.color)
                    .frame(width: 6, height: 6)
            }

            Text(task.title ?? "Task")
                .font(.caption)
                .strikethrough(status == .done)
                .foregroundStyle(status == .done ? .secondary : .primary)
                .lineLimit(1)

            if let projectName = task.project?.name {
                Text(projectName)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.blue.opacity(0.1))
        )
    }
}

struct OverdueTaskRow: View {
    @ObservedObject var task: Task
    let onReschedule: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title ?? "Task")
                    .font(.callout.bold())
                    .foregroundStyle(.white)

                if let project = task.project?.name {
                    Text(project)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }

            Spacer()

            if let due = task.dueDate {
                Text(formatOverdueDate(due))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            }

            Button("Today") {
                onReschedule()
            }
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(.white.opacity(0.2)))
            .foregroundStyle(.white)
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
    }

    private func formatOverdueDate(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
        if days == 1 { return "Yesterday" }
        return "\(days) days ago"
    }
}

struct BacklogTaskRow: View {
    @ObservedObject var task: Task
    let onDoToday: () -> Void
    let onSchedule: () -> Void

    @State private var isHovering = false

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    var body: some View {
        HStack(spacing: 10) {
            if priority != .none {
                Circle()
                    .fill(priority.color)
                    .frame(width: 8, height: 8)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title ?? "Task")
                    .font(.callout)

                if let project = task.project?.name {
                    Text(project)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if isHovering {
                HStack(spacing: 8) {
                    Button("Do Today") {
                        onDoToday()
                    }
                    .font(.caption.bold())
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button {
                        onSchedule()
                    } label: {
                        Image(systemName: "calendar.badge.plus")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovering ? Color.gray.opacity(0.1) : Color.clear)
        )
        .onHover { isHovering = $0 }
    }
}

// MARK: - Quick Schedule Sheet
struct QuickScheduleSheet: View {
    @ObservedObject var task: Task
    @ObservedObject var calendarManager: CalendarManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.managedObjectContext) private var viewContext

    @State private var selectedDate = Date()
    @State private var selectedTime = Date()

    var body: some View {
        VStack(spacing: 20) {
            Text("Schedule Task")
                .font(.headline)

            Text(task.title ?? "Task")
                .font(.title3)
                .foregroundStyle(.secondary)

            Divider()

            // Quick date buttons
            HStack(spacing: 12) {
                QuickDateButton(label: "Today", date: Date()) {
                    selectedDate = Date()
                }
                QuickDateButton(label: "Tomorrow", date: Calendar.current.date(byAdding: .day, value: 1, to: Date())!) {
                    selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
                }
                QuickDateButton(label: "Next Week", date: Calendar.current.date(byAdding: .weekOfYear, value: 1, to: Date())!) {
                    selectedDate = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: Date())!
                }
            }

            DatePicker("Date", selection: $selectedDate, displayedComponents: .date)
            DatePicker("Time", selection: $selectedTime, displayedComponents: .hourAndMinute)

            // Show calendar events on selected date for context
            let events = calendarManager.loadEvents(
                from: Calendar.current.startOfDay(for: selectedDate),
                to: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: selectedDate))!
            )
            if !events.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Events on this day:")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    ForEach(events.prefix(3), id: \.id) { event in
                        HStack {
                            Circle()
                                .fill(Color(hex: event.color))
                                .frame(width: 6, height: 6)
                            Text(event.title)
                                .font(.caption)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Schedule") {
                    let calendar = Calendar.current
                    var components = calendar.dateComponents([.year, .month, .day], from: selectedDate)
                    let timeComponents = calendar.dateComponents([.hour, .minute], from: selectedTime)
                    components.hour = timeComponents.hour
                    components.minute = timeComponents.minute
                    task.dueDate = calendar.date(from: components)
                    try? viewContext.save()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 350)
    }
}

struct QuickDateButton: View {
    let label: String
    let date: Date
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(label)
                    .font(.caption.bold())
                Text(formatShortDate(date))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
    }

    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

struct TodayTaskRow: View {
    @ObservedObject var task: Task
    @Environment(\.managedObjectContext) private var viewContext
    var showDate: Bool = true

    @State private var isHovering = false

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    var body: some View {
        HStack(spacing: 12) {
            // Checkbox
            Button {
                withAnimation {
                    task.status = task.status == "done" ? "todo" : "done"
                    try? viewContext.save()
                }
            } label: {
                Image(systemName: status == .done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(status == .done ? .green : .secondary)
            }
            .buttonStyle(.plain)

            // Priority indicator
            if priority != .none {
                Circle()
                    .fill(priority.color)
                    .frame(width: 8, height: 8)
            }

            // Task info
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title ?? "Untitled")
                    .strikethrough(status == .done)
                    .foregroundStyle(status == .done ? .secondary : .primary)

                if let projectName = task.project?.name {
                    Text(projectName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Time
            if showDate, let due = task.dueDate {
                Text(formatTime(due))
                    .font(.caption)
                    .foregroundStyle(due < Date() && status != .done ? .red : .secondary)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovering ? Color.gray.opacity(0.1) : Color.clear)
        )
        .onHover { isHovering = $0 }
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}

// MARK: - Due Project Row
struct DueProjectRow: View {
    @ObservedObject var project: Project

    private var daysUntilDue: Int {
        guard let due = project.dueDate else { return 0 }
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: due)).day ?? 0
    }

    private var urgencyColor: Color {
        switch daysUntilDue {
        case 0: return .red
        case 1: return .orange
        case 2...3: return .yellow
        default: return .green
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            // Color indicator
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: project.color ?? "#007AFF"))
                .frame(width: 4, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(project.name ?? "Project")
                    .font(.callout.bold())

                if let due = project.dueDate {
                    Text(formatDueDate(due))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Days remaining badge
            HStack(spacing: 4) {
                Image(systemName: daysUntilDue == 0 ? "exclamationmark.triangle.fill" : "clock")
                    .font(.caption2)
                Text(daysUntilDue == 0 ? "Today" : daysUntilDue == 1 ? "Tomorrow" : "\(daysUntilDue) days")
                    .font(.caption.bold())
            }
            .foregroundStyle(urgencyColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(urgencyColor.opacity(0.15))
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.purple.opacity(0.05))
        )
    }

    private func formatDueDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: date)
    }
}

// MARK: - Due Task Row
struct DueTaskRow: View {
    @ObservedObject var task: Task
    @Environment(\.managedObjectContext) private var viewContext

    private var priority: TaskPriority {
        TaskPriority(rawValue: task.priority) ?? .none
    }

    private var status: TaskStatus {
        TaskStatus(rawValue: task.status ?? "todo") ?? .todo
    }

    private var daysUntilDue: Int {
        guard let due = task.dueDate else { return 0 }
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: due)).day ?? 0
    }

    var body: some View {
        HStack(spacing: 10) {
            // Checkbox
            Button {
                withAnimation {
                    task.status = task.status == "done" ? "todo" : "done"
                    try? viewContext.save()
                }
            } label: {
                Image(systemName: status == .done ? "checkmark.circle.fill" : "circle")
                    .font(.callout)
                    .foregroundStyle(status == .done ? .green : .secondary)
            }
            .buttonStyle(.plain)

            // Priority indicator
            if priority != .none {
                Circle()
                    .fill(priority.color)
                    .frame(width: 6, height: 6)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(task.title ?? "Task")
                    .font(.callout)
                    .strikethrough(status == .done)
                    .foregroundStyle(status == .done ? .secondary : .primary)

                HStack(spacing: 6) {
                    if let projectName = task.project?.name {
                        Text(projectName)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    if let due = task.dueDate {
                        Text(formatDayName(due))
                            .font(.caption2)
                            .foregroundStyle(daysUntilDue <= 1 ? .orange : .secondary)
                    }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.gray.opacity(0.05))
        )
    }

    private func formatDayName(_ date: Date) -> String {
        let days = daysUntilDue
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }

        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }
}

#Preview {
    TodayView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
        .frame(width: 500, height: 700)
}
