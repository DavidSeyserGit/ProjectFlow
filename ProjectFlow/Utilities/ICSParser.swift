import Foundation

struct ICSParser {

    /// Parse ICS content and return calendar events
    static func parse(_ icsContent: String, subscriptionId: UUID, color: String) -> [CalendarEvent] {
        var events: [CalendarEvent] = []

        // Split into lines and unfold (ICS uses line folding with space/tab continuation)
        let unfoldedContent = unfoldLines(icsContent)
        let lines = unfoldedContent.components(separatedBy: .newlines)

        var inEvent = false
        var eventProperties: [String: String] = [:]

        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)

            if trimmedLine == "BEGIN:VEVENT" {
                inEvent = true
                eventProperties = [:]
            } else if trimmedLine == "END:VEVENT" {
                inEvent = false
                // Use createEvents to handle recurring events
                let expandedEvents = createEvents(from: eventProperties, subscriptionId: subscriptionId, color: color)
                events.append(contentsOf: expandedEvents)
            } else if inEvent {
                // Parse property
                if let (key, value) = parseProperty(trimmedLine) {
                    eventProperties[key] = value
                }
            }
        }

        return events
    }

    /// Unfold ICS lines (lines starting with space/tab are continuations)
    private static func unfoldLines(_ content: String) -> String {
        var result = content
        // Replace CRLF + space/tab with nothing (unfold)
        result = result.replacingOccurrences(of: "\r\n ", with: "")
        result = result.replacingOccurrences(of: "\r\n\t", with: "")
        result = result.replacingOccurrences(of: "\n ", with: "")
        result = result.replacingOccurrences(of: "\n\t", with: "")
        return result
    }

    /// Parse a property line into key-value pair
    private static func parseProperty(_ line: String) -> (String, String)? {
        // Format: KEY;PARAMS:VALUE or KEY:VALUE
        guard let colonIndex = line.firstIndex(of: ":") else { return nil }

        let keyPart = String(line[..<colonIndex])
        let value = String(line[line.index(after: colonIndex)...])

        // Extract just the key name (before any parameters)
        let key: String
        if let semicolonIndex = keyPart.firstIndex(of: ";") {
            key = String(keyPart[..<semicolonIndex])
        } else {
            key = keyPart
        }

        return (key.uppercased(), unescapeValue(value))
    }

    /// Unescape ICS special characters
    private static func unescapeValue(_ value: String) -> String {
        var result = value
        result = result.replacingOccurrences(of: "\\n", with: "\n")
        result = result.replacingOccurrences(of: "\\,", with: ",")
        result = result.replacingOccurrences(of: "\\;", with: ";")
        result = result.replacingOccurrences(of: "\\\\", with: "\\")
        return result
    }

    /// Create CalendarEvents from parsed properties (handles recurring events)
    private static func createEvent(from properties: [String: String], subscriptionId: UUID, color: String) -> CalendarEvent? {
        // This returns a single event - recurring events are handled by createEvents
        guard let summary = properties["SUMMARY"] else { return nil }

        let uid = properties["UID"] ?? UUID().uuidString
        let location = properties["LOCATION"]
        let description = properties["DESCRIPTION"]

        // Parse dates
        let startDate: Date
        let endDate: Date
        var isAllDay = false

        if let dtstart = properties["DTSTART"] {
            let parsed = parseDate(dtstart)
            startDate = parsed.date ?? Date()
            isAllDay = parsed.isAllDay
        } else {
            return nil
        }

        if let dtend = properties["DTEND"] {
            endDate = parseDate(dtend).date ?? startDate.addingTimeInterval(3600)
        } else if let duration = properties["DURATION"] {
            endDate = startDate.addingTimeInterval(parseDuration(duration))
        } else {
            // Default 1 hour for timed events, full day for all-day
            endDate = isAllDay ? Calendar.current.date(byAdding: .day, value: 1, to: startDate) ?? startDate : startDate.addingTimeInterval(3600)
        }

        return CalendarEvent(
            id: "\(subscriptionId.uuidString)-\(uid)",
            title: summary,
            startDate: startDate,
            endDate: endDate,
            isAllDay: isAllDay,
            location: location,
            notes: description,
            color: color,
            subscriptionId: subscriptionId
        )
    }

    /// Create multiple events from properties, expanding recurring events
    private static func createEvents(from properties: [String: String], subscriptionId: UUID, color: String) -> [CalendarEvent] {
        guard let summary = properties["SUMMARY"] else { return [] }

        let uid = properties["UID"] ?? UUID().uuidString
        let location = properties["LOCATION"]
        let description = properties["DESCRIPTION"]

        // Parse dates
        let startDate: Date
        let endDate: Date
        var isAllDay = false

        if let dtstart = properties["DTSTART"] {
            let parsed = parseDate(dtstart)
            startDate = parsed.date ?? Date()
            isAllDay = parsed.isAllDay
        } else {
            return []
        }

        if let dtend = properties["DTEND"] {
            endDate = parseDate(dtend).date ?? startDate.addingTimeInterval(3600)
        } else if let duration = properties["DURATION"] {
            endDate = startDate.addingTimeInterval(parseDuration(duration))
        } else {
            endDate = isAllDay ? Calendar.current.date(byAdding: .day, value: 1, to: startDate) ?? startDate : startDate.addingTimeInterval(3600)
        }

        let eventDuration = endDate.timeIntervalSince(startDate)

        // Check for recurrence rule
        if let rrule = properties["RRULE"] {
            return expandRecurringEvent(
                uid: uid,
                summary: summary,
                startDate: startDate,
                duration: eventDuration,
                isAllDay: isAllDay,
                location: location,
                description: description,
                rrule: rrule,
                subscriptionId: subscriptionId,
                color: color
            )
        }

        // Single event
        return [CalendarEvent(
            id: "\(subscriptionId.uuidString)-\(uid)",
            title: summary,
            startDate: startDate,
            endDate: endDate,
            isAllDay: isAllDay,
            location: location,
            notes: description,
            color: color,
            subscriptionId: subscriptionId
        )]
    }

    /// Expand a recurring event into individual occurrences
    private static func expandRecurringEvent(
        uid: String,
        summary: String,
        startDate: Date,
        duration: TimeInterval,
        isAllDay: Bool,
        location: String?,
        description: String?,
        rrule: String,
        subscriptionId: UUID,
        color: String
    ) -> [CalendarEvent] {
        var events: [CalendarEvent] = []
        let calendar = Calendar.current

        // Parse RRULE components
        var frequency: String?
        var interval = 1
        var count: Int?
        var until: Date?
        var byDay: [String] = []

        for component in rrule.split(separator: ";") {
            let parts = component.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = String(parts[0])
            let value = String(parts[1])

            switch key {
            case "FREQ": frequency = value
            case "INTERVAL": interval = Int(value) ?? 1
            case "COUNT": count = Int(value)
            case "UNTIL": until = parseDate(value).date
            case "BYDAY": byDay = value.split(separator: ",").map { String($0) }
            default: break
            }
        }

        guard let freq = frequency else {
            // No valid frequency, return single event
            return [CalendarEvent(
                id: "\(subscriptionId.uuidString)-\(uid)",
                title: summary,
                startDate: startDate,
                endDate: startDate.addingTimeInterval(duration),
                isAllDay: isAllDay,
                location: location,
                notes: description,
                color: color,
                subscriptionId: subscriptionId
            )]
        }

        // Limit expansion to reasonable range (1 year from now)
        let now = Date()
        let oneYearFromNow = calendar.date(byAdding: .year, value: 1, to: now) ?? now
        let maxDate = min(until ?? oneYearFromNow, oneYearFromNow)
        let maxCount = min(count ?? 365, 365)

        var currentDate = startDate
        var occurrenceCount = 0

        // Generate occurrences
        while currentDate <= maxDate && occurrenceCount < maxCount {
            // Only include if not too far in the past (keep 3 months back)
            let threeMonthsAgo = calendar.date(byAdding: .month, value: -3, to: now) ?? now
            if currentDate >= threeMonthsAgo {
                let eventEnd = currentDate.addingTimeInterval(duration)
                events.append(CalendarEvent(
                    id: "\(subscriptionId.uuidString)-\(uid)-\(occurrenceCount)",
                    title: summary,
                    startDate: currentDate,
                    endDate: eventEnd,
                    isAllDay: isAllDay,
                    location: location,
                    notes: description,
                    color: color,
                    subscriptionId: subscriptionId
                ))
            }

            occurrenceCount += 1

            // Calculate next occurrence
            switch freq {
            case "DAILY":
                currentDate = calendar.date(byAdding: .day, value: interval, to: currentDate) ?? currentDate
            case "WEEKLY":
                currentDate = calendar.date(byAdding: .weekOfYear, value: interval, to: currentDate) ?? currentDate
            case "MONTHLY":
                currentDate = calendar.date(byAdding: .month, value: interval, to: currentDate) ?? currentDate
            case "YEARLY":
                currentDate = calendar.date(byAdding: .year, value: interval, to: currentDate) ?? currentDate
            default:
                break
            }

            // Safety check to prevent infinite loop
            if currentDate <= startDate {
                break
            }
        }

        return events
    }

    // Cached formatters for ICS date parsing
    private static let icsDateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        formatter.timeZone = TimeZone.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    private static let icsDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    private static let icsLocalDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        formatter.timeZone = TimeZone.current
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    /// Parse ICS date/datetime format using cached formatters
    private static func parseDate(_ dateString: String) -> (date: Date?, isAllDay: Bool) {
        let cleanString = dateString.trimmingCharacters(in: .whitespaces)

        // Check if it's a date-only (all-day event) - format: YYYYMMDD
        if cleanString.count == 8, cleanString.allSatisfy({ $0.isNumber }) {
            return (icsDateOnlyFormatter.date(from: cleanString), true)
        }

        // DateTime format: YYYYMMDDTHHmmss or YYYYMMDDTHHmmssZ
        if cleanString.hasSuffix("Z") {
            // UTC time
            return (icsDateTimeFormatter.date(from: cleanString), false)
        } else {
            // Local time or floating time
            return (icsLocalDateTimeFormatter.date(from: cleanString), false)
        }
    }

    /// Parse ICS duration format (e.g., PT1H30M)
    private static func parseDuration(_ duration: String) -> TimeInterval {
        var seconds: TimeInterval = 0
        var currentNumber = ""
        var isNegative = false
        var inTime = false

        for char in duration {
            if char == "-" {
                isNegative = true
            } else if char == "P" {
                // Start of duration
            } else if char == "T" {
                inTime = true
            } else if char.isNumber {
                currentNumber.append(char)
            } else if let num = Double(currentNumber) {
                switch char {
                case "W": seconds += num * 7 * 24 * 3600 // Weeks
                case "D": seconds += num * 24 * 3600 // Days
                case "H": seconds += num * 3600 // Hours
                case "M": seconds += inTime ? num * 60 : num * 30 * 24 * 3600 // Minutes (time) or Months (date)
                case "S": seconds += num // Seconds
                default: break
                }
                currentNumber = ""
            }
        }

        return isNegative ? -seconds : seconds
    }
}
