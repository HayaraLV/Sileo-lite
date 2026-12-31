import SwiftUI

struct SystemScreen: View {
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ENGINE & OBSERVABILITY").font(Theme.font(10.5, .bold)).tracking(1.6).foregroundStyle(Theme.accent)
                        Text("System").font(Theme.font(35, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                    }
                    Spacer()
                    NavigationLink {
                        SettingsScreen()
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(Theme.surfaceRaised.opacity(0.9)))
                            .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(PressScaleStyle())
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 14)
                HStack(spacing: 4) {
                    ForEach(SystemSection.allCases) { section in
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { router.systemSection = section }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: section == .diagnostics ? "stethoscope" : "terminal.fill")
                                Text(section.rawValue)
                            }
                            .font(Theme.font(13.5, .semibold, rounded: true))
                            .foregroundStyle(router.systemSection == section ? Color(hex: "#07101C") : Theme.textSecondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 11)
                            .background {
                                if router.systemSection == section {
                                    RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.accent)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 19, style: .continuous).fill(Color.white.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
                .padding(.horizontal, 20)
                if router.systemSection == .diagnostics {
                    DiagnosticsContent()
                } else {
                    LogsContent()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct DiagnosticsContent: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var kernel: KernelRWBridge
    @EnvironmentObject private var remote: RemoteCallBridge
    @EnvironmentObject private var runtime: TweakRuntimeManager
    @EnvironmentObject private var diagnostics: DiagnosticsCenter
    @EnvironmentObject private var preferences: SettingsStore
    @State private var runningChecks = false
    @State private var refreshRotation = 0.0

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                engineConsole
                checkHeader
                if diagnostics.snapshot.checks.isEmpty {
                    LoadingSkeletonList(count: 4)
                } else {
                    VStack(spacing: 11) {
                        ForEach(diagnostics.snapshot.checks) { check in
                            DiagnosticCheckCard(check: check)
                        }
                    }
                }
                NoticeBanner(title: "Reported, not assumed",
                             message: "A check is marked Ready only from the corresponding live subsystem state. In the simulator, kernel R/W, RemoteCall and device JavaScript execution are explicitly Unavailable. The sandbox is a mocked JavaScriptCore context, not a security boundary against native exploits.",
                             icon: "checkmark.shield", tint: Theme.unknown)
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 140)
        }
        .task {
            if diagnostics.snapshot.checks.isEmpty { await model.refreshDiagnostics(verifyRemote: false) }
        }
    }

    private var engineConsole: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.accent.opacity(0.3), Theme.violet.opacity(0.23)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "cpu").font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.accent)
                }
                .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text(kernel.isDeviceRuntime ? (kernel.state == .ready ? "Runtime online" : kernel.state == .profileMissing ? "Signed profile missing" : "Execution console") : "Simulator preview")
                        .font(Theme.font(19, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                    Text(kernel.isDeviceRuntime ? "lara libkrw + libkrw RemoteCall / JavaScriptCore" : "Device exploit code is excluded from this target by design.")
                        .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            VStack(spacing: 9) {
                EngineChainRow(title: "Kernel R/W", subtitle: kernel.state == .ready ? "libkrw ready" : kernel.state.title, ready: kernel.state == .ready, active: kernel.state == .initializing)
                EngineChainRow(title: "RemoteCall", subtitle: remote.state == .connected ? "SpringBoard pid \(remote.sessionPID)" : remote.state.title, ready: remote.state == .connected, active: remote.state == .initializing)
                EngineChainRow(title: "Tweak Runtime", subtitle: jsSummary, ready: jsSummaryReady, active: false)
            }
            if kernel.state == .initializing {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.07))
                        Capsule().fill(Theme.accentGradient).frame(width: max(8, proxy.size.width * kernel.progress))
                    }
                }.frame(height: 4)
                Text(kernel.statusMessage.isEmpty ? "Running signed-profile exploit stages…" : kernel.statusMessage)
                    .font(Theme.font(11, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(2)
            }
            if case .failed(let message) = kernel.state {
                NoticeBanner(title: "Kernel R/W error", message: message, icon: "exclamationmark.triangle.fill", tint: Theme.blocked)
            }
            if case .failed(let message) = remote.state {
                NoticeBanner(title: "RemoteCall error", message: message, icon: "exclamationmark.triangle.fill", tint: Theme.blocked)
            }
            profileSummary
            DividerLine()
            VStack(alignment: .leading, spacing: 10) {
                if !kernel.isDeviceRuntime {
                    Text("Kernel R/W and RemoteCall are unavailable in the simulator. This preview does not pretend they are connected.")
                        .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
                }
                Button {
                    Task { await model.initializeKernel() }
                } label: {
                    Label(kernel.state == .initializing ? "Initializing Kernel R/W…" : (kernel.state == .ready ? "Kernel R/W ready" : "Initialize Kernel R/W"), systemImage: "bolt.shield.fill")
                }
                .buttonStyle(AccentButtonStyle(color: Theme.accent, height: 48))
                .disabled(!kernel.isDeviceRuntime || kernel.state == .ready || kernel.state == .initializing)
                .opacity((kernel.state == .ready || kernel.state == .initializing || !kernel.isDeviceRuntime) ? 0.55 : 1)
                HStack(spacing: 9) {
                    Button {
                        Task { await model.refreshSignedProfile() }
                    } label: {
                        Label("Prepare / refresh signed profile", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.textPrimary, height: 44))
                }
                if kernel.state == .ready {
                    HStack(spacing: 9) {
                        if remote.state == .connected {
                            Button { Task { await model.refreshDiagnostics(verifyRemote: true) } } label: { Label("Health check", systemImage: "waveform.path.ecg") }
                                .buttonStyle(SecondaryButtonStyle(tint: Theme.cyan, height: 44))
                            Button { Task { await model.recoverRemote() } } label: { Label("Recover", systemImage: "arrow.clockwise") }
                                .buttonStyle(SecondaryButtonStyle(tint: Theme.warning, height: 44))
                            Button { Task { await model.disconnectRemote() } } label: { Label("Release", systemImage: "link.badge.plus") }
                                .buttonStyle(SecondaryButtonStyle(tint: Theme.textSecondary, height: 44))
                        } else if remote.state == .initializing {
                            HStack(spacing: 8) { ProgressView().tint(Theme.accent); Text("Attaching to SpringBoard…").font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary) }
                                .frame(maxWidth: .infinity, minHeight: 44)
                        } else {
                            Button { Task { await model.connectRemote() } } label: { Label("Connect RemoteCall", systemImage: "link") }
                                .buttonStyle(AccentButtonStyle(color: Theme.cyan, height: 44))
                        }
                    }
                }
                if kernel.state == .ready {
                    Button {
                        router.showRespringConfirmation = true
                    } label: {
                        Label("Respring…", systemImage: "arrow.triangle.2.circlepath.circle")
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.textPrimary, height: 42))
                    .disabled(!kernel.isDeviceRuntime)
                    .opacity(kernel.isDeviceRuntime ? 1 : 0.45)
                }
            }
            Text("Initialization calls lara's real ds_run() / RemoteProfileUpdater. No success state is synthesized. Without a matching signed profile, Apple Neural Engine backend, or planned target session, the operation fails visibly.")
                .font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary).lineSpacing(2)
        }
        .padding(18)
        .glassCard(cornerRadius: 26, tint: Theme.accent, highlighted: kernel.state == .ready)
    }

    private var profileSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                Image(systemName: kernel.profileSigned ? "checkmark.seal.fill" : "person.crop.circle.badge.exclamationmark")
                    .foregroundStyle(kernel.profileSigned ? Theme.accent : Theme.warning)
                Text(kernel.profileSigned ? "Signed offsets profile loaded" : "Signed offsets profile unavailable")
                    .font(Theme.font(12.5, .semibold)).foregroundStyle(Theme.textPrimary)
                Spacer()
                if kernel.state == .ready {
                    Text(String(format: "0x%llx", kernel.kernelBase)).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(Theme.cyan)
                }
            }
            Text("Machine \(kernel.machine.isEmpty ? "—" : kernel.machine) · build \(kernel.build.isEmpty ? "—" : kernel.build)")
                .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.textSecondary)
            Text(kernel.refreshState).font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textTertiary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    private var jsSummary: String {
        let js = model.installed.filter { $0.manifest.runtime == .javascript }
        let running = js.filter { runtime.state(for: $0.packageID, manifest: $0.manifest).isRunning }.count
        return js.isEmpty ? "No JavaScript packages" : "\(running) running / \(js.count) installed"
    }
    private var jsSummaryReady: Bool { model.installed.contains { runtime.state(for: $0.packageID, manifest: $0.manifest).isRunning } }

    private var checkHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Subsystem checks").font(Theme.font(20, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                Text(diagnostics.snapshot.generatedAt == Date(timeIntervalSince1970: 0) ? "Not run" : "Updated \(diagnostics.snapshot.generatedAt.compactRelative)")
                    .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button {
                guard !runningChecks else { return }
                runningChecks = true
                Task {
                    await model.refreshDiagnostics(verifyRemote: true)
                    runningChecks = false
                }
            } label: {
                HStack(spacing: 6) {
                    if runningChecks { ProgressView().controlSize(.small).tint(Theme.accent) }
                    else { Image(systemName: "play.circle.fill") }
                    Text(runningChecks ? "Checking…" : "Run checks")
                }
                .font(Theme.font(12.5, .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 13).padding(.vertical, 9)
                .background(Capsule().fill(Theme.accent.opacity(0.11)))
                .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.22), lineWidth: 1))
            }
            .buttonStyle(PressScaleStyle())
        }
    }
}

struct EngineChainRow: View {
    let title: String
    let subtitle: String
    let ready: Bool
    let active: Bool
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill((ready ? Theme.accent : (active ? Theme.warning : Theme.textTertiary)).opacity(0.14)).frame(width: 25, height: 25)
                if active { ProgressView().controlSize(.mini).tint(Theme.warning) }
                else { Image(systemName: ready ? "checkmark" : "minus").font(.system(size: 10, weight: .bold)).foregroundStyle(ready ? Theme.accent : Theme.textTertiary) }
            }
            Text(title).font(Theme.font(13, .medium)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(subtitle).font(Theme.font(11.5, .semibold)).foregroundStyle(ready ? Theme.textPrimary : Theme.textSecondary).lineLimit(1)
        }
    }
}

struct DiagnosticCheckCard: View {
    let check: DiagnosticCheck
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.levelColor(check.level).opacity(0.13))
                    Image(systemName: check.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.levelColor(check.level))
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(check.title).font(Theme.font(15, .semibold)).foregroundStyle(Theme.textPrimary)
                    Text(check.summary).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(2)
                }
                Spacer(minLength: 4)
                TagPill(text: check.level.title, tint: Theme.levelColor(check.level))
            }
            Text(check.detail).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2.5).fixedSize(horizontal: false, vertical: true)
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.035)))
        }
        .padding(15)
        .glassCard(cornerRadius: 22, tint: Theme.levelColor(check.level))
    }
}

struct LogsContent: View {
    @EnvironmentObject private var log: AppLog
    @State private var search = ""
    @State private var level: LogLevel?
    @State private var category: LogCategory?
    @State private var shareItem: ShareItem?
    @State private var exportError: String?
    @State private var showClearConfirmation = false

    private var filtered: [LogEntry] {
        let query = search.trimmed
        return log.entries.filter { entry in
            if let level, entry.level != level { return false }
            if let category, entry.category != category { return false }
            if !query.isEmpty {
                let text = entry.message + " " + (entry.detail ?? "")
                guard text.localizedCaseInsensitiveContains(query) else { return false }
            }
            return true
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                summaryBar
                searchBar
                levelRow
                categoryRow
                if filtered.isEmpty {
                    EmptyStateView(icon: "terminal", title: log.entries.isEmpty ? "No log entries yet" : "No entries match",
                                   message: log.entries.isEmpty ? "Repository syncs, verification results, RemoteCall requests, transaction steps and runtime errors will be recorded here." : "Try another level, category or search term.",
                                   actionTitle: (level != nil || category != nil || !search.isEmpty) ? "Reset filters" : nil) {
                        level = nil; category = nil; search = ""
                    }
                } else {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(filtered) { entry in
                            LogEntryRow(entry: entry)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 140)
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url]).presentationDetents([.medium, .large])
        }
        .alert("Logs could not be exported", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: { Text(exportError ?? "") }
        .alert("Clear all logs?", isPresented: $showClearConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear", role: .destructive) { log.clear() }
        } message: { Text("This removes persisted Sileo-lite logs. It does not change installed packages or engine state.") }
    }

    private var summaryBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "terminal.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.cyan)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(filtered.count) of \(log.entries.count) entries").font(Theme.font(13, .semibold)).foregroundStyle(Theme.textPrimary).contentTransition(.numericText())
                Text("Loopback console · persisted JSONL").font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Menu {
                Button { shareExport() } label: { Label("Export as text", systemImage: "square.and.arrow.up") }
                Button(role: .destructive) { showClearConfirmation = true } label: { Label("Clear logs", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.textSecondary)
                    .frame(width: 36, height: 36).background(Circle().fill(Color.white.opacity(0.055)))
            }
            .disabled(log.entries.isEmpty)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textTertiary)
            TextField("Search logs, details and subsystems…", text: $search)
                .font(Theme.font(13.5, .medium)).foregroundStyle(Theme.textPrimary)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13).frame(height: 43)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.surfaceRaised.opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }

    private var levelRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                FilterChip(title: "All levels", selected: level == nil) { level = nil }
                ForEach(LogLevel.allCases) { option in
                    FilterChip(title: option.title, selected: level == option) { level = option }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    private var categoryRow: some View {
        HStack(spacing: 8) {
            Menu {
                Button {
                    category = nil
                } label: {
                    Label("All categories", systemImage: category == nil ? "checkmark" : "square.grid.2x2")
                }
                ForEach(LogCategory.allCases) { option in
                    Button {
                        category = option
                    } label: {
                        Label(option.title, systemImage: category == option ? "checkmark" : "circle")
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.2x2").font(.system(size: 10, weight: .bold))
                    Text(category?.title ?? "Category").font(Theme.font(12, .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(category == nil ? Theme.textPrimary : Theme.violet)
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(Capsule().fill(category == nil ? Color.white.opacity(0.06) : Theme.violet.opacity(0.13)))
                .overlay(Capsule().strokeBorder(category == nil ? Theme.hairline : Theme.violet.opacity(0.28), lineWidth: 1))
            }
            if let category {
                Button("Clear category") { self.category = nil }
                    .font(Theme.font(11.5, .semibold)).foregroundStyle(Theme.violet)
                    .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private func shareExport() {
        do {
            shareItem = ShareItem(url: try log.exportURL())
        } catch {
            exportError = error.localizedDescription
        }
    }
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct LogEntryRow: View {
    let entry: LogEntry
    private var tint: Color {
        switch entry.level {
        case .debug: return Theme.textTertiary
        case .info: return Theme.cyan
        case .success: return Theme.accent
        case .warning: return Theme.warning
        case .error: return Theme.blocked
        }
    }
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                Circle().fill(tint).frame(width: 7, height: 7).padding(.top, 5)
                Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1).frame(maxHeight: .infinity).padding(.top, 4)
            }
            .frame(width: 8)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(entry.date.logTimestamp).font(.system(size: 9.5, weight: .medium, design: .monospaced)).foregroundStyle(Theme.textTertiary)
                    TagPill(text: entry.level.title.uppercased(), tint: tint)
                    Text(entry.category.title.uppercased()).font(Theme.font(8.5, .bold)).tracking(0.8).foregroundStyle(Theme.textTertiary).lineLimit(1)
                    Spacer(minLength: 0)
                }
                Text(entry.message).font(Theme.font(12.5, .semibold)).foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if let detail = entry.detail, !detail.isEmpty {
                    Text(detail).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.textSecondary)
                        .lineSpacing(2).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.2)))
                }
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.surface.opacity(0.75)))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(tint.opacity(0.07), lineWidth: 1))
    }
}
