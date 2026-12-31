import Foundation
import CryptoKit
@testable import Sileo_lite

enum FixtureError: Error { case invalidResponse, pathTooLong }
enum FixtureArchive {
    struct TarInput {
        let path: String
        let data: Data
        var type: Character = "0"
        var mode: String = "0000644"
    }

    static func tar(_ inputs: [TarInput]) throws -> Data {
        var archive = Data()
        for input in inputs {
            let nameBytes = Array(input.path.utf8)
            guard nameBytes.count <= 99 else { throw FixtureError.pathTooLong }
            var header = [UInt8](repeating: 0, count: 512)
            func put(_ text: String, _ offset: Int, _ length: Int) {
                let bytes = Array(text.utf8.prefix(length))
                for (i, byte) in bytes.enumerated() { header[offset + i] = byte }
            }
            for (i, byte) in nameBytes.enumerated() { header[i] = byte }
            put(input.mode + "\0", 100, 8)
            put("0000000\0", 108, 8)
            put("0000000\0", 116, 8)
            put(String(input.data.count, radix: 8).leftPadded(11, "0") + "\0", 124, 12)
            put("00000000000\0", 136, 12)
            for i in 148..<156 { header[i] = 32 }
            header[156] = UInt8(input.type.asciiValue ?? 48)
            put("ustar", 257, 6)
            put("00", 263, 2)
            put("root", 265, 5)
            put("root", 297, 5)
            let checksum = header.reduce(0) { $0 + Int($1) }
            let checksumText = String(format: "%06o", checksum) + "\0 "
            for (i, byte) in Array(checksumText.utf8).enumerated() { header[148 + i] = byte }
            archive.append(contentsOf: header)
            archive.append(input.data)
            let padding = (512 - (input.data.count % 512)) % 512
            archive.append(Data(repeating: 0, count: padding))
        }
        archive.append(Data(count: 1024))
        return archive
    }

    static func ar(_ members: [(String, Data)]) -> Data {
        var output = Data("!<arch>\n".utf8)
        for (name, body) in members {
            func field(_ text: String, _ width: Int) -> String {
                if text.count > width { return String(text.prefix(width)) }
                return text + String(repeating: " ", count: width - text.count)
            }
            let header = field(name, 16) + field("0", 12) + field("0", 6) + field("0", 6)
                + field("100644", 8) + field(String(body.count), 10) + "`\n"
            output.append(Data(header.utf8))
            output.append(body)
            if body.count % 2 == 1 { output.append(0) }
        }
        return output
    }
}

extension String {
    func leftPadded(_ width: Int, _ pad: Character) -> String {
        count >= width ? self : String(repeating: pad, count: width - count) + self
    }
}

struct FixtureSpec {
    var id: String = "com.sileolite.fixture.safe"
    var name: String = "Aurora Safe Fixture"
    var version: String = "1.0.0"
    var runtime: TweakRuntimeKind = .javascript
    var script: String = FixtureSpec.safeScript
    var config: [ConfigField] = [
        ConfigField(key: "enabled", title: "Enabled", type: .toggle, defaultValue: "true"),
        ConfigField(key: "label", title: "Label", type: .text, defaultValue: "Aurora")
    ]
    var author: String = "Sileo-lite Tests"
    var summary: String = "Deterministic package used by automated verification tests"
    var minIOS: String? = "26.0"
    var architectures: [String] = ["iphoneos-arm64", "all"]
    var permissions: [String] = ["remote-call", "configuration"]
    var extraFiles: [String: Data] = [:]
    var extraControlFiles: [String: Data] = [:]
    var postInstallScript: String? = nil
    var manifestOverride: Data? = nil
    var entryOverride: String? = nil
    var dependencies: [DependencyRequirement] = []
    var conflicts: [DependencyAtom] = []
    var provides: [DependencyAtom] = []
    var publishedAt: Date? = Date(timeIntervalSince1970: 1_800_000_000)
    var popularity: Int? = 77
    var iconURL: String? = nil
    var screenshots: [String] = []

    static let safeScript = """
    // Sileo-lite safe integration fixture. All calls are recorded by the sandbox mocks.
    log("fixture loaded");
    function paint() {
        var enabled = r_pref_bool("enabled");
        var label = r_pref_str("label");
        if (enabled) {
            var cls = r_class("SpringBoard");
            var sel = r_sel("sharedInstance");
            var board = r_msg2(cls, "sharedInstance", "0x0", "0x0", "0x0", "0x0");
            log(label + " " + board);
        }
    }
    paint();
    """

    var manifest: TweakManifest {
        TweakManifest(schemaVersion: 1, id: id, name: name, version: version, author: author,
                      summary: summary, runtime: runtime,
                      entryPoint: entryOverride ?? (runtime == .javascript ? "SileoLite/main.js" : nil),
                      minIOS: minIOS, architectures: architectures, permissions: permissions, config: config)
    }

    func dataTar() throws -> Data {
        var files: [FixtureArchive.TarInput] = []
        if let manifestOverride {
            files.append(.init(path: "SileoLite/manifest.json", data: manifestOverride,
                               type: "0", mode: "0000644"))
        } else {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            files.append(.init(path: "SileoLite/manifest.json", data: try encoder.encode(manifest),
                               type: "0", mode: "0000644"))
        }
        if runtime == .javascript {
            files.append(.init(path: manifest.entryPoint ?? "SileoLite/main.js", data: Data(script.utf8),
                               type: "0", mode: "0000644"))
        }
        for key in extraFiles.keys.sorted() {
            files.append(.init(path: key, data: extraFiles[key]!, type: "0", mode: "0000644"))
        }
        return try FixtureArchive.tar(files)
    }

    func deb(includeControlDependencies: Bool = false) throws -> Data {
        var controlText = "Package: \(id)\nVersion: \(version)\nArchitecture: iphoneos-arm64\nName: \(name)\nAuthor: \(author)\nDescription: \(summary)\nMaintainer: \(author)\n"
        if includeControlDependencies {
            if !dependencies.isEmpty {
                controlText += "Depends: \(dependencies.map(\.display).joined(separator: ", "))\n"
            }
            if !conflicts.isEmpty {
                controlText += "Conflicts: \(conflicts.map(\.display).joined(separator: ", "))\n"
            }
            if !provides.isEmpty {
                controlText += "Provides: \(provides.map(\.display).joined(separator: ", "))\n"
            }
        }
        var controlInputs = [FixtureArchive.TarInput(path: "control", data: Data(controlText.utf8), type: "0", mode: "0000644")]
        for key in extraControlFiles.keys.sorted() {
            controlInputs.append(.init(path: key, data: extraControlFiles[key]!, type: "0", mode: "0000755"))
        }
        if let postInstallScript {
            controlInputs.append(.init(path: "postinst", data: Data(postInstallScript.utf8), type: "0", mode: "0000755"))
        }
        let controlTar = try FixtureArchive.tar(controlInputs)
        let payloadTar = try dataTar()
        return FixtureArchive.ar([
            ("debian-binary", Data("2.0\n".utf8)),
            ("control.tar", controlTar),
            ("data.tar", payloadTar)
        ])
    }

    func indexObject(filename: String, sha256: String, artifactSize: Int) -> [String: Any] {
        var object: [String: Any] = [
            "package": id, "name": name, "version": version, "architecture": "iphoneos-arm64",
            "filename": filename, "sha256": sha256, "size": artifactSize,
            "author": author, "maintainer": author, "description": summary,
            "section": "Tweaks", "sileolite-runtime": runtime.rawValue,
            "sileolite-minios": minIOS ?? "26.0"
        ]
        if let publishedAt { object["sileolite-updated"] = ISO8601DateFormatter().string(from: publishedAt) }
        if let popularity { object["sileolite-popularity"] = popularity }
        if !permissions.isEmpty { object["sileolite-permissions"] = permissions.joined(separator: ",") }
        if let iconURL { object["icon"] = iconURL }
        if !screenshots.isEmpty { object["sileolite-screenshots"] = screenshots.joined(separator: ",") }
        if !dependencies.isEmpty { object["depends"] = dependencies.map(\.display).joined(separator: ", ") }
        if !conflicts.isEmpty { object["conflicts"] = conflicts.map(\.display).joined(separator: ", ") }
        if !provides.isEmpty { object["provides"] = provides.map(\.display).joined(separator: ", ") }
        return object
    }

    func record(source: RepositorySource, sha256: String, artifactSize: Int, filename: String) -> PackageRecord {
        let isJSON = source.indexKind == .sileoLiteJSON || URL(string: source.normalizedURL)?.pathExtension.lowercased() == "json"
        let base = isJSON ? URL(string: source.normalizedURL)!.deletingLastPathComponent() : URL(string: source.normalizedURL + "/")!
        return PackageRecord(sourceID: source.id, sourceName: source.displayName, sourceURL: source.normalizedURL,
                      packageID: id, name: name, version: version, architecture: "iphoneos-arm64",
                      author: author, maintainer: author, summary: summary,
                      details: summary + "\n\nA deterministic fixture with a real deb archive for verifying the package pipeline.",
                      section: "Tweaks", iconURL: iconURL, depictionURL: nil, homepage: nil,
                      screenshots: screenshots, changelog: "Fixture version \(version).",
                      downloadURL: URL(string: filename, relativeTo: base)!.absoluteString,
                      size: Int64(artifactSize), installedSize: 4096, sha256: sha256,
                      dependencies: dependencies, conflicts: conflicts, provides: provides, replaces: [],
                      tags: ["fixture", "security"], minIOS: minIOS, maxIOS: nil,
                      runtimeHint: runtime.rawValue, permissionHints: permissions, signatureHint: nil,
                      publishedAt: publishedAt, popularity: popularity, indexedAt: Date())
    }
}

func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func fixtureSnapshot() -> DeviceSnapshot {
    DeviceSnapshot(osVersion: "27.0", modelIdentifier: "iPhone15,2", architecture: "arm64",
                   isSimulator: false, appVersion: "1.0.0", appBuild: "3", sdkVersion: "26.5")
}

func fixtureRecord(_ id: String, version: String = "1.0.0", dependencies: [DependencyRequirement] = [],
                   conflicts: [DependencyAtom] = [], provides: [DependencyAtom] = [],
                   sourceID: UUID = UUID(), runtime: TweakRuntimeKind = .javascript) -> PackageRecord {
    PackageRecord(sourceID: sourceID, sourceName: "fixture", sourceURL: "https://fixture.example",
                  packageID: id, name: id, version: version, architecture: "iphoneos-arm64",
                  author: "fixture", maintainer: "fixture", summary: "fixture", details: "fixture",
                  section: "Tweaks", iconURL: nil, depictionURL: nil, homepage: nil, screenshots: [],
                  changelog: "", downloadURL: "https://fixture.example/\(id)-\(version).deb",
                  size: 100, installedSize: 100, sha256: String(repeating: "a", count: 64),
                  dependencies: dependencies, conflicts: conflicts, provides: provides, replaces: [],
                  tags: [], minIOS: "26.0", maxIOS: nil, runtimeHint: runtime.rawValue,
                  permissionHints: [], signatureHint: nil, publishedAt: nil, popularity: nil,
                  indexedAt: Date())
}

func fixtureInstalled(_ record: PackageRecord) -> InstalledPackage {
    let manifest = TweakManifest(id: record.packageID, name: record.name, version: record.version,
                                 author: "fixture", summary: "fixture", runtime: record.runtimeHint.flatMap(TweakRuntimeKind.init(rawValue:)) ?? .javascript,
                                 entryPoint: nil, minIOS: record.minIOS, permissions: [], config: [])
    let verification = PackageVerificationReport(packageID: record.packageID, version: record.version,
                                                 sha256: record.sha256, archiveSize: record.size, manifest: manifest,
                                                 checks: [], result: .unknown, signatureSummary: "", sourceSummary: "",
                                                 manifestPath: "SileoLite/manifest.json")
    let security = SecurityReport(generatedAt: Date(), trust: .unknown, compatibilityScore: 100, securityScore: 100,
                                  findings: [], detectedAPIs: [], requiredPermissions: [], potentialRespring: .none,
                                  kernelRisk: .none, confidence: .high, staticStatus: "Complete", runtimeSimulation: nil,
                                  trustRationale: "", summary: "")
    return InstalledPackage(packageID: record.packageID, name: record.name, version: record.version,
                            manifest: manifest, sourceID: record.sourceID, sourceName: record.sourceName,
                            sourceURL: record.sourceURL, installedAt: Date(), updatedAt: Date(),
                            archiveSHA256: record.sha256, archiveSize: record.size, files: [],
                            provides: record.provides, conflicts: record.conflicts, dependencies: record.dependencies,
                            verification: verification, security: security, enabled: false, configuration: [:],
                            respringAdvice: .none, previousVersion: nil)
}

final class MockURLProtocol: URLProtocol {
    typealias Handler = (URLRequest) throws -> (HTTPURLResponse, Data)
    private static let lock = NSLock()
    private static var handler: Handler?
    static var requestLog: [URL] = []

    static func install(_ handler: @escaping Handler) {
        lock.lock(); self.handler = handler; requestLog = []; lock.unlock()
    }
    static func uninstall() {
        lock.lock(); handler = nil; requestLog = []; lock.unlock()
    }
    static func currentHandler() -> Handler? {
        lock.lock(); defer { lock.unlock() }; return handler
    }
    static func record(_ url: URL) {
        lock.lock(); requestLog.append(url); lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let handler = Self.currentHandler(), let url = request.url else {
            client?.urlProtocol(self, didFailWithError: FixtureError.invalidResponse)
            return
        }
        Self.record(url)
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}

func mockSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    configuration.timeoutIntervalForRequest = 5
    configuration.timeoutIntervalForResource = 10
    return URLSession(configuration: configuration)
}

func httpResponse(_ url: URL, status: Int = 200) -> HTTPURLResponse {
    HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                    headerFields: ["Content-Type": "application/octet-stream"])!
}

func temporaryRoot(_ name: String = UUID().uuidString) -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("SileoLiteTests-\(name)", isDirectory: true)
    try? FileManager.default.removeItem(at: root)
    return root
}

func signedIndex(entries: [[String: Any]], name: String = "Fixture Signed Repository") throws -> (index: Data, signature: String, publicKey: String, privateKey: Curve25519.Signing.PrivateKey) {
    let key = Curve25519.Signing.PrivateKey()
    let indexData = try JSONSerialization.data(withJSONObject: ["schemaVersion": 1, "name": name, "packages": entries], options: [.sortedKeys])
    let signature = try key.signature(for: indexData).base64EncodedString()
    return (indexData, signature, key.publicKey.rawRepresentation.base64EncodedString(), key)
}
