import SwiftUI

@main
struct Sileo_liteApp: App {
    @StateObject private var model = AppModel.shared
    @StateObject private var router = AppRouter()
    @StateObject private var preferences = SettingsStore.shared
    @StateObject private var kernel = KernelRWBridge.shared
    @StateObject private var remote = RemoteCallBridge.shared
    @StateObject private var runtime = TweakRuntimeManager.shared
    @StateObject private var diagnostics = DiagnosticsCenter.shared
    @StateObject private var respring = RespringManager.shared
    @StateObject private var log = AppLog.shared

    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                // Logic tests run in a hosted process. Do not start network,
                // engine or UI background work while tests own a temp store.
                Color.clear
            } else {
                RootView()
                    .environmentObject(model)
                    .environmentObject(router)
                    .environmentObject(preferences)
                    .environmentObject(kernel)
                    .environmentObject(remote)
                    .environmentObject(runtime)
                    .environmentObject(diagnostics)
                    .environmentObject(respring)
                    .environmentObject(log)
            }
        }
    }
}
