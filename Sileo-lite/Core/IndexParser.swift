import Foundation
import CryptoKit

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

    static func parseJSONIndex(_ data: Data, source: RepositorySource, indexedAt: Date = Date()) throws -> (name: String?, records: [PackageRecord], isTweakFeed: Bool) {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw IndexParseError.malformed("JSON repository root must be an object")
        }
        let rawPackages = object["packages"] as? [[String: Any]]
        let rawTweaks = object["tweaks"] as? [[String: Any]]
        guard rawPackages != nil || rawTweaks != nil else {
            throw IndexParseError.malformed("JSON index needs a packages or tweaks array")
        }
        let name = (object["name"] as? String)?.trimmed.nonEmpty
            ?? (object["repoName"] as? String)?.trimmed.nonEmpty
        let repoAuthor = (object["author"] as? String)?.trimmed ?? ""
        var records: [PackageRecord] = []

        func fields(from entry: [String: Any], fallbackAuthor: String, isTweak: Bool) -> [String: String] {
            var fields: [String: String] = [:]
            for (key, value) in entry {
                let lower = key.lowercased()
                if let string = value as? String {
                    fields[lower] = string
                } else if let number = value as? NSNumber {
                    fields[lower] = number.stringValue
                } else if let list = value as? [String] {
                    fields[lower] = list.joined(separator: lower.contains("screenshot") ? "," : ", ")
                }
            }
            // Accept both Debian names (Package), Sileo-lite natural keys and
            // Cyanide RepoTweaks keys (id/scriptURL/repoName).
            if fields["package"] == nil { fields["package"] = fields["id"] }
            if isTweak {
                let script = fields["scripturl"] ?? fields["script_url"] ?? fields["downloadurl"]
                if fields["filename"] == nil, let script = script?.trimmed.nonEmpty {
                    let ext = URL(string: script)?.pathExtension.lowercased() ?? ""
                    fields["filename"] = script
                    if ext != "deb" && ext != "ldeb" {
                        fields["sileolite-direct-js"] = "1"
                        fields["sileolite-runtime"] = fields["sileolite-runtime"] ?? "javascript"
                    }
                }
                if fields["description"] == nil { fields["description"] = fields["summary"] }
                if fields["author"]?.trimmed.nonEmpty == nil, !fallbackAuthor.isEmpty {
                    fields["author"] = fallbackAuthor
                }
                if fields["section"]?.trimmed.nonEmpty == nil { fields["section"] = "Tweaks" }
                if fields["version"] == nil || !DebVersion.isValid(fields["version"] ?? "") {
                    fields["version"] = "0.0.0"
                }
            }
            if fields["sileolite-runtime"] == nil { fields["sileolite-runtime"] = fields["runtime"] }
            if fields["sileolite-minios"] == nil { fields["sileolite-minios"] = fields["minios"] ?? fields["minimumos"] }
            if fields["sileolite-maxios"] == nil { fields["sileolite-maxios"] = fields["maxios"] ?? fields["maximumos"] }
            return fields
        }

        var hasInlineScripts = false
        if let rawPackages {
            for package in rawPackages {
                var mapped = fields(from: package, fallbackAuthor: "", isTweak: false)
                var inlineScript: String?
                var inlineConfig: [ConfigField]?
                if let script = (package["script"] as? String)?.trimmed.nonEmpty {
                    let lowercase = script.lowercased()
                    let looksLikeURL = lowercase.hasPrefix("https://") || lowercase.hasPrefix("http://")
                    if mapped["filename"] == nil, looksLikeURL || lowercase.hasSuffix(".js") {
                        mapped["filename"] = script
                        mapped["sileolite-direct-js"] = "1"
                        mapped["sileolite-runtime"] = mapped["sileolite-runtime"] ?? "javascript"
                    } else if !looksLikeURL {
                        inlineScript = script
                        hasInlineScripts = true
                        mapped["sileolite-runtime"] = mapped["sileolite-runtime"] ?? "javascript"
                        if mapped["version"]?.trimmed.isEmpty != false || !DebVersion.isValid(mapped["version"] ?? "") {
                            mapped["version"] = "0.0.0"
                        }
                        if mapped["description"] == nil { mapped["description"] = mapped["summary"] }
                        if mapped["author"]?.trimmed.nonEmpty == nil, let repoAuthor = (package["author"] as? String)?.trimmed.nonEmpty {
                            mapped["author"] = repoAuthor
                        }
                        mapped.removeValue(forKey: "script")
                        let parsed = parsePrefs(package["prefs"])
                        if !parsed.isEmpty { inlineConfig = parsed }
                    }
                }
                records.append(try makeRecord(fields: mapped, source: source, sourceName: name ?? source.displayName,
                                              indexedAt: indexedAt, inlineScript: inlineScript,
                                              inlineConfig: inlineConfig))
            }
        }
        if let rawTweaks {
            // Cyanide accepts at most 256 tweaks per repository and skips
            // malformed entries instead of rejecting the whole source.
            var accepted = 0
            for tweak in rawTweaks where accepted < 256 {
                let mapped = fields(from: tweak, fallbackAuthor: repoAuthor, isTweak: true)
                do {
                    let record = try makeRecord(fields: mapped, source: source, sourceName: name ?? source.displayName, indexedAt: indexedAt)
                    records.append(record)
                    accepted += 1
                } catch {
                    continue
                }
            }
            if rawPackages == nil, records.isEmpty {
                throw IndexParseError.malformed("Cyanide tweaks array has no valid HTTPS-backed tweaks")
            }
        }
        return (name, records, rawTweaks != nil || hasInlineScripts)
    }

    static func parsePrefs(_ raw: Any?) -> [ConfigField] {
        guard let list = raw as? [[String: Any]] else { return [] }
        func number(_ value: Any?) -> Double? {
            if let number = value as? NSNumber { return number.doubleValue }
            if let string = value as? String { return Double(string.trimmingCharacters(in: .whitespaces)) }
            return nil
        }
        func string(_ value: Any?) -> String? {
            if let string = value as? String { return string }
            if let number = value as? NSNumber { return number.stringValue }
            return nil
        }
        func boolValue(_ value: String) -> Bool {
            let normalized = value.lowercased().trimmingCharacters(in: .whitespaces)
            return normalized == "true" || normalized == "1" || normalized == "yes" || normalized == "on"
        }
        func numberLiteral(_ value: Double) -> String {
            if value == value.rounded() && abs(value) < 1e15 { return String(format: "%.0f", value) }
            return String(format: "%.12g", value)
        }
        let warning = "WARNING: Parameter metadata comes from the repository JSON prefs, not SileoLite/manifest.json. Review the source before changing values."
        var fields: [ConfigField] = []
        var seen = Set<String>()
        for pref in list {
            guard fields.count < 64 else { break }
            guard let kind = (pref["kind"] as? String)?.trimmed.lowercased() else { continue }
            if kind == "note" || kind == "label" || kind == "header" || kind == "section" { continue }
            guard let key = (pref["key"] as? String)?.trimmed, JSTweakParamsValid.identifier(key),
                  !seen.contains(key) else { continue }
            seen.insert(key)
            let title = (pref["title"] as? String)?.trimmed.nonEmpty ?? key
            let type: ConfigFieldType
            let defaultValue: String
            switch kind {
            case "switch", "toggle":
                type = .toggle
                if let n = number(pref["default"]) {
                    defaultValue = n != 0 ? "true" : "false"
                } else {
                    defaultValue = boolValue(string(pref["default"]) ?? "") ? "true" : "false"
                }
            case "slider", "number":
                type = kind == "slider" ? .slider : .number
                guard let n = number(pref["default"]), n.isFinite else { continue }
                var value = n
                if let min = number(pref["min"]), let max = number(pref["max"]), min < max {
                    value = Swift.min(Swift.max(value, min), max)
                } else if let min = number(pref["min"]) {
                    value = Swift.max(value, min)
                } else if let max = number(pref["max"]) {
                    value = Swift.min(value, max)
                }
                defaultValue = numberLiteral(value)
            case "text":
                type = .text
                defaultValue = string(pref["default"]) ?? ""
            case "color":
                type = .color
                let color = string(pref["default"]) ?? "#FFFFFF"
                defaultValue = PackageVerifier.configFieldValid(ConfigField(key: key, type: .color, defaultValue: color)) ? color : "#FFFFFF"
            default:
                continue
            }
            var minimum = number(pref["min"])
            var maximum = number(pref["max"])
            if type == .slider || type == .number {
                if let lo = minimum, let hi = maximum, lo >= hi { minimum = nil; maximum = nil }
            } else {
                minimum = nil; maximum = nil
            }
            let step = number(pref["step"]).flatMap { $0 > 0 ? $0 : nil }
            fields.append(ConfigField(key: key, title: title, type: type, defaultValue: defaultValue,
                                      minimum: minimum, maximum: maximum, step: step,
                                      options: nil, warning: warning))
        }
        return fields
    }

    static func makeRecord(fields: [String: String], source: RepositorySource, sourceName: String, indexedAt: Date,
                           inlineScript: String? = nil, inlineConfig: [ConfigField]? = nil) throws -> PackageRecord {
        guard let packageID = fields["package"]?.trimmed.lowercased(), !packageID.isEmpty else {
            throw IndexParseError.missingField("(unknown)", "Package")
        }
        guard DependencyParser.isValidPackageID(packageID) else {
            throw IndexParseError.invalidValue("Invalid package identifier: \(packageID)")
        }
        guard let version = fields["version"]?.trimmed, DebVersion.isValid(version) else {
            throw IndexParseError.missingField(packageID, "Version")
        }
        let inline = inlineScript?.trimmed.nonEmpty
        let isDirectJavaScript = fields["sileolite-direct-js"] == "1" || inline != nil
        let isJSONIndex = source.indexKind == .sileoLiteJSON || URL(string: source.normalizedURL)?.pathExtension.lowercased() == "json"
        let base: URL = isJSONIndex
            ? URL(string: source.normalizedURL)!.deletingLastPathComponent()
            : URL(string: source.normalizedURL + "/")!
        let download: URL
        if inline != nil {
            guard let sourceURL = URL(string: source.normalizedURL) else {
                throw IndexParseError.invalidValue("Package \(packageID) has an invalid source URL")
            }
            let scheme = sourceURL.scheme?.lowercased() ?? ""
            let host = sourceURL.host?.lowercased() ?? ""
            let local = host == "localhost" || host == "127.0.0.1" || host == "::1"
            guard scheme == "https" || (scheme == "http" && local) else {
                throw IndexParseError.invalidValue("Inline JavaScript package \(packageID) must come from an HTTPS index")
            }
            download = URL(string: source.normalizedURL + "#inline-\(packageID)") ?? sourceURL
        } else {
            guard let filename = fields["filename"]?.trimmed, !filename.isEmpty else {
                throw IndexParseError.missingField(packageID, "Filename")
            }
            guard let resolved = URL(string: filename, relativeTo: base)?.absoluteURL,
                  let scheme = resolved.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
                throw IndexParseError.invalidValue("Package \(packageID) has an invalid download URL")
            }
            download = resolved
        }
        let scheme = download.scheme?.lowercased() ?? ""
        if isDirectJavaScript && inline == nil {
            let host = download.host?.lowercased() ?? ""
            let local = host == "localhost" || host == "127.0.0.1" || host == "::1"
            guard scheme == "https" || (scheme == "http" && local) else {
                throw IndexParseError.invalidValue("Cyanide tweak \(packageID) scriptURL must use HTTPS")
            }
        }
        let rawSha = fields["sha256"]?.trimmed.lowercased() ?? ""
        let sha: String
        if let inline {
            guard inline.utf8.count > 0, inline.utf8.count <= PackageVerifier.maximumCyanideScriptBytes else {
                throw IndexParseError.invalidValue("Inline JavaScript package \(packageID) exceeds 512 KiB")
            }
            sha = SHA256.hash(data: Data(inline.utf8)).map { String(format: "%02x", $0) }.joined()
        } else if rawSha.isEmpty && isDirectJavaScript {
            // The Cyanide RepoTweaks feed has no per-script hash. The digest
            // is computed when the script is downloaded and shown as a warning.
            sha = ""
        } else if rawSha.count == 64, rawSha.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789abcdef").contains($0) }) {
            sha = rawSha
        } else {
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
            size: inline.map { Int64($0.utf8.count) } ?? Int64(fields["size"] ?? "") ?? 0,
            installedSize: Int64(fields["installed-size"] ?? "") ?? 0,
            sha256: sha,
            dependencies: dependencies,
            conflicts: DependencyParser.parseAtoms(fields["conflicts"]),
            provides: DependencyParser.parseAtoms(fields["provides"]),
            replaces: DependencyParser.parseAtoms(fields["replaces"]),
            tags: (fields["tag"] ?? "").split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty },
            minIOS: minIOS?.nonEmpty,
            maxIOS: fields["sileolite-maxios"]?.trimmed.nonEmpty,
            runtimeHint: fields["sileolite-runtime"]?.trimmed.nonEmpty ?? (isDirectJavaScript ? "javascript" : nil),
            permissionHints: permissions,
            signatureHint: fields["sileolite-signature"]?.trimmed,
            publishedAt: publishedAt,
            popularity: popularity,
            indexedAt: indexedAt,
            inlineScript: inline,
            inlineConfig: inlineConfig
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
