import ArgumentParser

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "list", abstract: "List events in a date range.")

    @Option(help: "Range start, ISO8601 with timezone.") var from: String
    @Option(help: "Range end, ISO8601 with timezone.") var to: String
    @Option(help: "Restrict to this calendar name.") var calendar: String?

    func run() {
        withBridge { bridge in
            let start = try DateCoding.parse(from, option: "--from")
            let end = try DateCoding.parse(to, option: "--to")
            guard end > start else { throw BridgeError("--to must be after --from") }
            try printJSON(bridge.events(from: start, to: end, calendarName: calendar).map(bridge.info))
        }
    }
}
