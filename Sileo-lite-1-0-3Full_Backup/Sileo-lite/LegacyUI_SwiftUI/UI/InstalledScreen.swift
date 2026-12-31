import SwiftUI

enum InstalledFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case updates = "Updates"
    case tweaks = "Tweaks"
    case stored = "Stored"
    var id: String { rawValue }
}

struct InstalledScreen: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var runtime: TweakRuntimeManager
    @State private var filter: InstalledFilter = .all

    private var filtered: [InstalledPackage] {
        model.installed.filter { package in
            switch filter {
            case .all: return true
            case .updates: return model.availableUpdate(for: package) != nil
            case .tweaks: return package.manifest.runtime == .javascript
            case .stored: return package.manifest.runtime == .resourceOnly || package.manifest.runtime == .configuration
            }
        }
    }

    private var activeTweaks: Int {
        model.installed.filter { runtime.state(for: $0.packageID, manifest: $0.manifest).isRunning }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenTitle(eyebrow: "LIBRARY", title: "Installed",
                                subtitle: "\(model.installed.count) package(s) in the managed container") {
                        CircleIconButton(systemName: "arrow.triangle.2.circlepath", tint: Theme.accent) {
                            Task { await model.refreshAllSources() }
                        }
                    }
                    metrics
                    filterRow
                    if model.installed.isEmpty {
                        EmptyStateView(icon: "shippingbox", title: "Your library starts here",
                                       message: "Install a supported tweak from Explore. Every package is verified, analyzed and staged transactionally before it appears here.",
                                       actionTitle: "Explore packages") { router.selectedTab = .explore }
                    } else if filtered.isEmpty {
                        EmptyStateView(icon: filter == .updates ? "checkmark.seal" : "tray",
                                       title: filter == .updates ? "Everything is current" : "Nothing in this view",
                                       message: filter == .updates ? "No installed package has a newer version in the connected indexes." : "Try another library filter.",
                                       actionTitle: "Show all") { filter = .all }
                    } else {
                        VStack(spacing: 11) {
                            ForEach(filtered) { package in
                                let candidate = model.availableUpdate(for: package)
                                let icon = candidate?.iconURL ?? model.bestRecord(for: package.packageID)?.iconURL
                                NavigationLink(value: package.packageID) {
                                    InstalledCard(installed: package, update: candidate,
                                                  runtimeState: runtime.state(for: package.packageID, manifest: package.manifest),
                                                  iconURL: icon,
                                                  onQueueUpdate: {
                                                      if let candidate { try? model.enqueue(kind: .update, package: candidate); router.showQueue = true }
                                                  },
                                                  onQueueRemove: {
                                                      if let record = model.bestRecord(for: package.packageID) {
                                                          try? model.enqueue(kind: .remove, package: record)
                                                      } else {
                                                          let fallback = recordFromInstalled(package)
                                                          try? model.enqueue(kind: .remove, package: fallback)
                                                      }
                                                      router.showQueue = true
                                                  })
                                }
                                .buttonStyle(PressScaleStyle())
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 146)
            }
            .refreshable { await model.refreshAllSources() }
            .navigationDestination(for: String.self) { packageID in InstalledDetailResolver(packageID: packageID) }
            .navigationDestination(for: PackageRecord.self) { package in PackageDetailScreen(package: package) }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var metrics: some View {
        HStack(spacing: 10) {
            MetricPill(icon: "bolt.fill", value: "\(activeTweaks)", label: "Running", tint: Theme.accent)
            MetricPill(icon: "arrow.up.circle.fill", value: "\(model.updateCount)", label: "Updates", tint: Theme.cyan)
            MetricPill(icon: "archivebox.fill", value: "\(model.installed.filter { $0.manifest.runtime != .javascript }.count)", label: "Stored", tint: Theme.violet)
        }
    }

    private var filterRow: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(InstalledFilter.allCases) { option in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { filter = option }
                    } label: {
                        Text(option.rawValue)
                            .font(Theme.font(12.5, .semibold))
                            .foregroundStyle(filter == option ? Color(hex: "#07101C") : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background {
                                if filter == option {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            if model.updateCount > 0 {
                Button {
                    model.enqueueAllUpdates()
                    router.showQueue = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text("Review \(model.updateCount) available update\(model.updateCount == 1 ? "" : "s")")
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                    }
                    .font(Theme.font(13.5, .semibold, rounded: true))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 15).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.accent.opacity(0.09)))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Theme.accent.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(PressScaleStyle())
            }
        }
    }
}

private extension InstalledScreen {
    func recordFromInstalled(_ installed: InstalledPackage) -> PackageRecord {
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
