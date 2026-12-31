import Foundation
import UIKit

struct DeviceSnapshot: Codable, Hashable, Sendable {
    let osVersion: String
    let modelIdentifier: String
    let architecture: String
    let isSimulator: Bool
    let appVersion: String
    let appBuild: String
    let sdkVersion: String

    static func current() -> DeviceSnapshot {
        var info = utsname()
        uname(&info)
        let machine = withUnsafePointer(to: &info.machine) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        return DeviceSnapshot(
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString
                .replacingOccurrences(of: "Version ", with: "")
                .components(separatedBy: " (").first ?? UIDevice.current.systemVersion,
            modelIdentifier: machine,
            architecture: currentArchitecture,
            isSimulator: simulator,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0",
            appBuild: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "3",
            sdkVersion: "26.5"
        )
    }

    private static var currentArchitecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }

    /// Package architecture expected by the product. The simulator uses the
    /// same package ABI for browsing and transaction tests; it cannot load
    /// native code or provide the iOS 27 kernel surface.
    var packageArchitecture: String { "iphoneos-arm64" }
    var numericOSVersion: String { osVersion.split(separator: " ").first.map(String.init) ?? osVersion }
}

enum PackageRuntimeSupport {
    static func architectureCompatible(packageArchitecture: String, manifest: TweakManifest?, snapshot: DeviceSnapshot) -> (Bool, String) {
        let normalized = packageArchitecture.trimmed.lowercased()
        let accepted = Set(["all", "any", snapshot.packageArchitecture])
        guard accepted.contains(normalized) else {
            return (false, "Package architecture \(packageArchitecture) is not compatible with \(snapshot.packageArchitecture)")
        }
        if let architectures = manifest?.architectures,
           !architectures.map({ $0.lowercased() }).contains(where: { accepted.contains($0) }) {
            return (false, "Manifest architectures do not include \(snapshot.packageArchitecture) or all")
        }
        return (true, "\(packageArchitecture) is compatible with \(snapshot.packageArchitecture)")
    }

    static func osCompatible(minimum: String?, maximum: String?, snapshot: DeviceSnapshot) -> (Bool, String) {
        let current = snapshot.numericOSVersion
        if let minimum, DebVersion.isValid(minimum), !minimum.isEmpty,
           DebVersion.compare(current, minimum) < 0 {
            return (false, "Requires iOS \(minimum); current environment is iOS \(current)")
        }
        if let maximum, DebVersion.isValid(maximum), !maximum.isEmpty,
           DebVersion.compare(current, maximum) > 0 {
            return (false, "Supports iOS up to \(maximum); current environment is iOS \(current)")
        }
        return (true, "Compatible with this iOS version")
    }
}

enum DependencyError: LocalizedError {
    case missing(package: String, requirement: String)
    case conflict(package: String, conflict: String)
    case incompatible(package: String, reason: String)
    case versionConstraint(package: String, requirement: String, available: String)
    var errorDescription: String? {
        switch self {
        case .missing(let package, let requirement): return "\(package) requires \(requirement), which is not available"
        case .conflict(let package, let conflict): return "\(package) conflicts with \(conflict)"
        case .incompatible(let package, let reason): return "\(package) is incompatible: \(reason)"
        case .versionConstraint(let package, let requirement, let available): return "\(package) requires \(requirement), but \(available) is available"
        }
    }
}

/// Real dependency/conflict resolver over catalog + installed package state.
/// It deliberately knows about firmware, the Sileo-lite application, Provides,
/// and Replaces, and rejects unknown virtual packages instead of pretending
/// they are installed.
enum DependencyResolver {

    /// Returns packages that must be installed or upgraded, dependencies first.
    /// Explicit root updates are always included. An installed dependency that
    /// does not satisfy a constraint is upgraded from the best catalog record.
    static func resolveInstall(package: PackageRecord, installed: [String: InstalledPackage], catalog: [PackageRecord], snapshot: DeviceSnapshot, forceIncludeRoot: Bool = false) throws -> [PackageRecord] {
        var catalogByID: [String: PackageRecord] = [:]
        for item in catalog {
            if let existing = catalogByID[item.packageID], DebVersion.compare(existing.version, item.version) >= 0 { continue }
            catalogByID[item.packageID] = item
        }
        catalogByID[package.packageID] = package

        var visiting = Set<String>()
        var visited = Set<String>()
        var selected: [String: PackageRecord] = [:]
        var order: [PackageRecord] = []

        func providedVersion(_ package: PackageRecord, _ atom: DependencyAtom) -> String? {
            for provided in package.provides where provided.name == atom.name {
                let version = provided.constraints.first?.version ?? package.version
                if atom.constraints.allSatisfy({ $0.allows(version) }) { return version }
            }
            return nil
        }

        func candidate(for atom: DependencyAtom) throws -> PackageRecord? {
            if atom.name == "firmware" || atom.name == "ios" {
                let version = snapshot.numericOSVersion
                guard atom.constraints.allSatisfy({ $0.allows(version) }) else {
                    throw DependencyError.versionConstraint(package: package.packageID, requirement: atom.display, available: "firmware \(version)")
                }
                return nil
            }
            if atom.name == "sileo-lite" {
                guard atom.constraints.allSatisfy({ $0.allows(snapshot.appVersion) }) else {
                    throw DependencyError.versionConstraint(package: package.packageID, requirement: atom.display, available: "sileo-lite \(snapshot.appVersion)")
                }
                return nil
            }
            // A package already selected for this transaction cannot be swapped
            // for another version behind the resolver's back.
            if let planned = selected[atom.name] {
                guard atom.constraints.allSatisfy({ $0.allows(planned.version) }) else {
                    throw DependencyError.versionConstraint(package: package.packageID, requirement: atom.display, available: "\(planned.id) \(planned.version)")
                }
                return nil
            }
            if let old = installed[atom.name] {
                if atom.constraints.allSatisfy({ $0.allows(old.version) }) { return nil }
                guard let upgrade = catalogByID[atom.name] else {
                    throw DependencyError.versionConstraint(package: package.packageID, requirement: atom.display, available: "\(old.name) \(old.version)")
                }
                guard atom.constraints.allSatisfy({ $0.allows(upgrade.version) }) else {
                    throw DependencyError.versionConstraint(package: package.packageID, requirement: atom.display, available: "\(upgrade.name) \(upgrade.version)")
                }
                return upgrade
            }
            if let direct = catalogByID[atom.name] {
                guard atom.constraints.allSatisfy({ $0.allows(direct.version) }) else {
                    throw DependencyError.versionConstraint(package: package.packageID, requirement: atom.display, available: "\(direct.name) \(direct.version)")
                }
                return direct
            }
            // Virtual packages: installed Provides first.
            for (_, state) in installed {
                for provided in state.provides where provided.name == atom.name {
                    let version = provided.constraints.first?.version ?? state.version
                    if atom.constraints.allSatisfy({ $0.allows(version) }) { return nil }
                }
            }
            for candidate in catalogByID.values {
                if providedVersion(candidate, atom) != nil {
                    // If an installed older provider still provides a valid
                    // version, prefer no change.
                    if let old = installed[candidate.packageID],
                       atom.constraints.allSatisfy({ $0.allows(old.version) }) { return nil }
                    return candidate
                }
            }
            throw DependencyError.missing(package: package.packageID, requirement: atom.display)
        }

        func visit(_ current: PackageRecord, include: Bool) throws {
            if visited.contains(current.packageID) { return }
            if visiting.contains(current.packageID) { return }
            if !include, let existing = installed[current.packageID], existing.version == current.version {
                visited.insert(current.packageID)
                selected[current.packageID] = current
                return
            }
            visiting.insert(current.packageID)
            for requirement in current.dependencies {
                var lastError: Error?
                var satisfied = false
                for atom in requirement.alternatives {
                    do {
                        if let dependency = try candidate(for: atom) {
                            try visit(dependency, include: true)
                        }
                        satisfied = true
                        break
                    } catch {
                        lastError = error
                    }
                }
                if !satisfied {
                    throw lastError ?? DependencyError.missing(package: current.packageID, requirement: requirement.display)
                }
            }
            visiting.remove(current.packageID)
            visited.insert(current.packageID)
            selected[current.packageID] = current
            if include || installed[current.packageID]?.version != current.version {
                order.append(current)
            }
        }
        try visit(package, include: forceIncludeRoot || installed[package.packageID] == nil)
        return order
    }

    static func validateInstalledState(catalog: [PackageRecord], installed: [String: InstalledPackage], snapshot: DeviceSnapshot) throws {
        for pkg in installed.values {
            for conflict in pkg.conflicts {
                guard let other = installed[conflict.name], other.packageID != pkg.packageID else { continue }
                if conflict.constraints.isEmpty || conflict.constraints.allSatisfy({ $0.allows(other.version) }) {
                    throw DependencyError.conflict(package: pkg.packageID, conflict: conflict.display)
                }
            }
            let compatibility = PackageRuntimeSupport.osCompatible(minimum: pkg.manifest.minIOS, maximum: nil, snapshot: snapshot)
            guard compatibility.0 else { throw DependencyError.incompatible(package: pkg.packageID, reason: compatibility.1) }
        }
    }
}
