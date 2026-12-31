import Foundation
import CryptoKit

struct VerifiedArchive: Sendable {
    let report: PackageVerificationReport
    let manifest: TweakManifest
    let entries: [TarEntry]
    let script: String?
}

/// Structural, cryptographic, and manifest verification performed before any
/// file is moved into the installed set. The verifier never executes code.
enum PackageVerifier {
    static let maximumManifestBytes = 64 * 1024
    static let maximumScriptBytes = 2 * 1024 * 1024
    static let maximumCyanideScriptBytes = 512 * 1024

    static func sourceTrust(_ source: RepositorySource) -> (TrustLevel, String) {
        if LocalImportSource.isLocal(source.id) {
            let kind = source.id == LocalJSPackage.sourceID ? "local .js file" : "local .deb"
            return (.unknown, "User-selected \(kind); no repository signature or remote index pin applies")
        }
        if source.lastSignatureVerified {
            return (.verified, "Ed25519 signature over the remote index verified with the pinned public key")
        }
        if source.isHTTPS, let pin = source.pinnedIndexDigest, !pin.isEmpty, !source.indexChangedSincePin {
            return (.trusted, "HTTPS source pinned to index SHA-256 \(pin.prefix(16))…; origin is not cryptographically signed")
        }
        if source.isHTTPS, let pin = source.pinnedIndexDigest, !pin.isEmpty, source.indexChangedSincePin {
            return (.unknown, "The HTTPS index digest changed after its first pin and could not be signed; review the source")
        }
        if source.isLocalhost {
            return (.unknown, "Local test repository over HTTP; no transport identity or repository signature")
        }
        return (.unknown, "No verified repository identity")
    }

    static func verify(artifact: PackageRecord, data: Data, source: RepositorySource, snapshot: DeviceSnapshot) throws -> VerifiedArchive {
        var checks: [VerificationCheck] = []
        func add(_ id: String, _ title: String, _ status: VerificationCheck.Status, _ detail: String) {
            checks.append(VerificationCheck(id: id, title: title, status: status, detail: detail))
        }
        let isLocalImport = LocalImportSource.isLocal(source.id)
        let isLocalJavaScript = source.id == LocalJSPackage.sourceID
        let isDirectJavaScript = artifact.isDirectJavaScript
        let isInlineJavaScript = artifact.inlineScript != nil
        if isLocalJavaScript || isDirectJavaScript || isInlineJavaScript {
            throw ArchiveError.corrupt("Standalone JavaScript tweaks are not supported in Sileo-lite. Install a .deb package instead.")
        }
        let expectedHash = artifact.sha256.lowercased()
        let actualHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let hasPublishedHash = !expectedHash.isEmpty
        let hashOK = hasPublishedHash ? actualHash == expectedHash : isDirectJavaScript
        let hashStatus: VerificationCheck.Status = hashOK ? ((isLocalImport || isInlineJavaScript || (isDirectJavaScript && !hasPublishedHash)) ? .warning : .passed) : .failed
        let hashDetail: String
        if hashOK {
            if isLocalImport {
                hashDetail = "Computed SHA-256 for the local file; no independent publisher digest is available"
            } else if isInlineJavaScript {
                hashDetail = "Computed SHA-256 for the inline JSON script; the script is covered by the source index digest, not a separate package hash"
            } else if isDirectJavaScript && !hasPublishedHash {
                hashDetail = "Computed SHA-256 for the HTTPS script; the Cyanide feed does not publish a per-script digest"
            } else {
                hashDetail = isDirectJavaScript ? "Script digest matches the repository JSON" : "Archive digest matches the repository index"
            }
        } else if isLocalImport {
            hashDetail = "Local file digest no longer matches the inspected record (\(expectedHash.prefix(16))… vs \(actualHash.prefix(16))…)"
        } else if isDirectJavaScript {
            hashDetail = "Repository JSON \(expectedHash.prefix(16))… does not match script \(actualHash.prefix(16))…"
        } else {
            hashDetail = "Index \(expectedHash.prefix(16))… does not match archive \(actualHash.prefix(16))…"
        }
        add("sha256", "SHA-256 integrity", hashStatus, hashDetail)
        guard hashOK else {
            return VerifiedArchive(report: PackageVerificationReport(
                packageID: artifact.packageID, version: artifact.version, sha256: actualHash,
                archiveSize: Int64(data.count), manifest: nil, checks: checks, result: .blocked,
                signatureSummary: source.lastSignatureVerified ? "Valid repository signature; package checksum failed" : "No valid package checksum",
                sourceSummary: artifact.sourceURL, manifestPath: nil), manifest: TweakManifest(id: "", name: "", version: "", author: "", summary: "", runtime: .unknown), entries: [], script: nil)
        }

        var manifest: TweakManifest?
        var parsed: DebArchive?
        var manifestPath: String?
        var directScript: String?
        var directEntries: [TarEntry]?

        if artifact.isDirectJavaScript {
            if data.count <= maximumCyanideScriptBytes, let script = String(data: data, encoding: .utf8), !script.isEmpty {
                let synthesized = Self.javascriptManifest(
                    script: script, packageID: artifact.packageID, name: artifact.name,
                    version: artifact.version, author: artifact.author, summary: artifact.summary,
                    minIOS: artifact.minIOS, inlineFields: artifact.inlineConfig,
                    entryPoint: "SileoLite/main.js"
                )
                manifest = synthesized
                directScript = script
                directEntries = [TarEntry(path: "SileoLite/main.js", kind: .file, mode: 0o644, data: data)]
                add("archive", "Archive integrity", .passed,
                    isLocalImport ? "Local JavaScript file verified as UTF-8" : "Cyanide-compatible direct JavaScript tweak")
                add("structure", "Archive structure", .skipped, "No .deb container; the script is stored as SileoLite/main.js")
                add("control", "Control metadata", .warning,
                    isLocalImport ? "No Debian control file; metadata comes from the local filename" : "No Debian control file; metadata comes from the JSON source")
                add("manifest", "Manifest", .warning,
                    isLocalImport ? "Synthesized from the local filename and JavaScript @param declarations" : "Synthesized from package metadata and JavaScript @param declarations")
                add("manifest.id", "Package identifier", .passed, "Manifest id matches the package record")
                add("manifest.version", "Manifest version", .passed, "Manifest version matches the package record")
                add("manifest.schema", "Manifest schema", .passed, "Synthesized schema and valid identifier syntax")
                add("runtime", "Runtime availability", .passed, synthesized.runtime.installSupport)
                let keys = Set(synthesized.config.map(\.key))
                let valid = keys.count == synthesized.config.count && synthesized.config.allSatisfy { configFieldValid($0) }
                let configSource = artifact.inlineConfig?.isEmpty == false ? "JSON prefs" : "@param comments"
                add("config", "Configuration schema", valid ? .passed : .failed, valid ? "\(synthesized.config.count) configuration field(s) parsed with WARNING from \(configSource)" : "Invalid or duplicate configuration field")
                add("entrypoint", "JavaScript entry point", .passed, "SileoLite/main.js (\(data.count) bytes, UTF-8)")
                add("executables", "Executable components", .passed, "JavaScript-only package; no native binaries detected")
            } else {
                add("archive", "Archive integrity", .failed, "Direct JavaScript tweak is empty, not UTF-8, or larger than 512 KiB")
            }
        } else {
            do {
                let archive = try DebArchive.read(data)
                parsed = archive
                add("archive", "Archive integrity", .passed, "ar container, control.tar, and data.tar parsed successfully")
                add("structure", "Archive structure", .passed,
                    "\(archive.dataEntries.count) payload entries; links, devices, duplicate and traversal paths rejected")

                // Control metadata must agree with the index.
                let controlID = archive.controlFields["package"]?.lowercased()
                let controlVersion = archive.controlFields["version"]
                if (controlID == nil || controlID == artifact.packageID) && (controlVersion == nil || controlVersion == artifact.version) {
                    let completion = isLocalImport ? "local package record" : "repository index"
                    add("control", "Control metadata", controlID == nil || controlVersion == nil ? .warning : .passed,
                        controlID == nil || controlVersion == nil ? "Control metadata is incomplete; package record metadata was used" : "Package and Version match the \(completion)")
                } else {
                    let sourceDescription = isLocalImport ? "local package record" : "index"
                    add("control", "Control metadata", .failed,
                        "Control file (\(controlID ?? "missing") \(controlVersion ?? "")) does not match \(sourceDescription) (\(artifact.packageID) \(artifact.version))")
                }

                let manifestEntry = archive.dataEntries.first(where: { $0.isFile && $0.path == "SileoLite/manifest.json" })
                let isOrdinaryDeb = manifestEntry == nil
                let decoded: TweakManifest
                if let manifestEntry {
                    guard manifestEntry.data.count <= maximumManifestBytes else { throw ArchiveError.limitExceeded("manifest is larger than 64 KiB") }
                    guard let explicit = try? JSONDecoder().decode(TweakManifest.self, from: manifestEntry.data) else {
                        throw ArchiveError.corrupt("SileoLite/manifest.json is not valid manifest JSON")
                    }
                    decoded = explicit
                    manifestPath = "SileoLite/manifest.json"
                    add("manifest", "Manifest", .passed, "Schema \(decoded.schemaVersion), \(decoded.runtime.title) runtime")
                } else {
                    decoded = Self.ordinaryDebManifest(archive, packageID: artifact.packageID, name: artifact.name,
                                                       version: artifact.version, author: artifact.author,
                                                       summary: artifact.summary, minIOS: artifact.minIOS)
                    add("manifest", "Manifest", .warning, "SileoLite/manifest.json is absent; ordinary .deb metadata inferred from control and payload (\(decoded.runtime.title) runtime)")
                }
                manifest = decoded
                add("manifest.id", "Package identifier", decoded.id == artifact.packageID ? .passed : .failed,
                    decoded.id == artifact.packageID ? "Manifest id matches the package record" : "Manifest id \(decoded.id) differs from the package record (\(artifact.packageID))")
                add("manifest.version", "Manifest version", decoded.version == artifact.version ? .passed : .failed,
                    decoded.version == artifact.version ? "Manifest version matches the package record" : "Manifest version \(decoded.version) differs from the package record (\(artifact.version))")
                let schemaOK = (decoded.schemaVersion == 1 || decoded.schemaVersion == 2) && DependencyParser.isValidPackageID(decoded.id)
                add("manifest.schema", "Manifest schema", schemaOK ? .passed : .failed,
                    schemaOK ? "Supported schema \(decoded.schemaVersion) and identifier syntax" : "Unsupported schema or invalid identifier")
                if decoded.schemaVersion == 2 {
                    let typeOK = decoded.nativeType != nil
                    add("manifest.v2.type", "Native package type", typeOK ? .passed : .failed,
                        typeOK ? "Declared type: \(decoded.nativeType?.title ?? "")" : "Schema 2 requires a supported type: plist_patch, vfs_replace, kernel_offset or ipa_inject")
                    let boundsOK = decoded.minIOS?.isEmpty == false && decoded.maxIOS?.isEmpty == false && !decoded.supportedChips.isEmpty
                    add("manifest.v2.bounds", "Compatibility bounds", boundsOK ? .passed : .warning,
                        boundsOK ? "min_ios, max_ios and supported_chips are declared" : "Schema 2 should declare min_ios, max_ios and supported_chips")
                    let payloadEntries = archive.dataEntries.filter { $0.isFile && $0.path != "SileoLite/manifest.json" }
                    let payload = Dictionary(uniqueKeysWithValues: payloadEntries.map { ($0.path, $0.data) })
                    var problems: [String] = []
                    for (path, expected) in decoded.fileHashes {
                        guard let data = payload[path] else {
                            problems.append("\(path): missing")
                            continue
                        }
                        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                        if actual.lowercased() != expected.lowercased() { problems.append("\(path): hash mismatch") }
                    }
                    for path in payload.keys where decoded.fileHashes[path] == nil {
                        problems.append("\(path): unlisted")
                    }
                    let filesOK = !decoded.fileHashes.isEmpty && problems.isEmpty
                    add("manifest.v2.files", "Package file hashes", filesOK ? .passed : .failed,
                        filesOK ? "\(decoded.fileHashes.count) payload file(s) match sha256" : (problems.isEmpty ? "files sha256 map is required for schema 2" : problems.prefix(4).joined(separator: "; ")))
                }
                let installOK = decoded.runtime.canInstall
                add("runtime", "Runtime availability", installOK ? .passed : .failed, decoded.runtime.installSupport)
                if decoded.config.count > 64 {
                    add("config", "Configuration schema", .failed, "More than 64 configuration fields")
                } else {
                    let keys = Set(decoded.config.map(\.key))
                    let valid = keys.count == decoded.config.count && decoded.config.allSatisfy { configFieldValid($0) }
                    let suffix = isOrdinaryDeb && !decoded.config.isEmpty ? " (parsed from @param comments with WARNING)" : ""
                    add("config", "Configuration schema", valid ? .passed : .failed, valid ? "\(decoded.config.count) configuration field(s) validated\(suffix)" : "Invalid or duplicate configuration field")
                }

                if decoded.runtime == .javascript {
                    if let entry = decoded.entryPoint, let scriptEntry = archive.dataEntries.first(where: { $0.isFile && $0.path == entry }),
                       isOrdinaryDeb || scriptEntry.path.hasPrefix("SileoLite/"), entry.hasSuffix(".js"), scriptEntry.data.count <= maximumScriptBytes,
                       String(data: scriptEntry.data, encoding: .utf8) != nil {
                        add("entrypoint", "JavaScript entry point", .passed, "\(entry) (\(scriptEntry.data.count) bytes, UTF-8)")
                    } else {
                        add("entrypoint", "JavaScript entry point", .failed, isOrdinaryDeb ? "Entry point must be a UTF-8 .js file in data.tar no larger than 2 MiB" : "Entry point must be a UTF-8 .js file under SileoLite/ no larger than 2 MiB")
                    }
                } else {
                    add("entrypoint", "JavaScript entry point", .skipped, "Not applicable to \(decoded.runtime.title)")
                }

                // Hidden executable components are never legitimate in the
                // JavaScript/resource/config packages this runtime installs.
                let executableFindings = executableFindings(in: archive.dataEntries)
                if executableFindings.isEmpty {
                    add("executables", "Executable components", .passed, "No Mach-O/fat binaries, shared libraries, or shebang launchers detected")
                } else {
                    let onlyExpectedScript = executableFindings.allSatisfy { $0.hasPrefix("script:") }
                    add("executables", "Executable components", onlyExpectedScript ? .warning : .failed,
                        executableFindings.joined(separator: "; "))
                }
            } catch {
                add("archive", "Archive integrity", .failed, error.localizedDescription)
            }
        }

        let manifestValue = manifest ?? TweakManifest(id: "", name: "", version: "", author: "", summary: "", runtime: .unknown)
        if manifest != nil {
            add("identity", "ID and version constraints", manifestValue.id == artifact.packageID && manifestValue.version == artifact.version ? .passed : .failed,
                manifestValue.id == artifact.packageID && manifestValue.version == artifact.version ? "ID and version are internally consistent" : "ID or version mismatch")
            let dependencyText = artifact.dependencies.isEmpty ? "No declared dependencies" : artifact.dependencies.map(\.display).joined(separator: "; ")
            add("dependencies", "Dependency metadata", .passed, dependencyText)
            let minimum = manifestValue.minIOS ?? artifact.minIOS
            let osResult = PackageRuntimeSupport.osCompatible(minimum: minimum, maximum: artifact.maxIOS, snapshot: snapshot)
            add("ios", "Minimum iOS version", osResult.0 ? .passed : .failed, osResult.1)
            let architectureResult = PackageRuntimeSupport.architectureCompatible(packageArchitecture: artifact.architecture, manifest: manifestValue, snapshot: snapshot)
            add("architecture", "Architecture", architectureResult.0 ? .passed : .failed, architectureResult.1)
        }

        let sourceTrust = sourceTrust(source)
        add("source", "Source trust", sourceTrust.0 == .verified ? .passed : (sourceTrust.0 == .trusted ? .passed : .warning), sourceTrust.1)
        let signatureText: String
        if isLocalImport {
            let kind = isLocalJavaScript ? "local .js file" : "local .deb"
            signatureText = "No repository signature is available for a \(kind). The SHA-256 identifies the chosen bytes but does not verify the developer's identity."
        } else if source.lastSignatureVerified {
            signatureText = "Repository index Ed25519 signature verified; this package's SHA-256 matches that signed index"
        } else {
            signatureText = "No verified repository signature. \(artifact.signatureHint.map { "Index hint: \($0)" } ?? "Package integrity relies on transport and index pinning.")"
        }
        add("signature", "Signature", source.lastSignatureVerified ? .passed : .warning, signatureText)

        let failed = checks.contains { $0.status == .failed }
        let result: TrustLevel = failed ? .blocked : sourceTrust.0
        let script = directScript ?? (manifestValue.runtime == .javascript
            ? manifestValue.entryPoint.flatMap { path in parsed?.dataEntries.first(where: { $0.path == path })?.data }.flatMap { String(data: $0, encoding: .utf8) } : nil)
        let report = PackageVerificationReport(
            packageID: artifact.packageID, version: artifact.version, sha256: actualHash,
            archiveSize: Int64(data.count), manifest: manifestValue, checks: checks, result: result,
            signatureSummary: signatureText,
            sourceSummary: "\(source.displayName) — \(source.normalizedURL) — \(sourceTrust.1)",
            manifestPath: manifestPath)
        return VerifiedArchive(report: report, manifest: manifestValue, entries: directEntries ?? parsed?.dataEntries ?? [], script: script)
    }

    static let parsedParamWarning = "WARNING: This parameter was parsed from a Cyanide-style // @param comment in the JavaScript. Values are injected as JavaScript variables; review the script before changing them."

    static func configFields(fromJavaScript script: String) -> [ConfigField] {
        var fields: [ConfigField] = []
        var seen = Set<String>()
        for param in JSTweakParams.parse(script) where seen.insert(param.name).inserted {
            let title = String(param.label.prefix(80))
            switch param.type {
            case .toggle:
                fields.append(ConfigField(key: param.name, title: title, type: .toggle,
                                          defaultValue: JSTweakParams.boolValue(param.defaultValue) ? "true" : "false",
                                          warning: parsedParamWarning))
            case .text:
                var value = param.defaultValue
                while value.utf8.count > 1024, !value.isEmpty { value.removeLast() }
                fields.append(ConfigField(key: param.name, title: title, type: .text,
                                          defaultValue: value, warning: parsedParamWarning))
            case .color:
                let raw = param.defaultValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let validHex = (raw.count == 7 || raw.count == 9) && raw.hasPrefix("#") && raw.dropFirst().allSatisfy { $0.isHexDigit }
                fields.append(ConfigField(key: param.name, title: title, type: .color,
                                          defaultValue: validHex ? raw : "#000000", warning: parsedParamWarning))
            case .slider:
                var minimum = param.rangeMin
                var maximum = param.rangeMax
                if minimum == nil || maximum == nil || minimum! >= maximum! || !minimum!.isFinite || !maximum!.isFinite {
                    minimum = 0; maximum = 100
                }
                let lo = minimum!, hi = maximum!
                var value = Double(param.defaultValue) ?? lo
                if !value.isFinite { value = lo }
                value = min(max(value, lo), hi)
                fields.append(ConfigField(key: param.name, title: title, type: .slider,
                                          defaultValue: jsNumber(value), minimum: lo, maximum: hi,
                                          warning: parsedParamWarning))
            case .number:
                var value = Double(param.defaultValue) ?? 0
                if !value.isFinite { value = 0 }
                var minimum = param.rangeMin
                var maximum = param.rangeMax
                if minimum == nil || maximum == nil || minimum! >= maximum! || !minimum!.isFinite || !maximum!.isFinite {
                    minimum = nil; maximum = nil
                } else {
                    value = min(max(value, minimum!), maximum!)
                }
                fields.append(ConfigField(key: param.name, title: title, type: .number,
                                          defaultValue: jsNumber(value), minimum: minimum, maximum: maximum,
                                          warning: parsedParamWarning))
            }
        }
        return fields
    }

    private static func jsNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1e15 { return String(format: "%.0f", value) }
        return String(format: "%.12g", value)
    }

    static func javascriptManifest(script: String, packageID: String, name: String, version: String,
                                   author: String, summary: String, minIOS: String?,
                                   inlineFields: [ConfigField]? = nil,
                                   entryPoint: String?) -> TweakManifest {
        let fields: [ConfigField]
        if let inlineFields, !inlineFields.isEmpty {
            fields = inlineFields
        } else {
            fields = configFields(fromJavaScript: script)
        }
        return TweakManifest(schemaVersion: 1, id: packageID, name: name, version: version,
                             author: author, summary: summary, runtime: .javascript,
                             activation: .persistent, background: .restore,
                             entryPoint: entryPoint, minIOS: minIOS,
                             architectures: ["iphoneos-arm64", "all"],
                             permissions: ["remote-call", "configuration"],
                             config: fields)
    }

    static func ordinaryDebManifest(_ archive: DebArchive, packageID: String, name: String,
                                    version: String, author: String, summary: String,
                                    minIOS: String?) -> TweakManifest {
        let scripts = archive.dataEntries.filter { entry in
            entry.isFile && entry.path.lowercased().hasSuffix(".js") &&
                entry.data.count <= maximumScriptBytes && String(data: entry.data, encoding: .utf8) != nil
        }.sorted { lhs, rhs in
            let lp = lhs.path.hasPrefix("SileoLite/"), rp = rhs.path.hasPrefix("SileoLite/")
            if lp != rp { return lp }
            if lhs.path.count != rhs.path.count { return lhs.path.count < rhs.path.count }
            return lhs.path < rhs.path
        }
        if let first = scripts.first, let script = String(data: first.data, encoding: .utf8) {
            return javascriptManifest(script: script, packageID: packageID, name: name,
                                      version: version, author: author, summary: summary,
                                      minIOS: minIOS, entryPoint: first.path)
        }
        return TweakManifest(schemaVersion: 1, id: packageID, name: name, version: version,
                             author: author, summary: summary, runtime: .resourceOnly,
                             activation: .persistent, background: .restore,
                             entryPoint: nil, minIOS: minIOS,
                             architectures: ["iphoneos-arm64", "all"],
                             permissions: [], config: [])
    }

    static func configFieldValid(_ field: ConfigField) -> Bool {
        guard JSTweakParamsValid.identifier(field.key) else { return false }
        guard field.title.count <= 80 else { return false }
        switch field.type {
        case .toggle:
            return ["true", "false"].contains(field.defaultValue.lowercased())
        case .number, .slider:
            guard let value = Double(field.defaultValue), value.isFinite else { return false }
            if let minimum = field.minimum, value < minimum { return false }
            if let maximum = field.maximum, value > maximum { return false }
            if let minimum = field.minimum, let maximum = field.maximum, minimum >= maximum { return false }
            return true
        case .color:
            let value = field.defaultValue
            guard value.hasPrefix("#"), value.count == 7 || value.count == 9 else { return false }
            return value.dropFirst().allSatisfy { $0.isHexDigit }
        case .picker:
            return field.options?.isEmpty == false && field.options?.contains(field.defaultValue) == true
        case .image:
            if field.defaultValue.isEmpty { return true }
            return SileoImageStorage.isValidStoredPath(field.defaultValue)
        case .text:
            return field.defaultValue.utf8.count <= 1024
        }
    }

    static func executableFindings(in entries: [TarEntry]) -> [String] {
        var findings: [String] = []
        for entry in entries where entry.isFile {
            let ext = (entry.path as NSString).pathExtension.lowercased()
            if entry.hasShebang && ext != "js" {
                findings.append("script:\(entry.path)")
                continue
            }
            if ext == "dylib" || ext == "so" || ext == "a" || ext == "o" {
                findings.append("library:\(entry.path)")
                continue
            }
            let prefix = Array(entry.data.prefix(4))
            if prefix.count >= 4 {
                let magic = prefix[0...3]
                let machO = magic == [0xfe, 0xed, 0xfa, 0xce] || magic == [0xce, 0xfa, 0xed, 0xfe]
                    || magic == [0xfe, 0xed, 0xfa, 0xcf] || magic == [0xcf, 0xfa, 0xed, 0xfe]
                let fat = magic == [0xca, 0xfe, 0xba, 0xbe] || magic == [0xbe, 0xba, 0xfe, 0xca]
                if machO || fat { findings.append("Mach-O:\(entry.path)") }
            }
            if entry.data.prefix(8) == Data("!<arch>\n".utf8) {
                findings.append("static archive:\(entry.path)")
            }
            if entry.isExecutable && ext != "js" {
                findings.append("exec-bit:\(entry.path)")
            }
        }
        return findings
    }

    static func combinedTrust(verification: PackageVerificationReport, security: SecurityReport) -> TrustLevel {
        var value = verification.result
        if !security.blockingFindings.isEmpty { return .blocked }
        if !security.highFindings.isEmpty { value = TrustLevel.leastTrusted([value, .suspicious]) }
        if security.confidence == .unknown || security.staticStatus != "Complete" { value = TrustLevel.leastTrusted([value, .unknown]) }
        return value
    }
}

/// Identifier rules kept separate so offline verification remains available in
/// the simulator target, where the device-only JSTweakParams file is excluded.
enum JSTweakParamsValid {
    static func identifier(_ value: String) -> Bool {
        guard let first = value.unicodeScalars.first else { return false }
        guard CharacterSet.letters.contains(first) || first == "_" || first == "$" else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$")
        return value.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}
