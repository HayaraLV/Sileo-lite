import SwiftUI
import UIKit

private struct PendingActionConfirmation: Identifiable {
    let id = UUID()
    let kind: PackageActionKind
    let package: PackageRecord
    let inspection: PackageInspection
}

struct PackageDetailScreen: View {
    let package: PackageRecord
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var runtime: TweakRuntimeManager
    @EnvironmentObject private var remote: RemoteCallBridge
    @Environment(\.dismiss) private var dismiss

    @State private var inspection: PackageInspection?
    @State private var isInspecting = false
    @State private var inspectionError: String?
    @State private var showingCandidateReport = false
    @State private var pendingConfirmation: PendingActionConfirmation?
    @State private var showRemoveConfirmation = false
    @State private var draft: [String: String] = [:]
    @State private var draftVersion: String?
    @State private var localActionError: String?

    private var installed: InstalledPackage? { model.installedPackage(for: package.packageID) }
    private var updateCandidate: PackageRecord? { installed.flatMap { model.availableUpdate(for: $0) } }
    private var liveRecord: PackageRecord { model.package(for: package.id) ?? package }
    private var source: RepositorySource? { model.sources.first { $0.id == package.sourceID } }

    private var sourceTrustInfo: (TrustLevel, String) {
        guard let source else { return (.unknown, "The original repository was removed; trust cannot be re-evaluated") }
        return PackageVerifier.sourceTrust(source)
    }
    private var sourceTrust: TrustLevel { sourceTrustInfo.0 }

    private var activeInspection: PackageInspection? {
        guard let inspection, inspection.package.packageID == package.packageID else { return nil }
        if installed == nil { return inspection }
        if showingCandidateReport, inspection.package.version == updateCandidate?.version { return inspection }
        return nil
    }

    private var activeSecurity: SecurityReport? { activeInspection?.security ?? installed?.security }
    private var activeVerification: PackageVerificationReport? { activeInspection?.verification ?? installed?.verification }
    private var activeTrust: TrustLevel { activeInspection?.trust ?? installed?.security.trust ?? sourceTrust }
    private var activeManifest: TweakManifest? { activeInspection?.verification.manifest ?? installed?.manifest }
    private var isQueued: Bool { model.queue.contains { $0.package.packageID == package.packageID } }

    private var primary: (kind: PackageActionKind, record: PackageRecord, title: String, icon: String, color: Color) {
        if isQueued {
            return (.install, package, "Review queued action", "list.bullet.circle.fill", Theme.accent)
        }
        if let installed {
            if let updateCandidate {
                return (.update, updateCandidate, "Update to \(updateCandidate.version)", "arrow.up.circle.fill", Theme.accent)
            }
            let record = model.bestRecord(for: package.packageID) ?? package
            return (.remove, record, "Remove package", "trash.fill", Theme.danger)
        }
        return (.install, package, "Install · \(Int64(package.size).byteSizeText)", "arrow.down.circle.fill", Theme.accent)
    }

    private var compatibility: (ok: Bool, detail: String) {
        let snapshot = DeviceSnapshot.current()
        let os = PackageRuntimeSupport.osCompatible(minimum: package.minIOS ?? activeManifest?.minIOS, maximum: package.maxIOS, snapshot: snapshot)
        if !os.0 { return os }
        let arch = PackageRuntimeSupport.architectureCompatible(packageArchitecture: package.architecture, manifest: activeManifest, snapshot: snapshot)
        if !arch.0 { return arch }
        return (true, os.1)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                hero
                actionPanel
                if let error = localActionError ?? inspectionError {
                    NoticeBanner(title: "Action needs attention", message: error, icon: "exclamationmark.triangle.fill", tint: Theme.blocked)
                }
                if let installed {
                    runtimeCard(installed)
                    if !installed.manifest.config.isEmpty { configurationCard(installed) }
                } else {
                    runtimeAvailabilityCard
                }
                descriptionCard
                if !package.screenshots.isEmpty { screenshotsCard }
                securityCard
                compatibilityCard
                changelogAndHistoryCard
                informationCard
                footer
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 142)
        }
        .background(Color.clear)
        .navigationTitle(liveRecord.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .alert("Confirm with elevated risk?", isPresented: Binding(
            get: { pendingConfirmation != nil },
            set: { if !$0 { pendingConfirmation = nil } }
        ), presenting: pendingConfirmation) { confirmation in
            Button("Cancel", role: .cancel) { pendingConfirmation = nil }
            Button(confirmation.kind == .remove ? "Remove Anyway" : "Install Anyway", role: .destructive) {
                let allowUnknown = confirmation.inspection.trust == .unknown
                let allowSuspicious = confirmation.inspection.trust == .suspicious
                pendingConfirmation = nil
                execute(kind: confirmation.kind, record: confirmation.package, allowUnknown: allowUnknown, allowSuspicious: allowSuspicious)
            }
        } message: { confirmation in
            Text("\(confirmation.inspection.trust.title): \(confirmation.inspection.security.trustRationale)\n\nSecurity score \(confirmation.inspection.security.securityScore)/100 · Compatibility \(confirmation.inspection.security.compatibilityScore)/100. This is a risk assessment, not proof of safety. Nothing is installed until you confirm.")
        }
        .alert("Remove \(installed?.name ?? package.name)?", isPresented: $showRemoveConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                execute(kind: .remove, record: model.bestRecord(for: package.packageID) ?? package, allowUnknown: true, allowSuspicious: true)
            }
        } message: {
            Text("The tweak is stopped first. Its managed files are moved through an atomic transaction and removed from the installed set. Other installed packages that depend on it block removal.")
        }
        .task(id: package.id) {
            if installed == nil { await inspect(package) }
        }
        .task(id: installed?.version) {
            if let installed {
                draft = installed.configuration
                draftVersion = installed.version
                if updateCandidate == nil { showingCandidateReport = false }
            } else {
                draft = [:]
                draftVersion = nil
            }
        }
    }

    // MARK: - Hero and actions

    private var hero: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [Color(hex: "#1B2D5B"), Color(hex: "#141B33"), Color(hex: "#0D1320")],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Theme.accent.opacity(0.16)).frame(width: 190, height: 190).blur(radius: 18).offset(x: 60, y: -70)
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 1).frame(width: 150, height: 150).offset(x: 50, y: 36)
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 15) {
                    PackageIconView(name: package.name, identifier: package.packageID,
                                    urlString: updateCandidate?.iconURL ?? package.iconURL, size: 84)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 7) {
                            TrustBadge(trust: activeTrust)
                            if installed?.enabled == true {
                                TagPill(text: runtime.state(for: package.packageID, manifest: installed?.manifest ?? TweakManifest(id: package.packageID, name: package.name, version: package.version, author: "", summary: "", runtime: .javascript)).isRunning ? "Running" : "Enabled", icon: "bolt.fill", tint: Theme.cyan)
                            }
                        }
                        Text(package.name)
                            .font(Theme.font(27, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(package.authorDisplayName).font(Theme.font(13.5, .medium)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    TagPill(text: "v\(installed?.version ?? package.version)", icon: "tag.fill", tint: Theme.accent)
                    TagPill(text: package.section, icon: "square.grid.2x2", tint: Theme.violet)
                    if let minIOS = package.minIOS ?? activeManifest?.minIOS {
                        TagPill(text: "iOS \(minIOS)+", icon: "iphone", tint: Theme.cyan)
                    }
                }
                HStack(spacing: 7) {
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.textTertiary)
                    Text(package.sourceName).font(Theme.font(11.5, .semibold)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    Text("·").foregroundStyle(Theme.textTertiary)
                    Text(sourceTrust.title).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.trustColor(sourceTrust)).lineLimit(1)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(LinearGradient(colors: [Theme.accent.opacity(0.35), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.32), radius: 24, y: 12)
    }

    private var actionPanel: some View {
        VStack(spacing: 11) {
            Button {
                primaryAction()
            } label: {
                HStack(spacing: 9) {
                    if isInspecting || (model.isApplying && !isQueued) {
                        ProgressView().tint(Color(hex: "#07101C"))
                    } else {
                        Image(systemName: primary.icon)
                    }
                    Text(primary.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .buttonStyle(AccentButtonStyle(color: primary.color, height: 54))
            .disabled((isInspecting && !isQueued) || model.isApplying || (!compatibility.ok && !isQueued && primary.kind != .remove))
            .opacity((!compatibility.ok && !isQueued && primary.kind != .remove) ? 0.5 : 1)
            HStack(spacing: 10) {
                if installed != nil && !isQueued {
                    Button {
                        Task { await reinstallOrRemove(.reinstall) }
                    } label: {
                        Label("Reinstall", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.textPrimary, height: 44))
                    .disabled(model.isApplying)
                }
                if let updateCandidate, installed != nil, !isQueued {
                    Button {
                        inspectUpdate(candidate: updateCandidate)
                    } label: {
                        Label(isInspecting ? "Analyzing…" : "Inspect update", systemImage: "shield.lefthalf.filled")
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.cyan, height: 44))
                    .disabled(isInspecting)
                }
                if installed == nil && isInspecting {
                    HStack(spacing: 7) {
                        ProgressView().controlSize(.small).tint(Theme.accent)
                        Text("Downloading manifest and analyzing AST…").font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary)
                    }
                } else if !compatibility.ok {
                    Text(compatibility.detail).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.blocked).lineLimit(2)
                    Spacer()
                }
            }
        }
    }

    private func primaryAction() {
        localActionError = nil
        inspectionError = nil
        if isQueued {
            router.showQueue = true
            return
        }
        let descriptor = primary
        if descriptor.kind == .remove {
            showRemoveConfirmation = true
            return
        }
        if let manifest = activeManifest, !manifest.runtime.canInstall {
            localActionError = manifest.runtime.installSupport
            return
        }
        Task { await performWithInspection(kind: descriptor.kind, record: descriptor.record) }
    }

    private func reinstallOrRemove(_ kind: PackageActionKind) async {
        localActionError = nil
        let record = kind == .remove ? (model.bestRecord(for: package.packageID) ?? package) : (model.bestRecord(for: package.packageID) ?? package)
        if kind == .remove {
            showRemoveConfirmation = true
            return
        }
        await performWithInspection(kind: kind, record: record)
    }

    private func inspectUpdate(candidate: PackageRecord) {
        Task {
            await inspect(candidate)
            if let inspection, inspection.package.version == candidate.version,
               inspection.security.trust != .blocked {
                showingCandidateReport = true
            } else if let inspectionError {
                localActionError = inspectionError
            }
        }
    }

    private func inspect(_ record: PackageRecord) async {
        guard !isInspecting else { return }
        isInspecting = true
        inspectionError = nil
        let result = await model.inspect(record)
        isInspecting = false
        switch result {
        case .success(let value):
            inspection = value
        case .failure(let error):
            inspectionError = error.localizedDescription
        }
    }

    private func performWithInspection(kind: PackageActionKind, record: PackageRecord) async {
        if let manifest = inspection?.verification.manifest, inspection?.package.id == record.id, !manifest.runtime.canInstall {
            localActionError = manifest.runtime.installSupport
            return
        }
        if inspection == nil || inspection?.package.id != record.id {
            await inspect(record)
        }
        guard let current = inspection, current.package.id == record.id else { return }
        if current.trust == .blocked {
            localActionError = current.security.trustRationale
            return
        }
        if current.trust == .unknown || current.trust == .suspicious {
            if preferencesAllow(trust: current.trust) {
                execute(kind: kind, record: record, allowUnknown: current.trust == .unknown, allowSuspicious: current.trust == .suspicious)
            } else {
                pendingConfirmation = PendingActionConfirmation(kind: kind, package: record, inspection: current)
            }
            return
        }
        execute(kind: kind, record: record, allowUnknown: false, allowSuspicious: false)
    }

    private func preferencesAllow(trust: TrustLevel) -> Bool {
        let settings = SettingsStore.shared.settings
        if trust == .unknown { return settings.allowUnknownSources }
        if trust == .suspicious { return settings.allowSuspiciousPackages }
        return true
    }

    private func execute(kind: PackageActionKind, record: PackageRecord, allowUnknown: Bool, allowSuspicious: Bool) {
        Task {
            let ok = await model.perform(kind: kind, package: record,
                                         allowUnknownOverride: allowUnknown, allowSuspiciousOverride: allowSuspicious)
            if ok {
                if kind == .remove {
                    dismiss()
                } else {
                    showingCandidateReport = false
                    if let refreshed = model.inspections[record.id] { inspection = refreshed }
                }
            }
        }
    }

    // MARK: - Runtime

    private func runtimeCard(_ installed: InstalledPackage) -> some View {
        let state = runtime.state(for: installed.packageID, manifest: installed.manifest)
        return detailCard("Runtime", icon: "bolt.fill") {
            if installed.manifest.runtime == .javascript {
                HStack(spacing: 12) {
                    Image(systemName: "bolt.circle.fill").font(.system(size: 25)).foregroundStyle(stateColor(state))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.title).font(Theme.font(15, .semibold)).foregroundStyle(Theme.textPrimary)
                        Text("Runs in lara's JavaScriptCore runtime while Sileo-lite is active").font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(get: { installed.enabled }, set: { newValue in
                        Task { await model.setEnabled(newValue, for: installed) }
                    }))
                    .labelsHidden().tint(Theme.accent)
                    .disabled(model.isApplying)
                }
                if case .failed(let message) = state {
                    NoticeBanner(title: "Tweak failed to start", message: message, icon: "exclamationmark.triangle.fill", tint: Theme.blocked)
                }
                if remote.state != .connected {
                    NoticeBanner(title: "RemoteCall is not connected", message: "The package is installed and its configuration is kept. Enabling execution requires Kernel R/W and a live SpringBoard RemoteCall connection in System.", icon: "link.badge.plus", tint: Theme.warning)
                }
                if !installed.enabled && state != .stopped {
                    // Failure/unsupported state remains visible until the user retries.
                    Text(state.title).font(Theme.font(11, .medium)).foregroundStyle(Theme.textTertiary)
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "archivebox.fill").font(.system(size: 20)).foregroundStyle(Theme.violet)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(installed.manifest.runtime.title).font(Theme.font(14.5, .semibold)).foregroundStyle(Theme.textPrimary)
                        Text(installed.manifest.runtime.installSupport).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(4)
                    }
                }
            }
        }
    }

    private func stateColor(_ state: TweakRuntimeState) -> Color {
        switch state {
        case .running: return Theme.accent
        case .starting: return Theme.cyan
        case .failed: return Theme.blocked
        case .unsupported: return Theme.unknown
        case .storedOnly: return Theme.violet
        case .stopped: return Theme.textTertiary
        }
    }

    private var runtimeAvailabilityCard: some View {
        detailCard("Runtime compatibility", icon: "bolt.fill") {
            HStack(spacing: 13) {
                Image(systemName: runtimeIcon).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.accent)
                    .frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.accent.opacity(0.11)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(activeManifest?.runtime.title ?? package.runtimeHint ?? "Determined by manifest verification")
                        .font(Theme.font(15, .semibold)).foregroundStyle(Theme.textPrimary)
                    Text(activeManifest?.runtime.installSupport ?? "Sileo-lite verifies SileoLite/manifest.json before installation and only installs JavaScript, app-local resources, or app-local configuration. Dynamic libraries, SpringBoard extensions and unknown runtimes are blocked.")
                        .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
                }
            }
        }
    }

    private var runtimeIcon: String {
        switch activeManifest?.runtime ?? .unknown {
        case .javascript: return "curlybraces"
        case .resourceOnly: return "folder.fill"
        case .configuration: return "slider.horizontal.3"
        default: return "exclamationmark.triangle.fill"
        }
    }

    // MARK: - Configuration

    private func configurationCard(_ installed: InstalledPackage) -> some View {
        detailCard("Configuration", icon: "slider.horizontal.3") {
            VStack(alignment: .leading, spacing: 15) {
                ForEach(installed.manifest.config) { field in
                    ConfigFieldControl(field: field, value: Binding(
                        get: { draft[field.key] ?? installed.configuration[field.key] ?? field.defaultValue },
                        set: { draft[field.key] = $0 }
                    ))
                    if field.id != installed.manifest.config.last?.id { DividerLine() }
                }
                HStack(spacing: 10) {
                    Button {
                        Task { _ = await model.saveConfiguration(draft, for: installed) }
                    } label: {
                        Label("Save configuration", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(AccentButtonStyle(color: Theme.accent, height: 44))
                    .disabled(draft == installed.configuration || model.isApplying)
                    .opacity(draft == installed.configuration ? 0.55 : 1)
                    Button {
                        Task {
                            if await model.resetConfiguration(for: installed),
                               let refreshed = model.installedPackage(for: installed.packageID) {
                                draft = refreshed.configuration
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.textSecondary, height: 44))
                    .frame(width: 58)
                    .accessibilityLabel("Reset configuration")
                }
                Text(model.runtime.state(for: installed.packageID, manifest: installed.manifest).isRunning ? "Saving restarts this running tweak with the new values." : "Values are validated against the manifest. They are injected into the JavaScript runtime when the tweak starts.")
                    .font(Theme.font(11, .medium)).foregroundStyle(Theme.textTertiary).lineSpacing(2)
            }
        }
    }

    // MARK: - Content cards

    private var descriptionCard: some View {
        detailCard("About", icon: "text.alignleft") {
            Text(package.details.isEmpty ? package.summary : package.details)
                .font(Theme.font(14.5, .regular))
                .foregroundStyle(Theme.textPrimary.opacity(0.9))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if !package.tags.isEmpty {
                FlowLayout(spacing: 7) {
                    ForEach(package.tags, id: \.self) { tag in
                        TagPill(text: tag, tint: Theme.violet)
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var screenshotsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Screenshots", icon: "photo.on.rectangle.angled")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(package.screenshots, id: \.self) { screenshot in
                        AsyncImage(url: URL(string: screenshot)) { phase in
                            if case .success(let image) = phase {
                                image.resizable().scaledToFill()
                            } else {
                                ZStack {
                                    Theme.surfaceRaised
                                    Image(systemName: "photo").font(.system(size: 24)).foregroundStyle(Theme.textTertiary)
                                }
                            }
                        }
                        .frame(width: 236, height: 148)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
    }

    // MARK: - Security

    private var securityCard: some View {
        detailCard("Security & sandbox", icon: "shield.lefthalf.filled") {
            VStack(alignment: .leading, spacing: 16) {
                if let security = activeSecurity, let verification = activeVerification {
                    HStack(spacing: 14) {
                        ScoreRing(value: security.securityScore, caption: "Security", tint: Theme.trustColor(activeTrust), size: 86)
                        ScoreRing(value: security.compatibilityScore, caption: "Compatibility", tint: Theme.accent, size: 86)
                        VStack(alignment: .leading, spacing: 6) {
                            TrustBadge(trust: activeTrust)
                            Text(security.confidence.title + " confidence").font(Theme.font(11.5, .semibold)).foregroundStyle(Theme.textSecondary)
                            Text(security.staticStatus).font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(security.trustRationale.isEmpty ? security.summary : security.trustRationale)
                        .font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if installed != nil, updateCandidate != nil {
                        Button {
                            if showingCandidateReport {
                                showingCandidateReport = false
                            } else if let candidate = updateCandidate {
                                inspectUpdate(candidate: candidate)
                            }
                        } label: {
                            Label(showingCandidateReport ? "Showing update \(activeInspection?.package.version ?? "") · Show installed" : "Inspect update \(updateCandidate?.version ?? "")", systemImage: "shield.lefthalf.filled")
                        }
                        .buttonStyle(SecondaryButtonStyle(tint: Theme.cyan, height: 41))
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                        SecurityFact(icon: "arrow.clockwise.circle", title: "Potential respring", value: security.potentialRespring.title, tint: Theme.cyan)
                        SecurityFact(icon: "memorychip", title: "Kernel risk", value: security.kernelRisk.title, tint: security.kernelRisk == .high ? Theme.blocked : Theme.accent)
                        SecurityFact(icon: "checklist", title: "Static analysis", value: security.staticStatus, tint: Theme.violet)
                        SecurityFact(icon: "lock.shield", title: "Repository", value: verification.signatureSummary.lowercased().contains("verified") ? "Signature verified" : "No verified signature", tint: activeTrust == .verified ? Theme.accent : Theme.unknown)
                    }
                    if !security.detectedAPIs.isEmpty || !security.requiredPermissions.isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            if !security.requiredPermissions.isEmpty {
                                Text("REQUESTED CAPABILITIES").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                                FlowLayout(spacing: 6) {
                                    ForEach(security.requiredPermissions, id: \.self) { item in
                                        TagPill(text: item, icon: "key.fill", tint: item.hasPrefix("unavailable") || item == "vfs-write" ? Theme.blocked : Theme.violet)
                                    }
                                }
                            }
                            if !security.detectedAPIs.isEmpty {
                                Text("DETECTED BRIDGE APIS").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                                FlowLayout(spacing: 6) {
                                    ForEach(security.detectedAPIs, id: \.self) { api in
                                        Text(api).font(.system(size: 10.5, weight: .medium, design: .monospaced)).foregroundStyle(Theme.cyan)
                                            .padding(.horizontal, 8).padding(.vertical, 4.5)
                                            .background(Capsule().fill(Theme.cyan.opacity(0.09)))
                                    }
                                }
                            }
                        }
                    }
                    DividerLine()
                    if let simulation = security.runtimeSimulation {
                        SimulationView(simulation: simulation)
                    } else if activeInspection?.verification.manifest?.runtime == .javascript || installed?.manifest.runtime == .javascript {
                        NoticeBanner(title: "Runtime simulation not yet run", message: "Enable runtime simulation in Settings, then inspect a JavaScript package. The sandbox has mocked APIs only and never executes system operations.", icon: "play.circle", tint: Theme.unknown)
                    }
                    if !security.findings.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("FINDINGS · \(security.findings.count)").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                            ForEach(security.findings) { finding in
                                FindingRow(finding: finding)
                            }
                        }
                    } else if security.staticStatus == "Complete" {
                        NoticeBanner(title: "No matching patterns", message: "The AST pass and the mocked simulation did not flag a risk pattern. Static analysis is not an antivirus and cannot prove a package safe.", icon: "checkmark.shield", tint: Theme.cyan)
                    }
                    DividerLine()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("VERIFICATION CHECKS").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                        ForEach(verification.checks) { check in VerificationCheckRow(check: check) }
                    }
                    Text("Static AST analysis and mocked JavaScriptCore simulation are distinct. Simulation mocks have no RemoteCall, libkrw, VFS or OS bridge. Kernel-risk and respring values are assessments; unknown means the available evidence does not justify a stronger claim.")
                        .font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary).lineSpacing(2)
                } else if isInspecting {
                    LoadingSkeletonView()
                    LoadingSkeletonView()
                } else if let installed, activeSecurity != nil {
                    Text(installed.security.summary).font(Theme.font(13, .medium)).foregroundStyle(Theme.textSecondary)
                } else {
                    VStack(spacing: 13) {
                        Image(systemName: "shield.lefthalf.filled").font(.system(size: 28)).foregroundStyle(Theme.accent)
                        Text("Not analyzed yet").font(Theme.font(16, .semibold)).foregroundStyle(Theme.textPrimary)
                        Text("Download the artifact and verify SHA-256, archive structure, manifest, compatibility, signatures, and the JavaScript AST. Nothing executes against the system during inspection.")
                            .font(Theme.font(12, .medium)).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center).lineSpacing(2)
                        Button {
                            let record = showingCandidateReport ? (updateCandidate ?? package) : package
                            Task { await inspect(record) }
                        } label: {
                            Label("Analyze package", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(SecondaryButtonStyle(tint: Theme.accent, height: 42))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - Compatibility and metadata

    private var compatibilityCard: some View {
        detailCard("Compatibility & dependencies", icon: "puzzlepiece.extension.fill") {
            VStack(alignment: .leading, spacing: 13) {
                NoticeBanner(title: compatibility.ok ? "Compatible with this environment" : "Incompatible with this environment",
                             message: compatibility.detail, icon: compatibility.ok ? "checkmark.circle.fill" : "xmark.octagon.fill",
                             tint: compatibility.ok ? Theme.accent : Theme.blocked)
                InfoLine(label: "Architecture", value: package.architecture)
                InfoLine(label: "Minimum iOS", value: package.minIOS ?? activeManifest?.minIOS ?? "Not declared")
                InfoLine(label: "Package size", value: package.size > 0 ? Int64(package.size).byteSizeText : "Declared by archive")
                InfoLine(label: "Installed size", value: package.installedSize > 0 ? Int64(package.installedSize).byteSizeText : "Not declared")
                if !package.dependencies.isEmpty {
                    DividerLine()
                    Text("DEPENDS").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                    ForEach(package.dependencies, id: \.display) { requirement in
                        DependencyRow(requirement: requirement, status: dependencyStatus(requirement))
                    }
                } else {
                    InfoLine(label: "Dependencies", value: "None declared")
                }
                if !package.conflicts.isEmpty {
                    DividerLine()
                    Text("CONFLICTS").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                    Text(package.conflicts.map(\.display).joined(separator: ", "))
                        .font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary)
                }
                if !package.provides.isEmpty {
                    Text("PROVIDES").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                    Text(package.provides.map(\.display).joined(separator: ", "))
                        .font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary)
                }
                NoticeBanner(title: "No dpkg execution", message: "Dependencies are resolved by Sileo-lite's own engine. Package archives are parsed as data containers, and maintainer scripts are never executed. Unsupported firmware/runtime requirements prevent installation.", icon: "terminal", tint: Theme.unknown)
            }
        }
    }

    private func dependencyStatus(_ requirement: DependencyRequirement) -> DependencyRow.Status {
        let snapshot = DeviceSnapshot.current()
        var missingVersion = false
        for atom in requirement.alternatives {
            if atom.name == "firmware" || atom.name == "ios" {
                if atom.constraints.allSatisfy({ $0.allows(snapshot.numericOSVersion) }) {
                    return .satisfied("firmware \(snapshot.numericOSVersion)")
                }
                missingVersion = true; continue
            }
            if atom.name == "sileo-lite" {
                if atom.constraints.allSatisfy({ $0.allows(snapshot.appVersion) }) { return .satisfied("Sileo-lite \(snapshot.appVersion)") }
                missingVersion = true; continue
            }
            if let installed = model.installedPackage(for: atom.name) {
                if atom.constraints.allSatisfy({ $0.allows(installed.version) }) { return .satisfied("installed \(installed.version)") }
                missingVersion = true
            } else if let record = model.bestRecord(for: atom.name) {
                if atom.constraints.allSatisfy({ $0.allows(record.version) }) { return .available("\(record.version) in catalog") }
                missingVersion = true
            } else if model.installed.contains(where: { package in
                package.provides.contains { $0.name == atom.name }
            }) {
                return .satisfied("provided by installed package")
            }
        }
        return missingVersion ? .versionConflict : .missing
    }

    private var changelogAndHistoryCard: some View {
        detailCard("Versions & changelog", icon: "clock.arrow.circlepath") {
            VStack(alignment: .leading, spacing: 13) {
                if !package.changelog.isEmpty {
                    Text("WHAT'S NEW").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                    Text(package.changelog).font(Theme.font(13, .medium)).foregroundStyle(Theme.textPrimary.opacity(0.88)).lineSpacing(3)
                    DividerLine()
                }
                let catalogVersions = model.catalog.filter { $0.packageID == package.packageID }
                let latest = catalogVersions.max { DebVersion.compare($0.version, $1.version) < 0 }
                let entries = historyEntries(catalog: catalogVersions, latest: latest)
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    HStack(alignment: .top, spacing: 11) {
                        VStack(spacing: 0) {
                            Circle().fill(entry.installedHere ? Theme.accent : Theme.textTertiary).frame(width: 8, height: 8)
                            if index < entries.count - 1 {
                                Rectangle().fill(Theme.hairline).frame(width: 1).frame(maxHeight: .infinity)
                            }
                        }
                        .frame(width: 10)
                        .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 7) {
                                Text("v\(entry.version)").font(Theme.font(14, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                                if entry.isLatest { TagPill(text: "Latest", tint: Theme.accent) }
                                if entry.installedHere { TagPill(text: "Installed", icon: "checkmark", tint: Theme.cyan) }
                            }
                            Text(entry.subtitle).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if entries.count <= 1 {
                    Text(catalogVersions.count <= 1 ? "The connected index currently publishes one version of this package. Older versions will appear here when metadata includes them." : "Version history uses records visible in the connected indexes.")
                        .font(Theme.font(11, .medium)).foregroundStyle(Theme.textTertiary).lineSpacing(2)
                }
            }
        }
    }

    private struct VersionEntry: Identifiable {
        let id: String
        let version: String
        let subtitle: String
        let isLatest: Bool
        let installedHere: Bool
    }

    private func historyEntries(catalog: [PackageRecord], latest: PackageRecord?) -> [VersionEntry] {
        var seen = Set<String>()
        var result: [VersionEntry] = []
        for record in catalog.sorted(by: { DebVersion.compare($0.version, $1.version) > 0 }) where seen.insert(record.version).inserted {
            let date = record.publishedAt.map { $0.shortDateTime } ?? "Indexed \(record.indexedAt.shortDateTime)"
            result.append(VersionEntry(id: record.id + record.version, version: record.version,
                                       subtitle: "\(record.sourceName) · \(date)",
                                       isLatest: latest?.version == record.version,
                                       installedHere: installed?.version == record.version))
        }
        if let installed, seen.insert(installed.version).inserted {
            result.append(VersionEntry(id: "installed-" + installed.version, version: installed.version,
                                       subtitle: "Installed \(installed.updatedAt.shortDateTime) · \(installed.sourceName)",
                                       isLatest: latest?.version == installed.version || latest == nil,
                                       installedHere: true))
        }
        return result.sorted { DebVersion.compare($0.version, $1.version) > 0 }
    }

    private var informationCard: some View {
        detailCard("Package information", icon: "info.circle") {
            VStack(alignment: .leading, spacing: 11) {
                InfoLine(label: "Identifier", value: package.packageID, monospaced: true)
                InfoLine(label: "Version", value: installed?.version ?? package.version)
                InfoLine(label: "Author", value: package.authorDisplayName)
                if !package.maintainer.isEmpty { InfoLine(label: "Maintainer", value: package.maintainer) }
                InfoLine(label: "Section", value: package.section)
                InfoLine(label: "Repository", value: package.sourceURL)
                InfoLine(label: "SHA-256", value: activeVerification?.sha256 ?? installed?.archiveSHA256 ?? package.sha256, monospaced: true)
                if let publishedAt = package.publishedAt { InfoLine(label: "Published", value: publishedAt.shortDateTime) }
                InfoLine(label: "Signature", value: activeVerification?.signatureSummary ?? "No verification report yet")
                InfoLine(label: "Source trust", value: sourceTrustInfo.1)
                if let homepage = package.homepage, let url = URL(string: homepage), url.scheme?.lowercased() == "https" {
                    Link(destination: url) {
                        HStack(spacing: 6) {
                            Image(systemName: "safari.fill")
                            Text("Open homepage on the web")
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold))
                        }
                        .font(Theme.font(13, .semibold)).foregroundStyle(Theme.accent)
                        .padding(.top, 3)
                    }
                }
                Text("Select identifiers and hashes to copy them.")
                    .font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.shield.fill").foregroundStyle(Theme.textTertiary)
            Text("Installed payloads stay in Sileo-lite's managed container. System effects are possible only through an explicitly enabled JavaScript tweak and the real RemoteCall session; no native injection is claimed.")
                .font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary).multilineTextAlignment(.center).lineSpacing(2)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 15).padding(.top, 5)
    }

    private func detailCard<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            IconRowLabel(icon: icon, title: title, tint: Theme.accent)
                .font(Theme.font(16, .bold, rounded: true))
            DividerLine().opacity(0.7)
            content()
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 24)
    }
}

struct InfoLine: View {
    let label: String
    let value: String
    var monospaced: Bool = false
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label).font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary).frame(width: 102, alignment: .leading)
            Spacer(minLength: 0)
            Text(value)
                .font(monospaced ? .system(size: 11, weight: .medium, design: .monospaced) : Theme.font(12.5, .semibold))
                .foregroundStyle(Theme.textPrimary.opacity(0.9))
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct SecurityFact: View {
    let icon: String
    let title: String
    let value: String
    var tint: Color = Theme.accent
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(Theme.font(9.5, .bold)).tracking(0.8).foregroundStyle(Theme.textTertiary).lineLimit(1)
            }
            Text(value).font(Theme.font(12.5, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white.opacity(0.045)))
    }
}

struct FindingRow: View {
    let finding: SecurityFinding
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 9) {
                Circle().fill(Theme.severityColor(finding.severity)).frame(width: 7, height: 7).padding(.top, 5)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(finding.severity.title).font(Theme.font(9.5, .bold)).tracking(0.6).foregroundStyle(Theme.severityColor(finding.severity))
                        Text("· \(finding.category)").font(Theme.font(10, .medium)).foregroundStyle(Theme.textTertiary).lineLimit(1)
                        Spacer(minLength: 0)
                        if let line = finding.line { Text("L\(line)").font(.system(size: 9.5, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.textTertiary) }
                    }
                    Text(finding.title).font(Theme.font(13, .semibold)).foregroundStyle(Theme.textPrimary)
                    Text(finding.detail).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    if let evidence = finding.evidence {
                        Text(evidence).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.cyan.opacity(0.9)).lineLimit(3)
                            .padding(.horizontal, 8).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.24)))
                    }
                    Text("Confidence: \(finding.confidence.title)").font(Theme.font(9.5, .medium)).foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.severityColor(finding.severity).opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Theme.severityColor(finding.severity).opacity(0.1), lineWidth: 1))
    }
}

struct VerificationCheckRow: View {
    let check: VerificationCheck
    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(color).frame(width: 16).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(check.title).font(Theme.font(12, .semibold)).foregroundStyle(Theme.textPrimary)
                Text(check.detail).font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
    private var color: Color {
        switch check.status {
        case .passed: return Theme.accent
        case .warning: return Theme.warning
        case .failed: return Theme.blocked
        case .skipped: return Theme.textTertiary
        }
    }
    private var symbol: String {
        switch check.status {
        case .passed: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.octagon.fill"
        case .skipped: return "minus.circle"
        }
    }
}

struct SimulationView: View {
    let simulation: SandboxSimulationResult
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: simulationIcon).foregroundStyle(simulationColor)
                Text("Runtime simulation").font(Theme.font(14, .semibold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                TagPill(text: simulation.status, tint: simulationColor)
            }
            Text(simulation.isolationNote).font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
            HStack(spacing: 14) {
                SimulationMetric(value: "\(simulation.durationMilliseconds) ms", label: "duration")
                SimulationMetric(value: "\(simulation.apiCalls.values.reduce(0, +))", label: "mock calls")
                SimulationMetric(value: "\(simulation.timersCreated)", label: "timers")
                Spacer()
            }
            if !simulation.errors.isEmpty {
                ForEach(simulation.errors.prefix(4), id: \.self) { error in
                    Text(error).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.blocked)
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.blocked.opacity(0.08)))
                }
            }
            if !simulation.logs.isEmpty {
                Text("OUTPUT").font(Theme.font(9.5, .bold)).tracking(1.2).foregroundStyle(Theme.textTertiary)
                ForEach(Array(simulation.logs.prefix(6).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.textSecondary).lineLimit(2)
                }
            }
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.cyan.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Theme.cyan.opacity(0.14), lineWidth: 1))
    }
    private var simulationIcon: String {
        switch simulation.status {
        case "completed": return "play.circle.fill"
        case "stepLimitExceeded": return "timer"
        case "policyDenied": return "hand.raised.fill"
        default: return "exclamationmark.triangle.fill"
        }
    }
    private var simulationColor: Color {
        switch simulation.status {
        case "completed": return Theme.cyan
        case "stepLimitExceeded", "policyDenied": return Theme.suspicious
        default: return Theme.blocked
        }
    }
}

struct SimulationMetric: View {
    let value: String
    let label: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(Theme.font(11.5, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
            Text(label).font(Theme.font(9.5, .medium)).foregroundStyle(Theme.textTertiary)
        }
    }
}

struct DependencyRow: View {
    enum Status {
        case satisfied(String)
        case available(String)
        case missing
        case versionConflict
    }
    let requirement: DependencyRequirement
    let status: Status

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(color).frame(width: 16).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(requirement.display).font(Theme.font(12.5, .semibold)).foregroundStyle(Theme.textPrimary)
                Text(detail).font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }
    private var icon: String {
        switch status {
        case .satisfied: return "checkmark.circle.fill"
        case .available: return "arrow.down.circle.fill"
        case .missing, .versionConflict: return "xmark.octagon.fill"
        }
    }
    private var color: Color {
        switch status {
        case .satisfied: return Theme.accent
        case .available: return Theme.cyan
        case .missing, .versionConflict: return Theme.blocked
        }
    }
    private var detail: String {
        switch status {
        case .satisfied(let value): return "Satisfied by \(value)"
        case .available(let value): return "Available: \(value)"
        case .missing: return "Missing — installation will be refused or resolved by another index"
        case .versionConflict: return "A provider exists but does not satisfy the version constraint"
        }
    }
}

struct ConfigFieldControl: View {
    let field: ConfigField
    @Binding var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(field.title).font(Theme.font(13, .semibold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                if field.type == .toggle {
                    Text(value == "true" ? "On" : "Off").font(Theme.font(11, .semibold)).foregroundStyle(value == "true" ? Theme.accent : Theme.textSecondary)
                } else if field.type == .color {
                    Circle().fill(Color(hex: value)).frame(width: 18, height: 18).overlay(Circle().strokeBorder(Color.white.opacity(0.25)))
                }
            }
            switch field.type {
            case .toggle:
                Toggle("", isOn: Binding(get: { value.lowercased() == "true" || value == "1" }, set: { value = $0 ? "true" : "false" }))
                    .labelsHidden().tint(Theme.accent)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            case .slider:
                VStack(spacing: 5) {
                    Slider(value: Binding(get: { Double(value) ?? field.minimum ?? 0 }, set: { value = formatNumber($0) }),
                           in: (field.minimum ?? 0)...(field.maximum ?? 100),
                           step: field.step ?? 0.1)
                        .tint(Theme.accent)
                    HStack {
                        Text(formatNumber(field.minimum ?? 0))
                        Spacer()
                        Text(value).foregroundStyle(Theme.accent)
                        Spacer()
                        Text(formatNumber(field.maximum ?? 100))
                    }
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced)).foregroundStyle(Theme.textTertiary)
                }
            case .color:
                HStack(spacing: 10) {
                    TextField("#RRGGBB", text: $value)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .padding(.horizontal, 12).frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceRaised))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline, lineWidth: 1))
                    ColorPicker("", selection: Binding(get: { Color(hex: value) }, set: { value = $0.hexString ?? value }), supportsOpacity: false)
                        .labelsHidden()
                }
            case .picker:
                Picker("", selection: $value) {
                    ForEach(field.options ?? [value], id: \.self) { option in
                        Text(option).tag(option)
                    }
                }
                .pickerStyle(.menu).tint(Theme.accent)
                .frame(maxWidth: .infinity, alignment: .trailing)
            case .text, .number:
                TextField("Value", text: $value)
                    .font(Theme.font(13, .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .keyboardType(field.type == .number ? .decimalPad : .default)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 12).frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.hairline, lineWidth: 1))
            }
        }
    }

    private func formatNumber(_ value: Double) -> String {
        if value.rounded() == value { return String(Int(value)) }
        return String(format: "%.2f", value)
    }
}

extension Color {
    var hexString: String? {
        let uiColor = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}
