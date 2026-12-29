import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject private var preferences: SettingsStore
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var kernel: KernelRWBridge

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 19) {
                ScreenTitle(eyebrow: "PREFERENCES", title: "Settings",
                            subtitle: "Appearance, install policy and runtime boundaries")
                appearanceSection
                securitySection
                runtimeSection
                repositoriesSection
                aboutSection
                creditsSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 140)
        }
        .background(AppBackground())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var appearanceSection: some View {
        settingsCard("Appearance", icon: "paintbrush.fill", tint: Theme.violet) {
            Text("Accent").font(Theme.font(13, .semibold)).foregroundStyle(Theme.textPrimary)
            HStack(spacing: 9) {
                ForEach(AccentChoice.allCases) { choice in
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) { preferences.settings.accent = choice }
                    } label: {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle().fill(Theme.color(for: choice)).frame(width: 38, height: 38)
                                    .shadow(color: Theme.color(for: choice).opacity(0.35), radius: 10, y: 4)
                                if preferences.settings.accent == choice {
                                    Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2).frame(width: 46, height: 46)
                                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: "#07101C"))
                                }
                            }.frame(width: 48, height: 48)
                            Text(choice.title).font(Theme.font(10, .semibold)).foregroundStyle(preferences.settings.accent == choice ? Theme.textPrimary : Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PressScaleStyle())
                }
            }
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "moon.stars.fill").font(.system(size: 11)).foregroundStyle(Theme.accent).padding(.top, 1)
                Text("Deep navy surfaces with a cool accent. No green brand accent is used anywhere.")
                    .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
            }
        }
    }

    private var securitySection: some View {
        settingsCard("Verification policy", icon: "lock.shield.fill", tint: Theme.accent) {
            SettingToggle(icon: "questionmark.circle.fill", title: "Allow Unknown sources", detail: "Permit install/update when origin is unsigned/unpinned or static analysis is incomplete. Unknown is never relabelled as verified.", tint: Theme.warning,
                          isOn: Binding(get: { preferences.settings.allowUnknownSources }, set: { preferences.settings.allowUnknownSources = $0 }))
            DividerLine()
            SettingToggle(icon: "exclamationmark.triangle.fill", title: "Allow Suspicious packages", detail: "Permit packages with high-severity static findings after review. Critical findings and blocked verification remain forbidden.", tint: Theme.suspicious,
                          isOn: Binding(get: { preferences.settings.allowSuspiciousPackages }, set: { preferences.settings.allowSuspiciousPackages = $0 }))
            if preferences.settings.allowUnknownSources || preferences.settings.allowSuspiciousPackages {
                NoticeBanner(title: "Install policy is relaxed", message: "Verification still runs and critical findings still block installation. These switches only decide whether Unknown/Suspicious packages need an explicit per-transaction override.", icon: "exclamationmark.shield.fill", tint: Theme.suspicious)
            }
            NoticeBanner(title: "How trust is earned", message: "Verified needs a valid Ed25519 signature from your pinned key plus matching SHA-256. Trusted needs HTTPS and a matching index pin. Static findings can downgrade a package; they never upgrade trust.", icon: "checkmark.seal.fill", tint: Theme.cyan)
        }
    }

    private var runtimeSection: some View {
        settingsCard("Runtime & sandbox", icon: "bolt.shield.fill", tint: Theme.cyan) {
            SettingToggle(icon: "play.circle.fill", title: "Runtime simulation before install", detail: "Run JavaScript in a JavaScriptCore context with mocked Lara APIs, cooperative loop limits and no RemoteCall/libkrw/VFS binding.", tint: Theme.cyan,
                          isOn: Binding(get: { preferences.settings.runRuntimeSimulation }, set: { preferences.settings.runRuntimeSimulation = $0 }))
            NoticeBanner(title: "The sandbox is honest", message: "It is capability-isolated, not a separate process or virtual machine. It records mock calls and exceptions, cannot prove safety, and cannot predict a kernel panic. Static AST analysis remains separately reported.", icon: "info.circle.fill", tint: Theme.unknown)
        }
    }

    private var repositoriesSection: some View {
        settingsCard("Repositories", icon: "dot.radiowaves.left.and.right", tint: Theme.violet) {
            SettingToggle(icon: "arrow.triangle.2.circlepath", title: "Refresh sources on launch", detail: "When enabled, Sileo-lite revalidates enabled indexes after startup. Cached catalogs remain browsable offline.", tint: Theme.violet,
                          isOn: Binding(get: { preferences.settings.refreshSourcesOnLaunch }, set: { preferences.settings.refreshSourcesOnLaunch = $0 }))
            NoticeBanner(title: "No fake catalog", message: "Packages exist only because a connected repository's live index returned them. Removing a source removes its cached records, not installed packages.", icon: "externaldrive.fill", tint: Theme.accent)
        }
    }

    private var aboutSection: some View {
        settingsCard("About Sileo-lite", icon: "shippingbox.fill", tint: Theme.accent) {
            InfoLine(label: "Version", value: "\(kernel.device.appVersion) (\(kernel.device.appBuild))")
            InfoLine(label: "Build SDK", value: "iOS \(kernel.device.sdkVersion)")
            InfoLine(label: "Device", value: kernel.isDeviceRuntime ? "\(kernel.device.modelIdentifier) · iOS \(kernel.device.numericOSVersion)" : "iOS Simulator · \(kernel.device.numericOSVersion)")
            InfoLine(label: "Architecture", value: kernel.device.architecture)
            InfoLine(label: "Product target", value: "iPhone 14 Pro (arm64), iOS 27")
            DividerLine()
            Text("This workspace ships an iOS 26.5 SDK, so the Xcode project deploys against 26.5 while integrating lara's iOS 27 kernel backend and signed profiles. The device target carries the real exploit code; the simulator target intentionally omits it and reports device subsystems as unavailable.")
                .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2.5)
            VStack(spacing: 9) {
                Button {
                    router.openSystem(.diagnostics)
                } label: {
                    HStack { Image(systemName: "waveform.path.ecg"); Text("Open diagnostics & engine console"); Spacer(); Image(systemName: "arrow.right") }
                }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.accent, height: 44))
                Button {
                    router.openSystem(.logs)
                } label: {
                    HStack { Image(systemName: "terminal.fill"); Text("Open logs"); Spacer(); Image(systemName: "arrow.right") }
                }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.cyan, height: 44))
            }
        }
    }

    private var creditsSection: some View {
        settingsCard("Credits & restrictions", icon: "heart.text.square.fill", tint: Theme.rose) {
            CreditRow(title: "Sileo", detail: "Visual and UX reference: github.com/Sileo/Sileo", url: "https://github.com/Sileo/Sileo")
            CreditRow(title: "lara-f2", detail: "libkrw backend, signed profiles, RemoteCall and JavaScriptCore bridge", url: "https://github.com/Ping-2o/lara-f2")
            CreditRow(title: "Esprima 4.0.1", detail: "BSD-2-Clause JavaScript parser bundled for static AST analysis", url: "https://esprima.org")
            DividerLine()
            Text("Installed payloads stay inside Application Support/SileoLite. Sileo-lite does not run dpkg or package maintainer scripts, does not inject native libraries, and does not load SpringBoard extensions. Those runtime kinds are rejected with an explicit reason.")
                .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2.5)
        }
    }

    private func settingsCard<Content: View>(_ title: String, icon: String, tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
                Text(title).font(Theme.font(17, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
            }
            DividerLine().opacity(0.7)
            content()
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 24, tint: tint)
    }
}

struct SettingToggle: View {
    let icon: String
    let title: String
    let detail: String
    var tint: Color = Theme.accent
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint).frame(width: 20).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.font(14, .semibold)).foregroundStyle(Theme.textPrimary)
                Text(detail).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: $isOn).labelsHidden().tint(Theme.accent)
        }
    }
}

struct CreditRow: View {
    let title: String
    let detail: String
    let url: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.font(13.5, .semibold)).foregroundStyle(Theme.textPrimary)
                Text(detail).font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).lineSpacing(2)
            }
            Spacer(minLength: 6)
            if let link = URL(string: url) {
                Link(destination: link) {
                    Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent)
                        .frame(width: 28, height: 28).background(Circle().fill(Theme.accent.opacity(0.1)))
                }
            }
        }
    }
}
