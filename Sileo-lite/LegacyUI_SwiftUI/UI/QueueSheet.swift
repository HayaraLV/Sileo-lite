import SwiftUI

struct QueueSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var preferences: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var inspections: [String: PackageInspection] = [:]
    @State private var inspectionErrors: [String: String] = [:]
    @State private var isLoading = false
    @State private var showRiskConfirmation = false
    @State private var localError: String?

    private var installActions: [PackageAction] { model.queue.filter { $0.kind != .remove } }

    private var riskBuckets: (unknown: [PackageInspection], suspicious: [PackageInspection], blocked: [PackageInspection]) {
        var unknown: [PackageInspection] = []
        var suspicious: [PackageInspection] = []
        var blocked: [PackageInspection] = []
        for action in installActions {
            guard let inspection = inspections[action.package.id] else { continue }
            switch inspection.trust {
            case .unknown: unknown.append(inspection)
            case .suspicious: suspicious.append(inspection)
            case .blocked: blocked.append(inspection)
            case .verified, .trusted: break
            }
        }
        return (unknown, suspicious, blocked)
    }

    private var needsOverride: Bool {
        (!riskBuckets.unknown.isEmpty && !preferences.settings.allowUnknownSources)
            || (!riskBuckets.suspicious.isEmpty && !preferences.settings.allowSuspiciousPackages)
    }

    private var canApply: Bool {
        !model.queue.isEmpty && !isLoading && !model.isApplying && inspectionErrors.isEmpty
            && riskBuckets.blocked.isEmpty && inspections.count == installActions.count
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                header
                if model.queue.isEmpty {
                    Spacer()
                    EmptyStateView(icon: "arrow.down.circle", title: "Queue is empty",
                                   message: "Choose Install, Update, Reinstall or Remove from a package. Sileo-lite resolves dependencies and asks you to review security before anything changes.")
                        .padding(.horizontal, 20)
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 16) {
                            summaryPanel
                            if !inspectionErrors.isEmpty {
                                ForEach(inspectionErrors.keys.sorted(), id: \.self) { key in
                                    let name = model.queue.first { $0.package.id == key }?.package.name ?? key
                                    NoticeBanner(title: "Inspection failed: \(name)", message: inspectionErrors[key] ?? "Unknown error", icon: "exclamationmark.triangle.fill", tint: Theme.blocked)
                                }
                            }
                            if !riskBuckets.blocked.isEmpty {
                                NoticeBanner(title: "Blocked package in queue",
                                             message: "\(riskBuckets.blocked.map(\.package.name).joined(separator: ", ")) cannot be installed. Critical verification or static-analysis findings must be resolved; they cannot be overridden here.",
                                             icon: "xmark.octagon.fill", tint: Theme.blocked)
                            } else if !riskBuckets.suspicious.isEmpty {
                                NoticeBanner(title: "High-severity review required",
                                             message: "\(riskBuckets.suspicious.map(\.package.name).joined(separator: ", ")) triggered high-severity static findings. Review the evidence in package details before applying.",
                                             icon: "exclamationmark.triangle.fill", tint: Theme.suspicious)
                            } else if !riskBuckets.unknown.isEmpty {
                                NoticeBanner(title: "Unverified origin or incomplete analysis",
                                             message: "\(riskBuckets.unknown.map(\.package.name).joined(separator: ", ")) is Unknown. Installing requires explicit confirmation or enabling it in Settings.",
                                             icon: "questionmark.circle.fill", tint: Theme.warning)
                            }
                            VStack(spacing: 10) {
                                ForEach(model.queue) { action in
                                    queueRow(action)
                                }
                            }
                            Text("Apply verifies every artifact again, resolves dependencies and conflicts, simulates JavaScript in the mock sandbox, then extracts into a staging directory. Installed directories are switched atomically; a journal rolls back interrupted work.")
                                .font(Theme.font(11, .medium)).foregroundStyle(Theme.textTertiary).lineSpacing(2)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                        .padding(.bottom, 22)
                    }
                }
                footer
            }
        }
        .task { await inspectQueuedPackages() }
        .onChange(of: model.queue) { _, _ in
            Task { await inspectQueuedPackages() }
        }
        .alert("Apply with elevated risk?", isPresented: $showRiskConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Apply Anyway", role: .destructive) {
                let allowUnknown = !riskBuckets.unknown.isEmpty && !preferences.settings.allowUnknownSources
                let allowSuspicious = !riskBuckets.suspicious.isEmpty && !preferences.settings.allowSuspiciousPackages
                apply(allowUnknown: allowUnknown, allowSuspicious: allowSuspicious)
            }
        } message: {
            Text("Unknown or Suspicious packages may have unverified origin, incomplete static coverage, or high-severity API patterns. Security analysis is not a guarantee. Review package details first.")
        }
        .alert("Could not apply queue", isPresented: Binding(
            get: { localError != nil },
            set: { if !$0 { localError = nil } }
        )) {
            Button("OK", role: .cancel) { localError = nil }
        } message: {
            Text(localError ?? "")
        }
        .interactiveDismissDisabled(model.isApplying)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("QUEUE").font(Theme.font(10.5, .bold)).tracking(1.5).foregroundStyle(Theme.accent)
                Text("Review changes").font(Theme.font(27, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            if !model.queue.isEmpty {
                Button("Clear") {
                    model.clearQueue()
                    inspections.removeAll()
                }
                .font(Theme.font(12.5, .semibold)).foregroundStyle(Theme.blocked)
                .disabled(model.isApplying)
            }
            CircleIconButton(systemName: "xmark", size: 38) { router.showQueue = false }
                .disabled(model.isApplying)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var summaryPanel: some View {
        HStack(spacing: 10) {
            SummaryCell(value: "\(model.queue.filter { $0.kind != .remove }.count)", label: "installs / updates", tint: Theme.accent)
            SummaryCell(value: "\(model.queue.filter { $0.kind == .remove }.count)", label: "removals", tint: Theme.suspicious)
            SummaryCell(value: "\(model.queue.filter(\.automaticDependency).count)", label: "dependencies", tint: Theme.violet)
        }
    }

    private func queueRow(_ action: PackageAction) -> some View {
        let inspection = inspections[action.package.id]
        return HStack(alignment: .top, spacing: 13) {
            PackageIconView(name: action.package.name, identifier: action.package.packageID, urlString: action.package.iconURL, size: 48)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(action.package.name).font(Theme.font(15, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if action.automaticDependency { TagPill(text: "Dependency", tint: Theme.violet) }
                }
                HStack(spacing: 5) {
                    Text(action.kind.title).font(Theme.font(11.5, .semibold)).foregroundStyle(actionColor(action.kind))
                    if let from = action.fromVersion, action.kind == .update {
                        Text("v\(from) → v\(action.package.version)")
                    } else if action.kind != .remove {
                        Text("v\(action.package.version)")
                    }
                }
                .font(Theme.font(11, .medium)).foregroundStyle(Theme.textSecondary)
                if action.kind != .remove {
                    if let inspection {
                        HStack(spacing: 7) {
                            TrustBadge(trust: inspection.trust, compact: true)
                            Text("Security \(inspection.security.securityScore) · Compatibility \(inspection.security.compatibilityScore)")
                                .font(Theme.font(9.5, .medium)).foregroundStyle(Theme.textTertiary).lineLimit(1)
                        }
                    } else if isLoading {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini).tint(Theme.accent)
                            Text("Verifying and simulating…").font(Theme.font(10, .medium)).foregroundStyle(Theme.textSecondary)
                        }
                    } else if let error = inspectionErrors[action.package.id] {
                        Text(error).font(Theme.font(10, .medium)).foregroundStyle(Theme.blocked).lineLimit(2)
                    }
                } else {
                    Text("Stops the tweak before files are moved to the transaction backup").font(Theme.font(9.5, .medium)).foregroundStyle(Theme.textTertiary).lineLimit(2)
                }
            }
            Spacer(minLength: 2)
            Button {
                model.removeQueueItem(action.id)
                inspections.removeValue(forKey: action.package.id)
                inspectionErrors.removeValue(forKey: action.package.id)
            } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 19)).foregroundStyle(Theme.textTertiary)
            }
            .buttonStyle(.plain)
            .disabled(model.isApplying)
            .accessibilityLabel("Remove \(action.package.name) from queue")
        }
        .padding(14)
        .glassCard(cornerRadius: 21, tint: inspection.map { Theme.trustColor($0.trust) } ?? Theme.accent)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            DividerLine()
            if model.queue.isEmpty {
                Button("Close") { router.showQueue = false }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.textPrimary, height: 48))
            } else {
                if isLoading {
                    HStack(spacing: 7) {
                        ProgressView().controlSize(.small).tint(Theme.accent)
                        Text("Inspecting queued artifacts before confirmation…").font(Theme.font(11, .medium)).foregroundStyle(Theme.textSecondary)
                    }
                }
                Button {
                    if needsOverride {
                        showRiskConfirmation = true
                    } else {
                        apply(allowUnknown: false, allowSuspicious: false)
                    }
                } label: {
                    HStack(spacing: 8) {
                        if model.isApplying {
                            ProgressView().tint(Color(hex: "#07101C"))
                        } else {
                            Image(systemName: needsOverride ? "exclamationmark.shield.fill" : "checkmark.circle.fill")
                        }
                        Text(model.isApplying ? "Applying transaction…" : (needsOverride ? "Review risk & apply" : "Apply \(model.queue.count) change\(model.queue.count == 1 ? "" : "s")"))
                    }
                }
                .buttonStyle(AccentButtonStyle(color: needsOverride ? Theme.suspicious : Theme.accent, height: 52))
                .disabled(!canApply)
                .opacity(canApply ? 1 : 0.45)
                if !inspectionErrors.isEmpty {
                    Text("Remove packages that could not be inspected, or re-add their source and try again.").font(Theme.font(10.5, .medium)).foregroundStyle(Theme.blocked).multilineTextAlignment(.center)
                } else if riskBuckets.blocked.isEmpty && !model.queue.isEmpty && inspections.count == installActions.count && !needsOverride {
                    Text("Every install/update in this queue passed verification and is allowed by your current policy.").font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary).multilineTextAlignment(.center)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
    }

    private func actionColor(_ kind: PackageActionKind) -> Color {
        switch kind {
        case .install: return Theme.accent
        case .update: return Theme.cyan
        case .remove: return Theme.suspicious
        case .reinstall: return Theme.violet
        }
    }

    private func inspectQueuedPackages() async {
        guard !isLoading else { return }
        isLoading = true
        var newInspections: [String: PackageInspection] = [:]
        var errors: [String: String] = [:]
        for action in model.queue where action.kind != .remove {
            let result = await model.inspect(action.package)
            switch result {
            case .success(let inspection):
                newInspections[action.package.id] = inspection
            case .failure(let error):
                errors[action.package.id] = error.localizedDescription
            }
        }
        inspections = newInspections
        inspectionErrors = errors
        isLoading = false
    }

    private func apply(allowUnknown: Bool, allowSuspicious: Bool) {
        localError = nil
        Task {
            let ok = await model.applyQueue(allowUnknownOverride: allowUnknown, allowSuspiciousOverride: allowSuspicious)
            if ok {
                router.showQueue = false
            } else {
                localError = model.errorMessage ?? "The transaction was rejected"
                model.errorMessage = nil
            }
        }
    }
}

struct SummaryCell: View {
    let value: String
    let label: String
    let tint: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(Theme.font(23, .bold, rounded: true)).foregroundStyle(tint).contentTransition(.numericText())
            Text(label).font(Theme.font(10, .semibold)).foregroundStyle(Theme.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .glassCard(cornerRadius: 18, tint: tint)
    }
}
