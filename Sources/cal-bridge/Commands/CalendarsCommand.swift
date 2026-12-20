import ArgumentParser

struct CalendarsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "calendars", abstract: "List all calendars.")

    func run() {
        withBridge { bridge in try printJSON(bridge.calendars()) }
    }
}
