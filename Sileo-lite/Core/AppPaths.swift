import Foundation
import UIKit
import ImageIO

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
    static var imagesDirectory: URL { root.appendingPathComponent("images", isDirectory: true) }
    static var snapshotsRoot: URL { root.appendingPathComponent("snapshots", isDirectory: true) }
    static var logsFile: URL { root.appendingPathComponent("logs.jsonl") }

    static func ensureDirectories() throws {
        let fm = FileManager.default
        for url in [root, indexCache, installedRoot, transactionRoot, downloadCache, tempRoot, imagesDirectory, snapshotsRoot] {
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

/// User-selected PNG files for `image` config fields. Files are normalised
/// into one fixed 512×512 transparent canvas so the source resolution and
/// aspect ratio cannot influence the on-screen size of a native effect. The
/// tweak's own size/scale parameters remain the only source of display size.
enum SileoImageStorage {
    static let normalizedSide: CGFloat = 512
    private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    enum ImportError: LocalizedError {
        case notPNG
        case unreadableImage
        case encodeFailed

        var errorDescription: String? {
            switch self {
            case .notPNG: return "The selected file is not a PNG image."
            case .unreadableImage: return "The PNG image could not be decoded."
            case .encodeFailed: return "The PNG image could not be prepared."
            }
        }
    }

    private static func sanitized(_ raw: String, limit: Int) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        let cleaned = String(raw.map { allowed.contains($0) ? $0 : "_" })
        return String((cleaned.isEmpty ? "image" : cleaned).prefix(limit))
    }

    static func fileName(packageID: String, key: String) -> String {
        "\(sanitized(packageID, limit: 120))-\(sanitized(key, limit: 64)).png"
    }

    static func relativePath(packageID: String, key: String) -> String {
        "images/\(fileName(packageID: packageID, key: key))"
    }

    static func isValidStoredPath(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 512 else { return false }
        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == "images" else { return false }
        let name = String(parts[1])
        guard name.count <= 255, name != ".", name != "..", name.lowercased().hasSuffix(".png") else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        return name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    static func fileURL(for storedPath: String) -> URL? {
        guard isValidStoredPath(storedPath) else { return nil }
        let name = String(storedPath.dropFirst("images/".count))
        let url = AppPaths.imagesDirectory.appendingPathComponent(name).standardizedFileURL
        guard url.path.hasPrefix(AppPaths.imagesDirectory.standardizedFileURL.path + "/") else { return nil }
        return url
    }

    static func data(for storedPath: String) -> Data? {
        guard !storedPath.isEmpty, let url = fileURL(for: storedPath) else { return nil }
        return try? Data(contentsOf: url, options: .mappedIfSafe)
    }

    /// Validates, downsamples and square-pads a user PNG. The result always has
    /// identical pixel dimensions, so only the tweak's built-in size parameter
    /// changes how large the effect appears on screen.
    static func importPNG(from sourceURL: URL, packageID: String, key: String) throws -> String {
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer { if scoped { sourceURL.stopAccessingSecurityScopedResource() } }
        let raw = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        guard raw.count > pngSignature.count, Array(raw.prefix(pngSignature.count)) == pngSignature else {
            throw ImportError.notPNG
        }
        guard let source = CGImageSourceCreateWithData(raw as CFData, nil) else {
            throw ImportError.unreadableImage
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1024,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImportError.unreadableImage
        }
        let side = normalizedSide
        let image = UIImage(cgImage: thumbnail)
        let scale = min(side / max(1, image.size.width), side / max(1, image.size.height))
        let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let drawRect = CGRect(x: (side - drawSize.width) * 0.5,
                              y: (side - drawSize.height) * 0.5,
                              width: drawSize.width, height: drawSize.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let normalized = renderer.image { _ in
            image.draw(in: drawRect)
        }
        guard let png = normalized.pngData() else { throw ImportError.encodeFailed }
        let destination = AppPaths.imagesDirectory.appendingPathComponent(fileName(packageID: packageID, key: key))
        try AppPaths.writeProtected(png, to: destination)
        return relativePath(packageID: packageID, key: key)
    }
}
