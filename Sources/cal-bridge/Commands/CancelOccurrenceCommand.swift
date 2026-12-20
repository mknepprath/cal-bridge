import ArgumentParser
import EventKit

struct CancelOccurrenceCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "cancel-occurrence",
        abstract: "Remove one occurrence of a recurring event."
    )

    @Option var title: String
    @Option(help: "Start of the occurrence, ISO8601 with timezone.") var start: String
    @Option var calendar: String

    func run() {
        withBridge { bridge in
            let when = try DateCoding.parse(start, option: "--start")
            // EventKit has no public exclusion-date API; removing with .thisEvent
            // makes the store record an exception for that occurrence only.
            let matches = try bridge.events(from: when.addingTimeInterval(-60), to: when.addingTimeInterval(60), calendarName: calendar)
                .filter { $0.title == title && $0.hasRecurrenceRules && abs($0.startDate.timeIntervalSince(when)) < 1 }
            guard matches.count == 1 else {
                throw BridgeError(matches.isEmpty
                    ? "No recurring occurrence of \"\(title)\" starting at \(start) in \(calendar)"
                    : "\(matches.count) occurrences match; refusing to guess")
            }
            let event = matches[0]
            guard event.calendar.allowsContentModifications else { throw BridgeError("Calendar is read-only: \(calendar)") }
            let removed = bridge.info(event)
            try bridge.store.remove(event, span: .thisEvent, commit: true)
            try printJSON(removed)
        }
    }
}
