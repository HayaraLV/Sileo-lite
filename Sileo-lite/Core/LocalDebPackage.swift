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
        guard let manifestEntry = archive.dataEntries.first(where: { $0.isFile && $0.path == "SileoLite/manifest.json" }) else {
            throw ArchiveError.corrupt("SileoLite/manifest.json is missing from data.tar; this is not a Sileo-lite package")
        }
        guard manifestEntry.data.count <= PackageVerifier.maximumManifestBytes,
              let manifest = try? JSONDecoder().decode(TweakManifest.self, from: manifestEntry.data) else {
            throw ArchiveError.corrupt("SileoLite/manifest.json is not a valid manifest")
        }
        let descriptionRaw = control["description"]?.trimmed ?? ""
        var summary = descriptionRaw
        var details = descriptionRaw
        if let newline = descriptionRaw.firstIndex(of: "\n") {
            summary = String(descriptionRaw[..<newline]).trimmed
            details = String(descriptionRaw[descriptionRaw.index(after: newline)...]).trimmed
        }
        if details.isEmpty { details = summary }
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
