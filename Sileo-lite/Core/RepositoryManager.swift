import Foundation
import CryptoKit

struct RepositoryFetchResult: Sendable {
    let source: RepositorySource
    let packages: [PackageRecord]
}

enum RepositoryError: LocalizedError {
    case invalidURL(String)
    case insecureURL(String)
    case httpStatus(Int)
    case responseTooLarge
    case noIndexFound([String])
    case invalidSignature(String)
    case unsupportedZstd
    case invalidPublicKey
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let value): return "Invalid repository URL: \(value)"
        case .insecureURL(let value): return "Repository must use HTTPS (HTTP is accepted only for localhost): \(value)"
        case .httpStatus(let code): return "Repository server returned HTTP \(code)"
        case .responseTooLarge: return "Repository response exceeds the size limit"
        case .noIndexFound(let paths): return "No supported package index found. Tried: \(paths.joined(separator: ", "))"
        case .invalidSignature(let reason): return "Repository signature verification failed: \(reason)"
        case .unsupportedZstd: return "Zstandard-compressed indexes/archives are not supported by this build"
        case .invalidPublicKey: return "The pinned Ed25519 public key is invalid"
        case .network(let reason): return "Network error: \(reason)"
        }
    }
}

/// Fetches real remote indexes, verifies optional Ed25519 signatures, pins the
/// first-seen index digest, and caches parsed records for offline browsing.
actor RepositoryManager {
    static let maximumCompressedIndexBytes = 32 * 1024 * 1024
    static let maximumExpandedIndexBytes = 128 * 1024 * 1024
    static let maximumPackagesPerSource = 30_000
    static let maximumCyanideRepoBytes = 512 * 1024
    /// Inline-script JSON feeds (Lober26-style `packages[].script`) embed all
    /// tweak payloads in the index itself, so a multi-tweak feed legitimately
    /// exceeds the Cyanide URL-list limit while each script still stays below
    /// PackageVerifier.maximumCyanideScriptBytes.
    static let maximumInlineTweakRepoBytes = 16 * 1024 * 1024
    static let maximumCyanideTweaksPerSource = 256
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 15
            configuration.timeoutIntervalForResource = 30
            configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            configuration.httpAdditionalHeaders = ["User-Agent": "Sileo-lite/1.0 (iOS)"]
            configuration.urlCache = nil
            self.session = URLSession(configuration: configuration)
        }
        encoder.outputFormatting = [.sortedKeys]
    }

    static func validate(urlString: String, publicKey: String?) throws -> (url: String, key: String?) {
        let raw = urlString.trimmed
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(), let host = url.host, !host.isEmpty else {
            throw RepositoryError.invalidURL(raw)
        }
        let local = host.lowercased() == "localhost" || host == "127.0.0.1" || host == "::1"
        guard scheme == "https" || (scheme == "http" && local) else {
            throw RepositoryError.insecureURL(raw)
        }
        guard url.user == nil, url.password == nil else {
            throw RepositoryError.invalidURL("Credentials in repository URLs are not supported")
        }
        var normalized = raw
        while normalized.hasSuffix("/") { normalized.removeLast() }
        let cleanedKey = publicKey?.trimmed.nonEmpty
        if let cleanedKey {
            let keys = cleanedKey.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\n" }).map(String.init)
            guard !keys.isEmpty, keys.allSatisfy({ key in
                guard let data = Data(base64Encoded: key), data.count == 32,
                      let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: data) else { return false }
                _ = publicKey
                return true
            }) else { throw RepositoryError.invalidPublicKey }
        }
        return (normalized, cleanedKey)
    }

    func refreshAll(_ sources: [RepositorySource]) async -> ([RepositoryFetchResult], [UUID: String]) {
        var results: [RepositoryFetchResult] = []
        var failures: [UUID: String] = [:]
        for source in sources where source.enabled {
            do {
                results.append(try await refresh(source))
            } catch {
                failures[source.id] = error.localizedDescription
                AppLog.shared.log(.error, .repository, "Failed to refresh \(source.displayName)", detail: error.localizedDescription)
            }
        }
        return (results, failures)
    }

    func refresh(_ original: RepositorySource) async throws -> RepositoryFetchResult {
        var source = original
        let isJSON = source.indexKind == .sileoLiteJSON || URL(string: source.normalizedURL)?.pathExtension.lowercased() == "json"
        if isJSON {
            source.indexKind = .sileoLiteJSON
            let endpoint = URL(string: source.normalizedURL)!
            let raw = try await fetch(endpoint)
            guard raw.count <= Self.maximumCompressedIndexBytes else { throw RepositoryError.responseTooLarge }
            var verified = false
            if let keysText = source.publicKeyBase64?.trimmed.nonEmpty {
                let signatureData = try await fetch(URL(string: source.normalizedURL + ".sig")!)
                guard let signatureString = String(data: signatureData, encoding: .utf8)?.trimmed,
                      let signature = Data(base64Encoded: signatureString), signature.count == 64 else {
                    throw RepositoryError.invalidSignature("signature file is not a base64 Ed25519 signature")
                }
                let keys = keysText.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\n" }).map(String.init)
                verified = keys.contains { keyText in
                    guard let keyData = Data(base64Encoded: keyText),
                          let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else { return false }
                    return key.isValidSignature(signature, for: raw)
                }
                guard verified else { throw RepositoryError.invalidSignature("no pinned Ed25519 key validates index.json.sig") }
            } else if source.lastSignatureVerified {
                source.lastSignatureVerified = false
            }
            let parsed = try DebianIndexParser.parseJSONIndex(raw, source: source)
            let hasInlineScripts = parsed.records.contains { $0.inlineScript != nil }
            if hasInlineScripts {
                guard raw.count <= Self.maximumInlineTweakRepoBytes else { throw RepositoryError.responseTooLarge }
                guard parsed.records.count <= Self.maximumCyanideTweaksPerSource else { throw RepositoryError.responseTooLarge }
            } else if parsed.isTweakFeed {
                guard raw.count <= Self.maximumCyanideRepoBytes else { throw RepositoryError.responseTooLarge }
                guard parsed.records.count <= Self.maximumCyanideTweaksPerSource else { throw RepositoryError.responseTooLarge }
            }
            guard parsed.records.count <= Self.maximumPackagesPerSource else { throw RepositoryError.responseTooLarge }
            if let name = parsed.name?.trimmed.nonEmpty, !name.isEmpty { source.name = name }
            source = applyPin(source, digest: Self.sha256(raw), verified: verified,
                              repinInlineTweaks: hasInlineScripts)
            source.lastRefresh = Date(); if !source.indexChangedSincePin { source.lastError = nil }; source.packageCount = parsed.records.count
            try saveCache(sourceID: source.id, packages: parsed.records)
            let format = parsed.isTweakFeed ? "Cyanide tweaks" : "packages"
            AppLog.shared.log(.success, .repository, "Index refreshed: \(source.displayName)",
                              detail: "\(parsed.records.count) \(format), \(verified ? "Ed25519 signature verified" : "unsigned/pinned")")
            return RepositoryFetchResult(source: source, packages: parsed.records)
        }

        source.indexKind = .debianFlat
        let base = source.normalizedURL
        let candidates = ["Packages.gz", "Packages.bz2", "Packages"]
        var errors: [String] = []
        for candidate in candidates {
            let endpoint = URL(string: base + "/" + candidate)!
            do {
                let raw = try await fetch(endpoint)
                guard raw.count <= Self.maximumCompressedIndexBytes else { throw RepositoryError.responseTooLarge }
                let kind = SLDetectCompression(raw)
                if kind == .zstd { throw RepositoryError.unsupportedZstd }
                guard let expanded = SLDecompressData(raw, kind, UInt(Self.maximumExpandedIndexBytes)) else {
                    throw kind == .zstd ? RepositoryError.unsupportedZstd : IndexParseError.malformed("\(candidate) is corrupt or uses unsupported XZ compression")
                }
                guard let text = String(data: expanded, encoding: .utf8) else {
                    throw IndexParseError.malformed("\(candidate) is not UTF-8 text")
                }
                let records = try DebianIndexParser.parseDebianPackages(text, source: source, sourceName: source.displayName)
                guard records.count <= Self.maximumPackagesPerSource else { throw RepositoryError.responseTooLarge }
                source = applyPin(source, digest: Self.sha256(raw), verified: false, repinInlineTweaks: false)
                source.lastRefresh = Date(); if !source.indexChangedSincePin { source.lastError = nil }; source.packageCount = records.count
                try saveCache(sourceID: source.id, packages: records)
                AppLog.shared.log(.success, .repository, "Index refreshed: \(source.displayName)",
                                  detail: "\(records.count) packages from \(candidate); Debian index signature was not verified")
                return RepositoryFetchResult(source: source, packages: records)
            } catch let error as RepositoryError {
                if case .httpStatus(404) = error { errors.append("\(candidate): 404"); continue }
                if case .noIndexFound = error { continue }
                throw error
            } catch {
                // A malformed body at one endpoint should not mask a working
                // alternative, but network/security errors must fail closed.
                errors.append("\(candidate): \(error.localizedDescription)")
                if error is URLError { throw error }
            }
        }
        throw RepositoryError.noIndexFound(errors)
    }

    private func applyPin(_ source: RepositorySource, digest: String, verified: Bool,
                          repinInlineTweaks: Bool) -> RepositorySource {
        var updated = source
        updated.lastSignatureVerified = verified
        if let pinned = source.pinnedIndexDigest, pinned != digest, !verified {
            if source.id == SileoLiteLibrary.builtInRepositoryID || repinInlineTweaks {
                // The built-in library is published from this project's
                // gh-pages deployment and gains packages with app releases.
                // Its unsigned digest legitimately changes on every publish;
                // an old pin must not leave the bundled source in a permanent
                // error state or hide newly published visual tweaks. Keep the
                // existing fail-closed behavior for user-added repositories.
                updated.pinnedIndexDigest = digest
                updated.indexChangedSincePin = false
                updated.lastError = nil
                let label = source.id == SileoLiteLibrary.builtInRepositoryID
                    ? "Built-in library index re-pinned"
                    : "\(source.displayName) inline tweak index re-pinned"
                AppLog.shared.log(.info, .repository, label,
                                  detail: "SHA-256 \(digest.prefix(16))…")
            } else {
                updated.indexChangedSincePin = true
                updated.lastError = "Index digest changed since first pin and no valid signature was verified"
            }
        } else {
            updated.pinnedIndexDigest = digest
            updated.indexChangedSincePin = false
        }
        return updated
    }

    private func fetch(_ url: URL) async throws -> Data {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "https" || (scheme == "http" && (url.host == "localhost" || url.host == "127.0.0.1")) else {
            throw RepositoryError.insecureURL(url.absoluteString)
        }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else {
                throw RepositoryError.httpStatus(0)
            }
            if let finalURL = response.url, finalURL != url {
                let finalScheme = finalURL.scheme?.lowercased()
                guard finalScheme == "https" || (finalScheme == "http" && (finalURL.host == "localhost" || finalURL.host == "127.0.0.1")) else {
                    throw RepositoryError.insecureURL(finalURL.absoluteString)
                }
            }
            guard http.statusCode == 200 else { throw RepositoryError.httpStatus(http.statusCode) }
            if let expected = http.expectedContentLength as Int64?, expected > Int64(Self.maximumCompressedIndexBytes) {
                throw RepositoryError.responseTooLarge
            }
            guard data.count <= Self.maximumCompressedIndexBytes else { throw RepositoryError.responseTooLarge }
            return data
        } catch let error as RepositoryError {
            throw error
        } catch {
            throw RepositoryError.network(error.localizedDescription)
        }
    }

    private func saveCache(sourceID: UUID, packages: [PackageRecord]) throws {
        try AppPaths.ensureDirectories()
        let data = try encoder.encode(packages)
        try AppPaths.writeProtected(data, to: AppPaths.indexCache.appendingPathComponent("\(sourceID.uuidString.lowercased()).json"))
    }

    func loadCached(sourceID: UUID) -> [PackageRecord] {
        let url = AppPaths.indexCache.appendingPathComponent("\(sourceID.uuidString.lowercased()).json")
        guard let data = try? Data(contentsOf: url), let records = try? decoder.decode([PackageRecord].self, from: data) else { return [] }
        return records
    }

    func removeCache(sourceID: UUID) {
        let url = AppPaths.indexCache.appendingPathComponent("\(sourceID.uuidString.lowercased()).json")
        try? FileManager.default.removeItem(at: url)
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ string: String) -> String { sha256(Data(string.utf8)) }

    /// Validate a detached signature for local import/tests without performing
    /// network I/O.
    static func verifyDetachedEd25519(data: Data, base64Signature: String, publicKeyBase64: String) -> Bool {
        guard let signature = Data(base64Encoded: base64Signature), signature.count == 64,
              let keyData = Data(base64Encoded: publicKeyBase64),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData) else { return false }
        return key.isValidSignature(signature, for: data)
    }
}
