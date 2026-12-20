import EventKit
import Foundation

struct BridgeError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct CalendarInfo: Codable {
    let name: String
    let type: String
    let color: String?
}

struct EventInfo: Codable {
    let title: String
    let start: String
    let end: String
    let allDay: Bool
    let calendar: String
    let location: String?
    let notes: String?
}

final class CalendarBridge {
    let store = EKEventStore()

    // MARK: Authorization

    func requestAccess() throws {
        let semaphore = DispatchSemaphore(value: 0)
        var granted = false
        var failure: Error?
        let completion: (Bool, Error?) -> Void = { ok, error in
            granted = ok
            failure = error
            semaphore.signal()
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: completion)
        } else {
            store.requestAccess(to: .event, completion: completion)
        }
        semaphore.wait()
        if !granted {
            let detail = failure.map { ": \($0.localizedDescription)" } ?? ""
            throw BridgeError("Calendar access denied\(detail). Grant it in System Settings > Privacy & Security > Calendars.")
        }
    }

    // MARK: Calendars

    func calendars() -> [CalendarInfo] {
        store.calendars(for: .event).map(info)
    }

    func calendar(named name: String) throws -> EKCalendar {
        let matches = store.calendars(for: .event).filter { $0.title == name }
        guard let first = matches.first else { throw BridgeError("Calendar not found: \(name)") }
        if matches.count > 1 {
            // Prefer a writable one; duplicates across accounts are common.
            if let writable = matches.first(where: { $0.allowsContentModifications }) { return writable }
        }
        return first
    }

    // MARK: Events

    func events(from: Date, to: Date, calendarName: String?) throws -> [EKEvent] {
        let cals = try calendarName.map { [try calendar(named: $0)] }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: cals)
        return store.events(matching: predicate).sorted { $0.startDate < $1.startDate }
    }

    func create(title: String, start: Date, end: Date, calendarName: String,
                allDay: Bool, notes: String?, location: String?) throws -> EKEvent {
        let cal = try calendar(named: calendarName)
        guard cal.allowsContentModifications else { throw BridgeError("Calendar is read-only: \(calendarName)") }
        let event = EKEvent(eventStore: store)
        event.calendar = cal
        event.title = title
        event.startDate = start
        event.endDate = end
        event.isAllDay = allDay
        event.notes = notes
        event.location = location
        try store.save(event, span: .thisEvent, commit: true)
        return event
    }

    /// Events on the local calendar day of `day` whose title matches exactly.
    func events(titled title: String, onDay day: Date, calendarName: String) throws -> [EKEvent] {
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: day)
        guard let nextDay = cal.date(byAdding: .day, value: 1, to: startOfDay) else {
            throw BridgeError("Could not compute day range")
        }
        return try events(from: startOfDay, to: nextDay, calendarName: calendarName).filter { $0.title == title }
    }

    // MARK: Mapping

    func info(_ calendar: EKCalendar) -> CalendarInfo {
        CalendarInfo(name: calendar.title, type: Self.typeName(calendar.type), color: Self.hex(calendar.cgColor))
    }

    func info(_ event: EKEvent) -> EventInfo {
        EventInfo(
            title: event.title ?? "",
            start: DateCoding.format(event.startDate),
            end: DateCoding.format(event.endDate),
            allDay: event.isAllDay,
            calendar: event.calendar?.title ?? "",
            location: event.location,
            notes: event.notes
        )
    }

    static func typeName(_ type: EKCalendarType) -> String {
        switch type {
        case .local: return "local"
        case .calDAV: return "caldav"
        case .exchange: return "exchange"
        case .subscription: return "subscription"
        case .birthday: return "birthday"
        @unknown default: return "unknown"
        }
    }

    static func hex(_ color: CGColor?) -> String? {
        guard let rgb = color?.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let c = rgb.components, c.count >= 3 else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c[0]), byte(c[1]), byte(c[2]))
    }
}

// MARK: - Dates and output

enum DateCoding {
    static func format(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = .current
        return f.string(from: date)
    }

    static func parse(_ s: String, option: String) throws -> Date {
        let f = ISO8601DateFormatter()
        for options: ISO8601DateFormatter.Options in [[.withInternetDateTime], [.withInternetDateTime, .withFractionalSeconds]] {
            f.formatOptions = options
            if let d = f.date(from: s) { return d }
        }
        throw BridgeError("Invalid ISO8601 date for \(option) (timezone required, e.g. 2026-01-05T09:00:00-05:00): \(s)")
    }

    static func parseDay(_ s: String, option: String) throws -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: s) else { throw BridgeError("Invalid date for \(option), expected YYYY-MM-DD: \(s)") }
        return d
    }
}

func printJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let data = try encoder.encode(value)
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

/// Runs a command body; any failure goes to stderr as plain text with exit code 1.
func withBridge(_ body: (CalendarBridge) throws -> Void) {
    do {
        let bridge = CalendarBridge()
        try bridge.requestAccess()
        try body(bridge)
    } catch {
        let message = (error as? BridgeError)?.description ?? error.localizedDescription
        FileHandle.standardError.write(Data("error: \(message)\n".utf8))
        exit(1)
    }
}
