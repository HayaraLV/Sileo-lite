import SwiftUI
import UIKit

struct SourcesScreen: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @State private var sourceToDelete: RepositorySource?
    @State private var copyConfirmation: String?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenTitle(eyebrow: "CONNECTED INDEXES", title: "Sources",
                                subtitle: "Real remote indexes, signatures and sync health") {
                        ZStack {
                            if model.isRefreshingSources {
                                ProgressView().tint(Theme.accent).frame(width: 42, height: 42)
                                    .background(Circle().fill(Theme.surfaceRaised))
                            } else {
                                CircleIconButton(systemName: "arrow.clockwise", tint: Theme.accent) {
                                    Task { await model.refreshAllSources() }
                                }
                            }
                        }
                    }
                    NoticeBanner(title: "Origin is checked, not assumed",
                                 message: "HTTPS indexes are pinned on first fetch. Verified requires a valid Ed25519 signature from a configured public key. Unsigned Debian Packages indexes remain pin-based (Trusted at most).",
                                 icon: "lock.shield.fill", tint: Theme.accent)
                    Button {
                        router.showAddSource = true
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "plus.circle.fill")
                            Text("Add repository")
                            Spacer()
                            Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold))
                        }
                    }
                    .buttonStyle(AccentButtonStyle())
                    if model.sources.isEmpty {
                        EmptyStateView(icon: "dot.radiowaves.left.and.right", title: "No sources connected",
                                       message: "Add an HTTPS repository URL. Sileo-lite discovers Packages.gz/.bz2 or a signed Sileo-lite index.json and keeps the parsed catalog available offline.",
                                       actionTitle: "Add your first repository") { router.showAddSource = true }
                    } else {
                        if let copyConfirmation {
                            NoticeBanner(title: "Copied", message: copyConfirmation, icon: "checkmark.circle.fill", tint: Theme.cyan)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                        LazyVStack(spacing: 12) {
                            ForEach(model.sources) { source in
                                SourceCard(source: source,
                                           refreshing: model.refreshingSourceIDs.contains(source.id),
                                           installedCount: model.installed.filter { $0.sourceID == source.id }.count,
                                           onRefresh: { Task { await model.refreshSource(source.id) } },
                                           onCopy: {
                                               UIPasteboard.general.string = source.normalizedURL
                                               withAnimation { copyConfirmation = source.normalizedURL }
                                               DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                                   withAnimation { if copyConfirmation == source.normalizedURL { copyConfirmation = nil } }
                                               }
                                           },
                                           onDelete: { sourceToDelete = source })
                            }
                        }
                    }
                    truthFooter
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 140)
            }
            .refreshable { await model.refreshAllSources() }
            .toolbar(.hidden, for: .navigationBar)
            .alert("Remove repository?", isPresented: Binding(
                get: { sourceToDelete != nil },
                set: { if !$0 { sourceToDelete = nil } }
            ), presenting: sourceToDelete) { source in
                Button("Cancel", role: .cancel) { sourceToDelete = nil }
                Button("Remove", role: .destructive) {
                    let id = source.id
                    sourceToDelete = nil
                    Task { await model.removeSource(id) }
                }
            } message: { source in
                let count = model.installed.filter { $0.sourceID == source.id }.count
                Text(count == 0 ? "\(source.displayName) will be disconnected and its cached index removed." : "\(source.displayName) will be disconnected. \(count) installed package(s) remain in your library but will have no repository updates until the source is restored.")
            }
        }
    }

    private var truthFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("What Sileo-lite actually supports", systemImage: "info.circle")
                .font(Theme.font(13, .semibold)).foregroundStyle(Theme.textPrimary)
            Text("Index formats: flat Debian Packages (plain/gzip/bzip2) and Sileo-lite JSON with detached Ed25519 signature. xz, zstd and PGP-signed InRelease are not implemented and are rejected or left unverified rather than claimed as supported.")
                .font(Theme.font(12, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(3)
        }
        .padding(16)
        .glassCard(cornerRadius: 20, tint: Theme.violet)
    }
}

struct SourceCard: View {
    let source: RepositorySource
    let refreshing: Bool
    let installedCount: Int
    let onRefresh: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void

    private var trust: (TrustLevel, String) { PackageVerifier.sourceTrust(source) }

    private var status: (text: String, color: Color, icon: String) {
        if refreshing { return ("Syncing", Theme.warning, "arrow.triangle.2.circlepath") }
        if let error = source.lastError, !error.isEmpty { return ("Sync error", Theme.blocked, "exclamationmark.triangle.fill") }
        if source.lastRefresh != nil { return ("In sync", Theme.accent, "checkmark.circle.fill") }
        return ("Not fetched", Theme.unknown, "clock.fill")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.accent.opacity(0.3), Theme.violet.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: trust.0 == .verified ? "checkmark.shield.fill" : "globe")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 5) {
                    Text(source.displayName).font(Theme.font(17, .bold, rounded: true)).foregroundStyle(Theme.textPrimary).lineLimit(2)
                    Text(source.normalizedURL).font(Theme.font(11, .medium)).foregroundStyle(Theme.textTertiary).lineLimit(2)
                }
                Spacer(minLength: 4)
                Menu {
                    Button(action: onRefresh) { Label("Refresh index", systemImage: "arrow.clockwise") }
                    Button(action: onCopy) { Label("Copy URL", systemImage: "doc.on.doc") }
                    Divider()
                    Button(role: .destructive, action: onDelete) { Label("Remove source", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.055)))
                }
                .buttonStyle(PressScaleStyle())
            }
            HStack(spacing: 7) {
                TagPill(text: status.text, icon: status.icon, tint: status.color)
                TrustBadge(trust: trust.0)
                if source.isLocalhost { TagPill(text: "Local", icon: "desktopcomputer", tint: Theme.cyan) }
                Spacer()
            }
            HStack(spacing: 14) {
                SourceMetric(value: "\(source.packageCount)", label: "packages")
                SourceMetric(value: "\(installedCount)", label: "installed")
                SourceMetric(value: source.indexKind == .debianFlat ? "Debian" : "JSON", label: "index")
                Spacer()
            }
            if let error = source.lastError, !error.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(Theme.blocked).padding(.top, 2)
                    Text(error).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.blocked.opacity(0.95)).fixedSize(horizontal: false, vertical: true)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.blocked.opacity(0.08)))
            }
            DividerLine()
            VStack(alignment: .leading, spacing: 7) {
                SourceDetailLine(icon: "signature", title: trust.0 == .verified ? "Ed25519 signature verified" : (trust.0 == .trusted ? "HTTPS digest pinned (unsigned)" : "No verified origin"),
                                 detail: source.pinnedIndexDigest.map { "SHA-256 \($0.prefix(24))…" } ?? "Not fetched yet", tint: trust.0 == .verified ? Theme.accent : (trust.0 == .trusted ? Theme.cyan : Theme.unknown))
                SourceDetailLine(icon: "clock", title: source.lastRefresh.map { "Refreshed \($0.compactRelative)" } ?? "Never refreshed",
                                 detail: source.lastSignatureVerified ? "Signed index" : "Compression: gzip / bzip2 / plain", tint: Theme.textSecondary)
            }
            if refreshing {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.06))
                        Capsule().fill(Theme.accentGradient).frame(width: proxy.size.width * 0.42)
                    }
                }
                .frame(height: 3)
                .clipShape(Capsule())
            }
        }
        .padding(17)
        .glassCard(cornerRadius: 24, tint: source.lastError == nil ? Theme.accent : Theme.blocked)
        .contextMenu {
            Button(action: onRefresh) { Label("Refresh index", systemImage: "arrow.clockwise") }
            Button(action: onCopy) { Label("Copy URL", systemImage: "doc.on.doc") }
            Button(role: .destructive, action: onDelete) { Label("Remove source", systemImage: "trash") }
        }
    }
}

struct SourceMetric: View {
    let value: String
    let label: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(Theme.font(14, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
            Text(label).font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textSecondary)
        }
    }
}

struct SourceDetailLine: View {
    let icon: String
    let title: String
    let detail: String
    var tint: Color = Theme.accent
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint).frame(width: 16)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title).font(Theme.font(11.5, .semibold)).foregroundStyle(Theme.textPrimary)
                Text(detail).font(Theme.font(10, .medium)).foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
    }
}

struct AddSourceSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @State private var url = ""
    @State private var publicKey = ""
    @State private var isAdding = false
    @State private var localError: String?
    @FocusState private var urlFocused: Bool

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Add repository").font(Theme.font(29, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                            Text("Fetch a live index from a real HTTPS source.").font(Theme.font(13, .medium)).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        CircleIconButton(systemName: "xmark", size: 38) { router.showAddSource = false }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("REPOSITORY URL").font(Theme.font(10.5, .bold)).tracking(1.3).foregroundStyle(Theme.accent)
                        HStack(spacing: 10) {
                            Image(systemName: "link").foregroundStyle(Theme.accent)
                            TextField("https://repo.example.com", text: $url)
                                .font(Theme.font(14, .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .keyboardType(.URL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .focused($urlFocused)
                        }
                        .padding(.horizontal, 15)
                        .frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.surfaceRaised.opacity(0.9)))
                        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(urlFocused ? Theme.accent.opacity(0.55) : Theme.hairline, lineWidth: 1))
                        Text("Flat Debian repositories are resolved at Packages.gz, Packages.bz2 or Packages. An index.json URL uses the signed Sileo-lite format.")
                            .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("ED25519 PUBLIC KEY").font(Theme.font(10.5, .bold)).tracking(1.3).foregroundStyle(Theme.violet)
                            Spacer()
                            Text("OPTIONAL").font(Theme.font(9.5, .bold)).tracking(1).foregroundStyle(Theme.textTertiary)
                        }
                        TextEditor(text: $publicKey)
                            .font(Theme.font(12.5, .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 82)
                            .padding(11)
                            .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.surfaceRaised.opacity(0.9)))
                            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Text("A base64 32-byte public key pins the signer of index.json + index.json.sig. Without a key, an HTTPS index can be Trusted by digest pinning but never Verified.")
                            .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
                    }
                    if let localError {
                        NoticeBanner(title: "Invalid source", message: localError, icon: "exclamationmark.triangle.fill", tint: Theme.blocked)
                    }
                    if let error = model.errorMessage, localError == nil {
                        NoticeBanner(title: "Server could not be reached", message: error, icon: "wifi.exclamationmark", tint: Theme.warning)
                    }
                    Button {
                        submit()
                    } label: {
                        HStack(spacing: 9) {
                            if isAdding { ProgressView().tint(Color(hex: "#07101C")) }
                            else { Image(systemName: "arrow.down.circle.fill") }
                            Text(isAdding ? "Fetching index…" : "Add and fetch index")
                        }
                    }
                    .buttonStyle(AccentButtonStyle())
                    .disabled(isAdding || url.trimmed.isEmpty)
                    .opacity(url.trimmed.isEmpty ? 0.5 : 1)
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Security defaults", systemImage: "lock.fill").font(Theme.font(12.5, .semibold)).foregroundStyle(Theme.textPrimary)
                        Text("HTTP is accepted only for localhost test repositories. Redirects to insecure origins are rejected. The first successful index digest is pinned per source; later unsigned changes are marked for review.")
                            .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
                    }
                    .padding(15)
                    .glassCard(cornerRadius: 20, tint: Theme.violet)
                }
                .padding(20)
            }
        }
        .onAppear {
            localError = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { urlFocused = true }
        }
    }

    private func submit() {
        localError = nil
        model.errorMessage = nil
        isAdding = true
        Task { @MainActor in
            let ok = await model.addSource(url: url, publicKey: publicKey)
            isAdding = false
            if ok {
                router.showAddSource = false
            } else {
                localError = model.errorMessage ?? "The repository was rejected"
                model.errorMessage = nil
            }
        }
    }
}
