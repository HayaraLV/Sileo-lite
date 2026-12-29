import Foundation

enum IndexParseError: LocalizedError {
    case malformed(String)
    case missingField(String, String)
    case invalidValue(String)
    var errorDescription: String? {
        switch self {
        case .malformed(let message): return "Malformed package index: \(message)"
        case .missingField(let package, let field): return "Package \(package) has no \(field) field"
        case .invalidValue(let message): return message
        }
    }
}

/// Parses the RFC-822 style `Packages` index used by Sileo/Debian repositories
/// and Sileo-lite's signed JSON index. No local catalog is consulted here.
struct DebianIndexParser {
    static func parseDebianPackages(_ text: String, source: RepositorySource, sourceName: String, indexedAt: Date = Date()) throws -> [PackageRecord] {
        let stanzas = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
        var records: [PackageRecord] = []
        for stanza in stanzas where !stanza.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var fields: [String: String] = [:]
            var currentKey: String?
            for line in stanza.components(separatedBy: "\n") {
                if line.hasPrefix(" ") || line.hasPrefix("\t") {
                    if let key = currentKey {
                        fields[key, default: ""] += (fields[key, default: ""].isEmpty ? "" : "\n") + line.trimmingCharacters(in: .whitespaces)
                    }
                } else if let colon = line.firstIndex(of: ":") {
                    let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                    let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    fields[key] = value
                    currentKey = key
                }
            }
            if fields.isEmpty { continue }
            records.append(try makeRecord(fields: fields, source: source, sourceName: sourceName, indexedAt: indexedAt))
        }
        return records
    }

    static func parseJSONIndex(_ data: Data, source: RepositorySource, indexedAt: Date = Date()) throws -> (name: String?, records: [PackageRecord]) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawPackages = object["packages"] as? [[String: Any]] else {
            throw IndexParseError.malformed("Sileo-lite JSON index needs a packages array")
        }
        let name = object["name"] as? String
        var records: [PackageRecord] = []
        for package in rawPackages {
            var fields: [String: String] = [:]
            for (key, value) in package {
                let lower = key.lowercased()
                if let string = value as? String {
                    fields[lower] = string
                } else if let number = value as? NSNumber {
                    fields[lower] = number.stringValue
                } else if let list = value as? [String] {
                    fields[lower] = list.joined(separator: lower.contains("screenshot") ? "," : ", ")
                }
            }
            // Accept both Debian names (Package) and natural JSON names.
            if fields["package"] == nil { fields["package"] = fields["id"] }
            records.append(try makeRecord(fields: fields, source: source, sourceName: name ?? source.displayName, indexedAt: indexedAt))
        }
        return (name, records)
    }

    static func makeRecord(fields: [String: String], source: RepositorySource, sourceName: String, indexedAt: Date) throws -> PackageRecord {
        guard let packageID = fields["package"]?.trimmed.lowercased(), !packageID.isEmpty else {
            throw IndexParseError.missingField("(unknown)", "Package")
        }
        guard DependencyParser.isValidPackageID(packageID) else {
            throw IndexParseError.invalidValue("Invalid package identifier: \(packageID)")
        }
        guard let version = fields["version"]?.trimmed, DebVersion.isValid(version) else {
            throw IndexParseError.missingField(packageID, "Version")
        }
        guard let filename = fields["filename"]?.trimmed, !filename.isEmpty else {
            throw IndexParseError.missingField(packageID, "Filename")
        }
        let isJSONIndex = source.indexKind == .sileoLiteJSON || URL(string: source.normalizedURL)?.pathExtension.lowercased() == "json"
        let base: URL = isJSONIndex
            ? URL(string: source.normalizedURL)!.deletingLastPathComponent()
            : URL(string: source.normalizedURL + "/")!
        guard let download = URL(string: filename, relativeTo: base)?.absoluteURL,
              let scheme = download.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            throw IndexParseError.invalidValue("Package \(packageID) has an invalid download URL")
        }
        guard let sha = fields["sha256"]?.trimmed.lowercased(), sha.count == 64,
              sha.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789abcdef").contains($0) }) else {
            throw IndexParseError.missingField(packageID, "SHA256")
        }
        let architecture = fields["architecture"]?.trimmed ?? "iphoneos-arm64"
        let descriptionRaw = fields["description"]?.trimmed ?? ""
        var summary = descriptionRaw
        var details = descriptionRaw
        if let newline = descriptionRaw.firstIndex(of: "\n") {
            summary = String(descriptionRaw[..<newline]).trimmed
            details = String(descriptionRaw[descriptionRaw.index(after: newline)...]).trimmed
        }
        if details.isEmpty { details = summary }
        func resolvedURL(_ raw: String?) -> String? {
            guard let raw = raw?.trimmed, !raw.isEmpty else { return nil }
            if raw.contains("://") { return raw }
            return URL(string: raw, relativeTo: base)?.absoluteURL.absoluteString
        }
        let screenshots = (fields["sileolite-screenshots"] ?? fields["screenshots"] ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " || $0 == "\n" })
            .compactMap { resolvedURL(String($0)) }
        var minIOS = fields["sileolite-minios"]?.trimmed
        let dependencies = DependencyParser.parseRequirements(fields["depends"])
        if minIOS == nil {
            for requirement in dependencies {
                if let firmware = requirement.alternatives.first(where: { $0.name == "firmware" || $0.name == "ios" }),
                   let constraint = firmware.constraints.first(where: { $0.operation == .greaterOrEqual || $0.operation == .greaterThan || $0.operation == .equal }) {
                    minIOS = constraint.version
                }
            }
        }
        let permissions = (fields["sileolite-permissions"] ?? "")
            .split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init).filter { !$0.isEmpty }
        let publishedAt = parseDate(fields["sileolite-updated"] ?? fields["date"])
        let popularity = Int(fields["sileolite-popularity"] ?? "")
        return PackageRecord(
            sourceID: source.id, sourceName: sourceName, sourceURL: source.normalizedURL,
            packageID: packageID,
            name: fields["name"]?.trimmed.nonEmpty ?? fields["sileolite-name"]?.trimmed.nonEmpty ?? packageID,
            version: version, architecture: architecture,
            author: fields["author"]?.trimmed ?? "",
            maintainer: fields["maintainer"]?.trimmed ?? "",
            summary: summary, details: details,
            section: fields["section"]?.trimmed.nonEmpty ?? "Other",
            iconURL: resolvedURL(fields["icon"]),
            depictionURL: resolvedURL(fields["sileodepiction"] ?? fields["depiction"]),
            homepage: fields["homepage"]?.trimmed,
            screenshots: screenshots,
            changelog: fields["sileolite-changelog"]?.trimmed ?? "",
            downloadURL: download.absoluteString,
            size: Int64(fields["size"] ?? "") ?? 0,
            installedSize: Int64(fields["installed-size"] ?? "") ?? 0,
            sha256: sha,
            dependencies: dependencies,
            conflicts: DependencyParser.parseAtoms(fields["conflicts"]),
            provides: DependencyParser.parseAtoms(fields["provides"]),
            replaces: DependencyParser.parseAtoms(fields["replaces"]),
            tags: (fields["tag"] ?? "").split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty },
            minIOS: minIOS?.nonEmpty,
            maxIOS: fields["sileolite-maxios"]?.trimmed.nonEmpty,
            runtimeHint: fields["sileolite-runtime"]?.trimmed.nonEmpty,
            permissionHints: permissions,
            signatureHint: fields["sileolite-signature"]?.trimmed,
            publishedAt: publishedAt,
            popularity: popularity,
            indexedAt: indexedAt
        )
    }

    private static func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmed.nonEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: raw) { return date }
        let rfc = DateFormatter()
        rfc.locale = Locale(identifier: "en_US_POSIX")
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "dd MMM yyyy HH:mm:ss Z", "yyyy-MM-dd"] {
            rfc.dateFormat = format
            if let date = rfc.date(from: raw) { return date }
        }
        return nil
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
