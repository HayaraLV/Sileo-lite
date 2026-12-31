import SwiftUI

struct PackageListRow: View {
    let package: PackageRecord
    let trust: TrustLevel
    let installed: InstalledPackage?
    let updateAvailable: Bool

    var body: some View {
        HStack(spacing: 14) {
            PackageIconView(name: package.name, identifier: package.packageID, urlString: package.iconURL, size: 52)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text(package.name).font(Theme.font(15.5, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if updateAvailable {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6)
                    }
                }
                Text(package.summary.isEmpty ? package.details : package.summary)
                    .font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(package.authorDisplayName).lineLimit(1)
                    Text("·")
                    Text("v\(package.version)")
                    if package.size > 0 {
                        Text("·")
                        Text(Int64(package.size).byteSizeText)
                    }
                }
                .font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 8) {
                if let installed {
                    Image(systemName: updateAvailable ? "arrow.up.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(updateAvailable ? Theme.accent : Theme.cyan)
                        .accessibilityLabel(updateAvailable ? "Update available" : "Installed \(installed.version)")
                } else {
                    TrustBadge(trust: trust, compact: true)
                }
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 22, tint: trust == .blocked ? Theme.blocked : Theme.accent)
    }
}

struct PackageGridCard: View {
    let package: PackageRecord
    let trust: TrustLevel
    let installedVersion: String?
    let hasUpdate: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                PackageIconView(name: package.name, identifier: package.packageID, urlString: package.iconURL, size: 50)
                Spacer(minLength: 4)
                if installedVersion != nil {
                    Image(systemName: hasUpdate ? "arrow.up.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(hasUpdate ? Theme.accent : Theme.cyan)
                } else {
                    TrustBadge(trust: trust, compact: true)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(package.name).font(Theme.font(16, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Text(package.summary.isEmpty ? package.details : package.summary)
                    .font(Theme.font(11.8, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(3)
                    .multilineTextAlignment(.leading).lineSpacing(1.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Text(package.authorDisplayName).lineLimit(1)
                Spacer(minLength: 2)
                Text("v\(package.version)")
            }
            .font(Theme.font(10, .medium)).foregroundStyle(Theme.textTertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 194, alignment: .topLeading)
        .glassCard(cornerRadius: 23, tint: trust == .blocked ? Theme.blocked : Theme.accent)
    }
}

struct InstalledCard: View {
    let installed: InstalledPackage
    let update: PackageRecord?
    let runtimeState: TweakRuntimeState
    let iconURL: String?
    var onQueueUpdate: (() -> Void)? = nil
    var onQueueRemove: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 14) {
            PackageIconView(name: installed.name, identifier: installed.packageID, urlString: iconURL, size: 54)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(installed.name).font(Theme.font(16, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if update != nil { Circle().fill(Theme.accent).frame(width: 6, height: 6) }
                }
                Text(installed.manifest.summary.isEmpty ? installed.manifest.runtime.title : installed.manifest.summary)
                    .font(Theme.font(12, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(2)
                HStack(spacing: 6) {
                    Text("v\(installed.version)")
                    Text("·")
                    Text(installed.manifest.runtime.title)
                    if update != nil {
                        Text("· \(update!.version) available").foregroundStyle(Theme.accent)
                    }
                }
                .font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 8) {
                runtimeBadge
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 22, tint: update != nil ? Theme.accent : Theme.violet)
        .contextMenu {
            if let update {
                Button {
                    onQueueUpdate?()
                } label: {
                    Label("Queue update \(update.version)", systemImage: "arrow.up.circle")
                }
            }
            NavigationLink(value: installed.packageID) {
                Label("Package details", systemImage: "info.circle")
            }
            Button(role: .destructive) {
                onQueueRemove?()
            } label: {
                Label("Queue removal", systemImage: "trash")
            }
        }
    }

    private var runtimeBadge: some View {
        let color: Color
        let text: String
        let icon: String
        if update != nil {
            color = Theme.accent; text = "Update"; icon = "arrow.up.circle.fill"
        } else {
            switch runtimeState {
            case .running:
                color = Theme.accent; text = "Running"; icon = "bolt.fill"
            case .starting:
                color = Theme.cyan; text = "Starting"; icon = "ellipsis"
            case .failed:
                color = Theme.blocked; text = "Failed"; icon = "exclamationmark.triangle.fill"
            case .unsupported:
                color = Theme.unknown; text = "Unavailable"; icon = "minus.circle"
            case .storedOnly:
                color = Theme.violet; text = "Stored"; icon = "archivebox.fill"
            case .stopped:
                color = Theme.textSecondary; text = "Disabled"; icon = "pause.circle.fill"
            }
        }
        return HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .bold))
            Text(text).font(Theme.font(10, .bold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Capsule().fill(color.opacity(0.12)))
    }
}

/// Navigation destination helper for installed records: resolve the current
/// catalog record so the detail screen has full repository metadata.
struct InstalledDetailResolver: View {
    let packageID: String
    @EnvironmentObject private var model: AppModel
    var body: some View {
        if let record = model.bestRecord(for: packageID) ?? model.installedPackage(for: packageID).map(recordFromInstalled) {
            PackageDetailScreen(package: record)
        } else {
            EmptyStateView(icon: "questionmark.folder", title: "Package metadata unavailable",
                           message: "The installed payload is present, but its repository no longer lists this package. Remove it through Installed or re-add its source.")
        }
    }

    private func recordFromInstalled(_ installed: InstalledPackage) -> PackageRecord {
        PackageRecord(sourceID: installed.sourceID, sourceName: installed.sourceName, sourceURL: installed.sourceURL,
                      packageID: installed.packageID, name: installed.name, version: installed.version,
                      architecture: "all", author: installed.manifest.author, maintainer: installed.manifest.author,
                      summary: installed.manifest.summary, details: installed.manifest.summary, section: "Other",
                      iconURL: nil, depictionURL: nil, homepage: nil, screenshots: [], changelog: "",
                      downloadURL: "", size: installed.archiveSize, installedSize: installed.archiveSize,
                      sha256: installed.archiveSHA256, dependencies: installed.dependencies, conflicts: installed.conflicts,
                      provides: installed.provides, replaces: [], tags: [], minIOS: installed.manifest.minIOS, maxIOS: nil,
                      runtimeHint: installed.manifest.runtime.rawValue, permissionHints: installed.manifest.permissions,
                      signatureHint: nil, publishedAt: installed.updatedAt, popularity: nil, indexedAt: installed.updatedAt)
    }
}
