import Foundation

/// All mutable application data lives inside the app container. Nothing in the
/// package layer writes outside these directories.
enum AppPaths {
    static let folderName = "SileoLite"
    /// Tests point this at a disposable directory. Production code leaves it nil.
    static var overrideRoot: URL?

    static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var caches: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    static var root: URL { overrideRoot ?? applicationSupport.appendingPathComponent(folderName, isDirectory: true) }
    static var sourcesFile: URL { root.appendingPathComponent("sources.json") }
    static var installedFile: URL { root.appendingPathComponent("installed.json") }
    static var historyFile: URL { root.appendingPathComponent("history.json") }
    static var queueFile: URL { root.appendingPathComponent("queue.json") }
    static var journalFile: URL { root.appendingPathComponent("transaction.json") }
    static var indexCache: URL { root.appendingPathComponent("indexes", isDirectory: true) }
    static var installedRoot: URL { root.appendingPathComponent("installed", isDirectory: true) }
    static var transactionRoot: URL { root.appendingPathComponent("transactions", isDirectory: true) }
    static var downloadCache: URL {
        let base = overrideRoot?.deletingLastPathComponent().appendingPathComponent("downloads", isDirectory: true)
            ?? caches.appendingPathComponent(folderName).appendingPathComponent("downloads", isDirectory: true)
        return base
    }
    static var tempRoot: URL { root.appendingPathComponent("tmp", isDirectory: true) }
    static var logsFile: URL { root.appendingPathComponent("logs.jsonl") }

    static func ensureDirectories() throws {
        let fm = FileManager.default
        for url in [root, indexCache, installedRoot, transactionRoot, downloadCache, tempRoot] {
            try fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUnlessOpen])
        }
    }

    static func packageDirectory(for id: String) -> URL {
        installedRoot.appendingPathComponent(id, isDirectory: true)
    }

    /// Write atomically and protect package metadata while the device is locked.
    static func writeProtected(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let options: Data.WritingOptions = [.atomic, .completeFileProtectionUnlessOpen]
        try data.write(to: url, options: options)
    }
}
