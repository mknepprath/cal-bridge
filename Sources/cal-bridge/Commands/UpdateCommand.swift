import ArgumentParser

struct UpdateCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "update",
        abstract: "Update a single non-recurring event matched by title on a date."
    )

    @Option var title: String
    @Option(help: "Local date, YYYY-MM-DD.") var date: String
    @Option var calendar: String
    @Option(name: .customLong("new-title")) var newTitle: String?
    @Option(help: "ISO8601 with timezone.") var start: String?
    @Option(help: "ISO8601 with timezone.") var end: String?
    @Option var notes: String?
    @Option var location: String?

    func run() {
        withBridge { bridge in
            let day = try DateCoding.parseDay(date, option: "--date")
            let matches = try bridge.events(titled: title, onDay: day, calendarName: calendar)
            guard !matches.isEmpty else { throw BridgeError("No event titled \"\(title)\" on \(date) in \(calendar)") }
            let single = matches.filter { !$0.hasRecurrenceRules && $0.occurrenceDate == $0.startDate }
            guard !single.isEmpty else {
                throw BridgeError("Event \"\(title)\" on \(date) is recurring; update supports only non-recurring events")
            }
            guard single.count == 1 else {
                throw BridgeError("\(single.count) events titled \"\(title)\" on \(date) in \(calendar); refusing to guess")
            }
            let event = single[0]
            guard event.calendar.allowsContentModifications else { throw BridgeError("Calendar is read-only: \(calendar)") }

            if let newTitle { event.title = newTitle }
            if let start { event.startDate = try DateCoding.parse(start, option: "--start") }
            if let end { event.endDate = try DateCoding.parse(end, option: "--end") }
            if let notes { event.notes = notes }
            if let location { event.location = location }
            guard event.endDate >= event.startDate else { throw BridgeError("End must not be before start") }

            try bridge.store.save(event, span: .thisEvent, commit: true)
            try printJSON(bridge.info(event))
        }
    }
}
