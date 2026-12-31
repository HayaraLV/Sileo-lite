import Foundation
import CryptoKit

/// Builds an inspectable package record for a `.deb` supplied by the user.
/// The bytes never touch a repository: verification, security analysis and the
/// install transaction use the same pipeline as repository packages.
enum LocalDebPackage {
    static let sourceID = UUID(uuidString: "5E1C0A11-7D3B-4F5B-9A1D-0C0FFEE00001")!
    static let importBaseURL = "local://SileoLite/Imports"
    static let source = RepositorySource(
        id: sourceID, url: importBaseURL, name: "Local .deb",
        indexKind: .sileoLiteJSON, enabled: true
    )

    static func makeRecord(from data: Data) throws -> PackageRecord {
        guard !data.isEmpty else { throw ArchiveError.corrupt("empty .deb file") }
        guard data.count <= PackageManager.maximumArtifactBytes else { throw PackageManagerError.responseTooLarge }
        let archive = try DebArchive.read(data)
        let control = archive.controlFields
        guard let packageID = control["package"]?.trimmed.lowercased(),
              DependencyParser.isValidPackageID(packageID) else {
            throw IndexParseError.missingField("(local .deb)", "Package")
        }
        guard let version = control["version"]?.trimmed, DebVersion.isValid(version) else {
            throw IndexParseError.missingField(packageID, "Version")
        }
        let descriptionRaw = control["description"]?.trimmed ?? ""
        var summary = descriptionRaw
        var details = descriptionRaw
        if let newline = descriptionRaw.firstIndex(of: "\n") {
            summary = String(descriptionRaw[..<newline]).trimmed
            details = String(descriptionRaw[descriptionRaw.index(after: newline)...]).trimmed
        }
        if details.isEmpty { details = summary }
        let manifest: TweakManifest
        if let manifestEntry = archive.dataEntries.first(where: { $0.isFile && $0.path == "SileoLite/manifest.json" }) {
            guard manifestEntry.data.count <= PackageVerifier.maximumManifestBytes,
                  let decoded = try? JSONDecoder().decode(TweakManifest.self, from: manifestEntry.data) else {
                throw ArchiveError.corrupt("SileoLite/manifest.json is not a valid manifest")
            }
            manifest = decoded
        } else {
            // Ordinary Cyanide-style .deb without a Sileo-lite manifest:
            // derive metadata from control and the JavaScript payload.
            let name = control["name"]?.trimmed.nonEmpty ?? packageID
            let author = control["author"]?.trimmed.nonEmpty ?? control["maintainer"]?.trimmed.nonEmpty ?? ""
            manifest = PackageVerifier.ordinaryDebManifest(
                archive, packageID: packageID, name: name, version: version,
                author: author, summary: summary,
                minIOS: control["sileolite-minios"]?.trimmed.nonEmpty
            )
        }
        let dependencyText = [control["pre-depends"], control["depends"]]
            .compactMap { $0?.trimmed.nonEmpty }.joined(separator: ", ")
        let dependencies = DependencyParser.parseRequirements(dependencyText)
        var minimum = manifest.minIOS?.trimmed.nonEmpty ?? control["sileolite-minios"]?.trimmed.nonEmpty
        if minimum == nil {
            for requirement in dependencies {
                if let firmware = requirement.alternatives.first(where: { $0.name == "firmware" || $0.name == "ios" }),
                   let constraint = firmware.constraints.first(where: {
                       $0.operation == .greaterOrEqual || $0.operation == .greaterThan || $0.operation == .equal
                   }) {
                    minimum = constraint.version
                    break
                }
            }
        }
        let author = control["author"]?.trimmed.nonEmpty ?? manifest.author
        let archiveHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return PackageRecord(
            sourceID: sourceID, sourceName: source.displayName, sourceURL: source.normalizedURL,
            packageID: packageID,
            name: control["name"]?.trimmed.nonEmpty ?? manifest.name,
            version: version,
            architecture: control["architecture"]?.trimmed.nonEmpty ?? "iphoneos-arm64",
            author: author,
            maintainer: control["maintainer"]?.trimmed.nonEmpty ?? author,
            summary: summary, details: details,
            section: control["section"]?.trimmed.nonEmpty ?? "Tweaks",
            iconURL: nil, depictionURL: nil,
            homepage: control["homepage"]?.trimmed.nonEmpty,
            screenshots: [], changelog: control["sileolite-changelog"]?.trimmed ?? "",
            downloadURL: "\(importBaseURL)/\(archiveHash).deb",
            size: Int64(data.count),
            installedSize: Int64(control["installed-size"]?.trimmed ?? "") ?? 0,
            sha256: archiveHash,
            dependencies: dependencies,
            conflicts: DependencyParser.parseAtoms(control["conflicts"] ?? ""),
            provides: DependencyParser.parseAtoms(control["provides"] ?? ""),
            replaces: DependencyParser.parseAtoms(control["replaces"] ?? ""),
            tags: (control["tag"] ?? "").split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty },
            minIOS: minimum, maxIOS: control["sileolite-maxios"]?.trimmed.nonEmpty,
            runtimeHint: manifest.runtime.rawValue,
            permissionHints: manifest.permissions,
            signatureHint: nil, publishedAt: nil, popularity: nil,
            indexedAt: Date()
        )
    }
}

/// Builds an inspectable package record for a user-selected `.js` file. The
/// script is routed through the same direct-JavaScript verification, static
/// analysis, mocked sandbox and transactional install pipeline as repository
/// tweaks, with a synthetic local source instead of a network URL.
enum LocalJSPackage {
    static let sourceID = UUID(uuidString: "5E1C0A11-7D3B-4F5B-9A1D-0C0FFEE00002")!
    static let importBaseURL = LocalDebPackage.importBaseURL
    static let source = RepositorySource(
        id: sourceID, url: importBaseURL, name: "Local .js",
        indexKind: .sileoLiteJSON, enabled: true
    )

    static func makeRecord(from data: Data, filename: String) throws -> PackageRecord {
        guard !data.isEmpty else { throw ArchiveError.corrupt("empty .js file") }
        guard data.count <= PackageVerifier.maximumCyanideScriptBytes else {
            throw PackageManagerError.responseTooLarge
        }
        let rawName = URL(fileURLWithPath: filename).deletingPathExtension().lastPathComponent
        let displayName = rawName.trimmed.nonEmpty ?? "Local JavaScript Tweak"
        let packageID = makePackageID(from: rawName)
        let scriptHash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let summary = "Local JavaScript tweak imported from \(filename)."
        return PackageRecord(
            sourceID: sourceID, sourceName: source.displayName, sourceURL: source.normalizedURL,
            packageID: packageID,
            name: displayName,
            version: "1.0.0",
            architecture: "iphoneos-arm64",
            author: "Local JavaScript",
            maintainer: "Local JavaScript",
            summary: summary, details: summary,
            section: "Tweaks",
            iconURL: nil, depictionURL: nil,
            homepage: nil,
            screenshots: [], changelog: "",
            downloadURL: "\(importBaseURL)/\(scriptHash).js",
            size: Int64(data.count),
            installedSize: 0,
            sha256: scriptHash,
            dependencies: [],
            conflicts: [], provides: [], replaces: [],
            tags: [],
            minIOS: nil, maxIOS: nil,
            runtimeHint: TweakRuntimeKind.javascript.rawValue,
            permissionHints: ["remote-call", "configuration"],
            signatureHint: nil, publishedAt: nil, popularity: nil,
            indexedAt: Date()
        )
    }

    static func makePackageID(from rawName: String) -> String {
        let lowered = rawName.lowercased()
        var slug = ""
        var lastWasSeparator = true
        for scalar in lowered.unicodeScalars {
            let isAllowed = (scalar.value >= 97 && scalar.value <= 122)
                || (scalar.value >= 48 && scalar.value <= 57)
            if isAllowed {
                slug.unicodeScalars.append(scalar)
                lastWasSeparator = false
            } else if !lastWasSeparator {
                slug.append("-")
                lastWasSeparator = true
            }
        }
        slug = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-.+"))
        if slug.isEmpty { slug = "tweak" }
        let prefix = "com.sileolite.local."
        if slug.count > 128 - prefix.count {
            slug = String(slug.prefix(128 - prefix.count))
            slug = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-.+"))
            if slug.isEmpty { slug = "tweak" }
        }
        return prefix + slug
    }
}

enum LocalImportSource {
    static let sourceIDs: Set<UUID> = [LocalDebPackage.sourceID, LocalJSPackage.sourceID]

    static func isLocal(_ id: UUID) -> Bool {
        sourceIDs.contains(id)
    }

    static func source(for id: UUID) -> RepositorySource? {
        switch id {
        case LocalDebPackage.sourceID: return LocalDebPackage.source
        case LocalJSPackage.sourceID: return LocalJSPackage.source
        default: return nil
        }
    }
}
