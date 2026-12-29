import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var preferences: SettingsStore
    @EnvironmentObject private var respring: RespringManager
    @Namespace private var tabNamespace

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()
            tabContent
                .transition(.opacity.combined(with: .scale(scale: 0.995)))
            if !respring.showRespring {
                floatingBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if respring.showRespring {
                respringview()
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(20)
            }
            if model.isApplying {
                BusyOverlay(message: model.busyMessage ?? "Working…")
                    .transition(.opacity)
                    .zIndex(30)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: router.selectedTab)
        .animation(.easeInOut(duration: 0.25), value: respring.showRespring)
        .animation(.easeInOut(duration: 0.22), value: model.isApplying)
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        .task {
            Theme.setAccent(preferences.settings.accent)
            await model.bootstrap()
        }
        .onChange(of: preferences.settings.accent) { _, newValue in
            withAnimation(.easeInOut(duration: 0.35)) { Theme.setAccent(newValue) }
        }
        .sheet(isPresented: $router.showQueue) {
            QueueSheet().presentationDetents([.large]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $router.showAddSource) {
            AddSourceSheet().presentationDetents([.large]).presentationDragIndicator(.visible)
        }
        .alert("Operation could not be completed", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "Unknown error")
        }
        .alert("Restart SpringBoard?", isPresented: $router.showRespringConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Respring", role: .destructive) {
                Task { _ = await model.performConfirmedRespring() }
            }
        } message: {
            Text("Sileo-lite will stop running tweaks and release RemoteCall first, then present lara's WebKit respring payload. SpringBoard restart is not guaranteed, and the app may close.")
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch router.selectedTab {
        case .home: HomeScreen()
        case .explore: ExploreScreen()
        case .installed: InstalledScreen()
        case .sources: SourcesScreen()
        case .system: SystemScreen()
        }
    }

    private var floatingBar: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    router.selectedTab = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: router.selectedTab == tab ? tab.selectedIcon : tab.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .frame(height: 21)
                        Text(tab.title)
                            .font(Theme.font(9.5, .semibold, rounded: true))
                    }
                    .foregroundStyle(router.selectedTab == tab ? Theme.accent : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if router.selectedTab == tab {
                            RoundedRectangle(cornerRadius: 19, style: .continuous)
                                .fill(Theme.accent.opacity(0.12))
                                .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                                    .strokeBorder(Theme.accent.opacity(0.2), lineWidth: 1))
                                .matchedGeometryEffect(id: "activeTab", in: tabNamespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(7)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(hex: "#0A101C").opacity(0.62)))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .overlay(alignment: .topTrailing) {
            if !model.queue.isEmpty {
                Button {
                    router.showQueue = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("\(model.queue.count)")
                            .font(Theme.font(11, .bold, rounded: true))
                    }
                    .foregroundStyle(Color(hex: "#07101C"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.accent))
                    .shadow(color: Theme.accent.opacity(0.4), radius: 12, y: 5)
                }
                .buttonStyle(PressScaleStyle())
                .offset(x: -10, y: -46)
                .accessibilityLabel("Open package queue")
            }
        }
    }
}

struct BusyOverlay: View {
    let message: String
    @State private var rotation = 0.0
    var body: some View {
        ZStack {
            Color.black.opacity(0.38).ignoresSafeArea().background(.ultraThinMaterial)
            VStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.1), lineWidth: 4).frame(width: 52, height: 52)
                    Circle().trim(from: 0, to: 0.7).stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 52, height: 52).rotationEffect(.degrees(rotation))
                }
                .onAppear {
                    withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { rotation = 360 }
                }
                Text(message).font(Theme.font(15, .semibold, rounded: true)).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.center)
                Text("Nothing is committed until every package is verified and staged.").font(Theme.font(11.5, .medium)).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            }
            .padding(26)
            .frame(maxWidth: 310)
            .glassCard(cornerRadius: 26)
        }
    }
}
