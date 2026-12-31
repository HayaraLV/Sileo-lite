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

    static func sourceTrust(_ source: RepositorySource) -> (TrustLevel, String) {
        if source.id == LocalDebPackage.sourceID {
            return (.unknown, "User-selected local .deb; no repository signature or remote index pin applies")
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
        let isLocalImport = source.id == LocalDebPackage.sourceID
        let expectedHash = artifact.sha256.lowercased()
        let actualHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let hashOK = actualHash == expectedHash
        let hashStatus: VerificationCheck.Status = hashOK ? (isLocalImport ? .warning : .passed) : .failed
        let hashDetail: String
        if hashOK {
            hashDetail = isLocalImport
                ? "Computed SHA-256 for the local file; no independent publisher digest is available"
                : "Archive digest matches the repository index"
        } else if isLocalImport {
            hashDetail = "Local file digest no longer matches the inspected record (\(expectedHash.prefix(16))… vs \(actualHash.prefix(16))…)"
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

            guard let manifestEntry = archive.dataEntries.first(where: { $0.isFile && $0.path == "SileoLite/manifest.json" }) else {
                throw ArchiveError.corrupt("SileoLite/manifest.json is missing from data.tar")
            }
            guard manifestEntry.data.count <= maximumManifestBytes else { throw ArchiveError.limitExceeded("manifest is larger than 64 KiB") }
            guard let decoded = try? JSONDecoder().decode(TweakManifest.self, from: manifestEntry.data) else {
                throw ArchiveError.corrupt("SileoLite/manifest.json is not valid manifest JSON")
            }
            manifest = decoded
            add("manifest", "Manifest", .passed, "Schema \(decoded.schemaVersion), \(decoded.runtime.title) runtime")
            add("manifest.id", "Package identifier", decoded.id == artifact.packageID ? .passed : .failed,
                decoded.id == artifact.packageID ? "Manifest id matches the package record" : "Manifest id \(decoded.id) differs from the package record (\(artifact.packageID))")
            add("manifest.version", "Manifest version", decoded.version == artifact.version ? .passed : .failed,
                decoded.version == artifact.version ? "Manifest version matches the package record" : "Manifest version \(decoded.version) differs from the package record (\(artifact.version))")
            let schemaOK = decoded.schemaVersion == 1 && DependencyParser.isValidPackageID(decoded.id)
            add("manifest.schema", "Manifest schema", schemaOK ? .passed : .failed, schemaOK ? "Supported schema and identifier syntax" : "Unsupported schema or invalid identifier")
            let installOK = decoded.runtime.canInstall
            add("runtime", "Runtime availability", installOK ? .passed : .failed, decoded.runtime.installSupport)
            if decoded.config.count > 64 {
                add("config", "Configuration schema", .failed, "More than 64 configuration fields")
            } else {
                let keys = Set(decoded.config.map(\.key))
                let valid = keys.count == decoded.config.count && decoded.config.allSatisfy { configFieldValid($0) }
                add("config", "Configuration schema", valid ? .passed : .failed, valid ? "\(decoded.config.count) configuration field(s) validated" : "Invalid or duplicate configuration field")
            }

            if decoded.runtime == .javascript {
                if let entry = decoded.entryPoint, let scriptEntry = archive.dataEntries.first(where: { $0.isFile && $0.path == entry }),
                   scriptEntry.path.hasPrefix("SileoLite/"), entry.hasSuffix(".js"), scriptEntry.data.count <= maximumScriptBytes,
                   String(data: scriptEntry.data, encoding: .utf8) != nil {
                    add("entrypoint", "JavaScript entry point", .passed, "\(entry) (\(scriptEntry.data.count) bytes, UTF-8)")
                } else {
                    add("entrypoint", "JavaScript entry point", .failed, "Entry point must be a UTF-8 .js file under SileoLite/ no larger than 2 MiB")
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
            signatureText = "No repository signature is available for a local .deb. The SHA-256 identifies the chosen bytes but does not verify the developer's identity."
        } else if source.lastSignatureVerified {
            signatureText = "Repository index Ed25519 signature verified; this package's SHA-256 matches that signed index"
        } else {
            signatureText = "No verified repository signature. \(artifact.signatureHint.map { "Index hint: \($0)" } ?? "Package integrity relies on transport and index pinning.")"
        }
        add("signature", "Signature", source.lastSignatureVerified ? .passed : .warning, signatureText)

        let failed = checks.contains { $0.status == .failed }
        let result: TrustLevel = failed ? .blocked : sourceTrust.0
        let script = manifestValue.runtime == .javascript
            ? manifestValue.entryPoint.flatMap { path in parsed?.dataEntries.first(where: { $0.path == path })?.data }.flatMap { String(data: $0, encoding: .utf8) } : nil
        let report = PackageVerificationReport(
            packageID: artifact.packageID, version: artifact.version, sha256: actualHash,
            archiveSize: Int64(data.count), manifest: manifestValue, checks: checks, result: result,
            signatureSummary: signatureText,
            sourceSummary: "\(source.displayName) — \(source.normalizedURL) — \(sourceTrust.1)",
            manifestPath: manifest == nil ? nil : "SileoLite/manifest.json")
        return VerifiedArchive(report: report, manifest: manifestValue, entries: parsed?.dataEntries ?? [], script: script)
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
