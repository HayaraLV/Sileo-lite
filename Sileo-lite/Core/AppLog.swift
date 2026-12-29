import Foundation
import Combine

enum LogLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case debug, info, success, warning, error
    var id: String { rawValue }
    var title: String {
        switch self {
        case .debug: return "Debug"
        case .info: return "Info"
        case .success: return "Success"
        case .warning: return "Warning"
        case .error: return "Error"
        }
    }
}

enum LogCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case app, repository, package, verification, security, sandbox, runtime, kernel, remoteCall, transaction, policy
    var id: String { rawValue }
    var title: String {
        switch self {
        case .app: return "Application"
        case .repository: return "Repositories"
        case .package: return "Packages"
        case .verification: return "Verification"
        case .security: return "Security"
        case .sandbox: return "Sandbox"
        case .runtime: return "Runtime"
        case .kernel: return "Kernel R/W"
        case .remoteCall: return "RemoteCall"
        case .transaction: return "Transactions"
        case .policy: return "Respring"
        }
    }
}

struct LogEntry: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let level: LogLevel
    let category: LogCategory
    let message: String
    let detail: String?
}

/// Structured, persisted diagnostics. Safe to call from any thread.
@MainActor
final class AppLog: ObservableObject {
    static let shared = AppLog()
    static let maximumEntries = 2_000

    @Published private(set) var entries: [LogEntry] = []
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var dirty = false
    private var flushTask: Task<Void, Never>?

    private init() {
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        load()
        flushTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.flushIfNeeded()
            }
        }
    }

    nonisolated func log(_ level: LogLevel, _ category: LogCategory, _ message: String, detail: String? = nil) {
        Task { @MainActor in
            self.append(level, category, message, detail: detail)
        }
    }

    func append(_ level: LogLevel, _ category: LogCategory, _ message: String, detail: String? = nil) {
        let entry = LogEntry(id: UUID(), date: Date(), level: level, category: category,
                             message: message, detail: detail)
        entries.insert(entry, at: 0)
        if entries.count > Self.maximumEntries {
            entries.removeLast(entries.count - Self.maximumEntries)
        }
        dirty = true
        flushIfNeeded()
    }

    func clear() {
        entries.removeAll()
        dirty = true
        flushIfNeeded()
    }

    func exportText() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return entries.reversed().map { entry in
            var line = "[\(formatter.string(from: entry.date))] [\(entry.level.rawValue.uppercased())] [\(entry.category.rawValue)] \(entry.message)"
            if let detail = entry.detail, !detail.isEmpty { line += "\n    \(detail)" }
            return line
        }.joined(separator: "\n")
    }

    func exportURL() throws -> URL {
        let directory = AppPaths.documents.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let url = directory.appendingPathComponent("Sileo-lite-log-\(formatter.string(from: Date())).txt")
        try exportText().data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    private func load() {
        do {
            try AppPaths.ensureDirectories()
            guard FileManager.default.fileExists(atPath: AppPaths.logsFile.path) else { return }
            let data = try Data(contentsOf: AppPaths.logsFile)
            let lines = data.split(separator: 0x0A)
            let decoded = lines.suffix(Self.maximumEntries).compactMap { try? decoder.decode(LogEntry.self, from: Data($0)) }
            entries = Array(decoded.reversed())
        } catch {
            entries = []
        }
    }

    private func flushIfNeeded() {
        guard dirty else { return }
        dirty = false
        do {
            try AppPaths.ensureDirectories()
            let chronological = entries.reversed()
            let data = chronological.reduce(into: Data()) { result, entry in
                if let encoded = try? self.encoder.encode(entry) {
                    result.append(encoded)
                    result.append(0x0A)
                }
            }
            try AppPaths.writeProtected(data, to: AppPaths.logsFile)
        } catch {
            // Logging must never crash the app. The entry remains visible in memory.
        }
    }
}
