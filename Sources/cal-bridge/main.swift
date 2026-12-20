import ArgumentParser

struct CalBridgeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "cal-bridge",
        abstract: "EventKit calendar access with JSON on stdout.",
        subcommands: [
            CalendarsCommand.self,
            ListCommand.self,
            CreateCommand.self,
            UpdateCommand.self,
            CancelOccurrenceCommand.self,
        ]
    )
}

CalBridgeCommand.main()
