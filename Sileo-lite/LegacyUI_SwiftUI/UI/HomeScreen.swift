import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var kernel: KernelRWBridge
    @EnvironmentObject private var remote: RemoteCallBridge
    @EnvironmentObject private var runtime: TweakRuntimeManager

    private var uniqueCatalog: [PackageRecord] {
        let ids = Set(model.catalog.map(\.packageID))
        return ids.compactMap { model.bestRecord(for: $0) }
    }

    private var featured: [PackageRecord] {
        let candidates = uniqueCatalog
        if candidates.contains(where: { $0.popularity != nil }) {
            return Array(candidates.sorted { ($0.popularity ?? 0) > ($1.popularity ?? 0) }.prefix(8))
        }
        return Array(candidates.sorted {
            let a = $0.publishedAt ?? $0.indexedAt
            let b = $1.publishedAt ?? $1.indexedAt
            if a != b { return a > b }
            return $0.name < $1.name
        }.prefix(8))
    }

    private var recent: [PackageRecord] {
        Array(uniqueCatalog.sorted {
            ($0.publishedAt ?? $0.indexedAt) > ($1.publishedAt ?? $1.indexedAt)
        }.prefix(5))
    }

    private var popular: [PackageRecord] {
        Array(uniqueCatalog.filter { $0.popularity != nil }
            .sorted { ($0.popularity ?? 0) > ($1.popularity ?? 0) }.prefix(5))
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    HomeHero()
                    metrics
                    featuredSection
                    if !popular.isEmpty { popularSection }
                    recentlySection
                    lowerBento
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 138)
            }
            .refreshable { await model.refreshAllSources() }
            .navigationDestination(for: PackageRecord.self) { package in
                PackageDetailScreen(package: package)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text("Sileo").font(Theme.font(31, .heavy, rounded: true)).foregroundStyle(Theme.textPrimary)
                    Text("LITE")
                        .font(Theme.font(9.5, .heavy, rounded: true))
                        .tracking(1.4)
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                        .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.22), lineWidth: 1))
                }
                Text("Package studio").font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            NavigationLink {
                SettingsScreen()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Theme.surfaceRaised.opacity(0.9)))
                    .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel("Settings")
        }
    }

    private var metrics: some View {
        HStack(spacing: 10) {
            MetricPill(icon: "shippingbox.fill", value: "\(model.installed.count)", label: "Installed")
            MetricPill(icon: "arrow.triangle.2.circlepath", value: "\(model.updateCount)", label: "Updates", tint: Theme.cyan)
            MetricPill(icon: "dot.radiowaves.left.and.right", value: "\(model.sources.filter(\.enabled).count)", label: "Sources", tint: Theme.violet)
        }
    }

    private var featuredSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Featured", subtitle: "Highlights from your connected sources", icon: "sparkles")
            if uniqueCatalog.isEmpty {
                if model.isRefreshingSources || !model.bootstrapped {
                    LoadingSkeletonList(count: 2)
                } else {
                    EmptyStateView(icon: "square.stack.3d.up", title: "A blank canvas, for now",
                                   message: "Add an HTTPS repository and Sileo-lite will build your catalog from its real index. No demo packages are bundled.",
                                   actionTitle: "Add a repository") { router.showAddSource = true }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(featured) { package in
                            NavigationLink(value: package) {
                                FeaturedPackageCard(package: package, trust: sourceTrust(for: package))
                            }
                            .buttonStyle(PressScaleStyle())
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollClipDisabled()
                .padding(.horizontal, -20)
                .padding(.leading, 20)
            }
        }
    }

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Popular", subtitle: "Ranked by Sileo-Lite-Popularity from source metadata", icon: "flame")
            VStack(spacing: 10) {
                ForEach(Array(popular.enumerated()), id: \.element.id) { index, package in
                    NavigationLink(value: package) {
                        PopularRow(rank: index + 1, package: package, trust: sourceTrust(for: package))
                    }
                    .buttonStyle(PressScaleStyle())
                }
            }
        }
    }

    private var recentlySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Recently updated", subtitle: "Latest entries reported by source metadata", icon: "clock.arrow.circlepath")
            if recent.isEmpty {
                EmptyPanel(icon: "clock", text: "Updated packages will appear here after you connect a source.")
            } else {
                VStack(spacing: 10) {
                    ForEach(recent) { package in
                        NavigationLink(value: package) {
                            PackageListRow(package: package, trust: sourceTrust(for: package),
                                           installed: model.installedPackage(for: package.packageID),
                                           updateAvailable: model.installedPackage(for: package.packageID).flatMap { model.availableUpdate(for: $0) } != nil)
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                }
            }
        }
    }

    private var lowerBento: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "Runtime & activity", subtitle: "Live engine state and the latest transactions", icon: "waveform")
            EngineStatusCard {
                router.selectedTab = .system
            }
            RecentActivityCard {
                router.openSystem(.logs)
            }
        }
    }

    private func sourceTrust(for package: PackageRecord) -> TrustLevel {
        guard let source = model.sources.first(where: { $0.id == package.sourceID }) else { return .unknown }
        return PackageVerifier.sourceTrust(source).0
    }
}

struct HomeHero: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var kernel: KernelRWBridge
    @EnvironmentObject private var remote: RemoteCallBridge
    @State private var breathe = false

    private var headline: String {
        if kernel.isDeviceRuntime {
            switch kernel.state {
            case .ready:
                return remote.state == .connected ? "Runtime online." : "Ready when\nyou are."
            case .initializing:
                return "Waking the\nruntime."
            case .profileMissing:
                return "A profile is\nmissing."
            default:
                return "Make iOS\ntruly yours."
            }
        }
        return "A clearer way\nto customize."
    }

    private var caption: String {
        if kernel.isDeviceRuntime {
            return remote.state == .connected ? "Kernel R/W and SpringBoard RemoteCall are attached." : "Kernel R/W, verified packages and a private JavaScript sandbox in one place."
        }
        return "Simulator preview of the package manager. Kernel and RemoteCall are reported honestly as unavailable."
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.heroGradient
            Circle().fill(Theme.accent.opacity(breathe ? 0.28 : 0.17)).frame(width: 230, height: 230).blur(radius: 22).offset(x: 68, y: -76)
            Circle().stroke(Color.white.opacity(0.09), lineWidth: 1).frame(width: 175, height: 175).offset(x: 82, y: 65)
            Circle().stroke(Theme.accent.opacity(0.18), lineWidth: 1.2).frame(width: 111, height: 111).offset(x: 102, y: 88)
            RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.white.opacity(0.07), lineWidth: 1).frame(width: 74, height: 74).rotationEffect(.degrees(24)).offset(x: 84, y: -2)
            VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 8) {
                    Circle().fill(Theme.accent).frame(width: 6, height: 6)
                    Text("SILEO-LITE  /  NATIVE PACKAGE MANAGER")
                        .font(Theme.font(10, .bold)).tracking(1.3).foregroundStyle(Theme.accent.opacity(0.95))
                }
                Text(headline)
                    .font(Theme.font(38, .bold, rounded: true))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(-1)
                Text(caption)
                    .font(Theme.font(13.5, .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 255, alignment: .leading)
                HStack(spacing: 10) {
                    Button {
                        router.selectedTab = .explore
                    } label: {
                        HStack(spacing: 7) {
                            Text("Explore")
                            Image(systemName: "arrow.up.right")
                        }
                    }
                    .buttonStyle(AccentButtonStyle(color: Theme.accent, height: 42))
                    .frame(width: 122)
                    Button {
                        router.selectedTab = .system
                    } label: {
                        Label(remote.state == .connected ? "Console" : "Runtime", systemImage: "waveform.path.ecg")
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.textPrimary, height: 42))
                    .frame(width: 124)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(LinearGradient(colors: [Theme.accent.opacity(0.35), Color.white.opacity(0.07), Color.white.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .shadow(color: Theme.accent.opacity(0.12), radius: 26, y: 12)
        .onAppear { withAnimation(.easeInOut(duration: 4.2).repeatForever(autoreverses: true)) { breathe = true } }
    }
}

struct FeaturedPackageCard: View {
    let package: PackageRecord
    let trust: TrustLevel
    @EnvironmentObject private var model: AppModel

    private var gradient: LinearGradient {
        let palettes: [[String]] = [
            ["#1D3575", "#25316E", "#111827"], ["#2D235F", "#40266D", "#140F25"],
            ["#174157", "#23315E", "#101928"], ["#4C254B", "#2B245E", "#111827"]
        ]
        let index = package.packageID.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0x7fffffff } % palettes.count
        return LinearGradient(colors: palettes[index].map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            gradient
            Circle().fill(Color.white.opacity(0.055)).frame(width: 150, height: 150).blur(radius: 3).offset(x: 45, y: -50)
            Image(systemName: "sparkle").font(.system(size: 22, weight: .medium)).foregroundStyle(Color.white.opacity(0.16)).rotationEffect(.degrees(14)).offset(x: -84, y: 32)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    PackageIconView(name: package.name, identifier: package.packageID, urlString: package.iconURL, size: 52)
                    Spacer()
                    TrustBadge(trust: trust, compact: true)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(package.name).font(Theme.font(20, .bold, rounded: true)).foregroundStyle(.white).lineLimit(1)
                    Text(package.summary.isEmpty ? package.details : package.summary)
                        .font(Theme.font(12.5, .medium)).foregroundStyle(.white.opacity(0.65)).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Text(package.authorDisplayName).lineLimit(1)
                    Text("·")
                    Text("v\(package.version)")
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold))
                }
                .font(Theme.font(10.5, .semibold)).foregroundStyle(.white.opacity(0.57))
            }
            .padding(16)
        }
        .frame(width: 276, height: 194)
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.35), radius: 18, y: 10)
    }
}

struct PopularRow: View {
    let rank: Int
    let package: PackageRecord
    let trust: TrustLevel
    var body: some View {
        HStack(spacing: 13) {
            Text(String(format: "%02d", rank))
                .font(Theme.font(14, .bold, rounded: true))
                .foregroundStyle(rank <= 3 ? Theme.accent : Theme.textTertiary)
                .frame(width: 27, alignment: .leading)
            PackageIconView(name: package.name, identifier: package.packageID, urlString: package.iconURL, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                Text(package.name).font(Theme.font(15, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Text(package.summary.isEmpty ? package.authorDisplayName : package.summary)
                    .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 5) {
                if let popularity = package.popularity {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                        Text("\(popularity)").font(Theme.font(11.5, .bold, rounded: true))
                    }
                    .foregroundStyle(Theme.accent)
                }
                TrustBadge(trust: trust, compact: true)
            }
        }
        .padding(13)
        .glassCard(cornerRadius: 20, tint: Theme.violet)
    }
}

struct EngineStatusCard: View {
    @EnvironmentObject private var kernel: KernelRWBridge
    @EnvironmentObject private var remote: RemoteCallBridge
    @EnvironmentObject private var runtime: TweakRuntimeManager
    @EnvironmentObject private var model: AppModel
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("System").font(Theme.font(12, .bold)).tracking(1.2).foregroundStyle(Theme.accent)
                    Text("Runtime status").font(Theme.font(19, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                }
                Spacer()
                ZStack {
                    Circle().fill(Theme.accent.opacity(0.13)).frame(width: 43, height: 43)
                    Image(systemName: "memorychip.fill").foregroundStyle(Theme.accent).font(.system(size: 17, weight: .semibold))
                }
            }
            VStack(spacing: 11) {
                RuntimeStatusLine(title: "Kernel R/W", detail: kernel.state.title, ready: kernel.state == .ready)
                RuntimeStatusLine(title: "RemoteCall", detail: remote.state.title, ready: remote.state == .connected)
                RuntimeStatusLine(title: "Tweaks", detail: "\(model.installed.filter { runtime.state(for: $0.packageID, manifest: $0.manifest).isRunning }.count) running", ready: model.installed.contains { runtime.state(for: $0.packageID, manifest: $0.manifest).isRunning })
            }
            Button(action: open) {
                HStack {
                    Text("Open system console")
                    Spacer()
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(SecondaryButtonStyle(tint: Theme.textPrimary, height: 43))
        }
        .padding(18)
        .glassCard(cornerRadius: 24)
    }
}

struct RuntimeStatusLine: View {
    let title: String
    let detail: String
    let ready: Bool
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill((ready ? Theme.accent : Theme.textTertiary).opacity(0.14)).frame(width: 22, height: 22)
                Image(systemName: ready ? "checkmark" : "minus").font(.system(size: 9, weight: .bold)).foregroundStyle(ready ? Theme.accent : Theme.textTertiary)
            }
            Text(title).font(Theme.font(13, .medium)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(detail).font(Theme.font(12, .semibold)).foregroundStyle(ready ? Theme.textPrimary : Theme.textSecondary).lineLimit(1)
        }
    }
}

struct RecentActivityCard: View {
    @EnvironmentObject private var model: AppModel
    let open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Activity").font(Theme.font(11.5, .bold)).tracking(1.1).foregroundStyle(Theme.cyan)
                    Text("Latest actions").font(Theme.font(18, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                }
                Spacer()
                Button(action: open) {
                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.textSecondary)
                        .frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.055)))
                }
                .buttonStyle(PressScaleStyle())
            }
            if model.history.isEmpty {
                HStack(spacing: 11) {
                    Image(systemName: "tray").foregroundStyle(Theme.textTertiary)
                    Text("Committed and failed transactions will be recorded here.").font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 12)
            } else {
                VStack(spacing: 12) {
                    ForEach(model.history.prefix(4)) { item in
                        HStack(spacing: 11) {
                            Image(systemName: actionIcon(item.kind)).font(.system(size: 11, weight: .bold))
                                .foregroundStyle(item.outcome == "Completed" ? Theme.accent : Theme.blocked)
                                .frame(width: 28, height: 28).background(Circle().fill((item.outcome == "Completed" ? Theme.accent : Theme.blocked).opacity(0.11)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.packageName).font(Theme.font(13, .semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                Text("\(item.kind.title) · \(item.outcome)").font(Theme.font(10.5, .medium)).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Text(item.date.compactRelative).font(Theme.font(10, .medium)).foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 24, tint: Theme.cyan)
    }

    private func actionIcon(_ kind: PackageActionKind) -> String {
        switch kind {
        case .install: return "plus"
        case .update: return "arrow.up"
        case .remove: return "trash"
        case .reinstall: return "arrow.clockwise"
        }
    }
}

struct EmptyPanel: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: icon).foregroundStyle(Theme.textTertiary)
            Text(text).font(Theme.font(13, .medium)).foregroundStyle(Theme.textSecondary)
            Spacer()
        }
        .padding(18)
        .glassCard(cornerRadius: 20)
    }
}
