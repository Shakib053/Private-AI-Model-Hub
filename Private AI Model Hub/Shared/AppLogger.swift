import OSLog

enum AppLogger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.shakib053.privateaimodelhub"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let chat = Logger(subsystem: subsystem, category: "chat")
}
