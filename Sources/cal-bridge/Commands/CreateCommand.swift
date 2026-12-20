import ArgumentParser

struct CreateCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "create", abstract: "Create an event.")

    @Option var title: String
    @Option(help: "ISO8601 with timezone.") var start: String
    @Option(help: "ISO8601 with timezone.") var end: String
    @Option var calendar: String
    @Flag(name: .customLong("all-day")) var allDay = false
    @Option var notes: String?
    @Option var location: String?

    func run() {
        withBridge { bridge in
            let s = try DateCoding.parse(start, option: "--start")
            let e = try DateCoding.parse(end, option: "--end")
            guard e >= s else { throw BridgeError("--end must not be before --start") }
            let event = try bridge.create(title: title, start: s, end: e, calendarName: calendar,
                                          allDay: allDay, notes: notes, location: location)
            try printJSON(bridge.info(event))
        }
    }
}
