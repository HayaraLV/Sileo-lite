import Combine
import Foundation

// Sileo-lite reuses lara's low-level kernel R/W and RemoteCall implementation
// verbatim. This small observable lifecycle owner replaces the upstream app
// shell so the package manager does not inherit lara's tabs or navigation.
// `laramgr` keeps the name used by the copied JavaScript engine.
final class laramgr: ObservableObject {
    static let shared = laramgr()

    @Published var dsrunning = false
    @Published var dsready = false
    @Published var dsfailed = false
    @Published var dsattempted = false
    @Published var dsprogress: Double = 0
    @Published var dsstatus = ""
    @Published var profileReady = false
    @Published var hasOffsets = false
    @Published var kernbase: UInt64 = 0
    @Published var kernslide: UInt64 = 0

    @Published var rcrunning = false
    @Published var rcready = false
    @Published var rcLastError: String?
    @Published var vfsready = false
    @Published var sbxready = false

    var sbProc: RemoteCall?
    var onLog: ((String) -> Void)?

    private let stateLock = NSLock()
    private var runToken: UInt64 = 0

    // lara's ds_run backend keeps a kernel socket carrier and RemoteCall can
    // leave a synthetic SpringBoard exception port behind. Both must be torn
    // down in order. The sequence mirrors upstream laramgr.swift; the copied
    // package manager omits the lara UI shell, not its safety lifecycle.
    private let cleanupQueue = DispatchQueue(label: "com.sileolite.lara.cleanup")
    private var lifecycleGeneration: UInt64 = 0
    private var lifecycleTeardownInFlight = false
    private var backgroundActive = false
    private var backgroundSuspendInFlight = false
    private var wasRcReadyForBackground = false
    private var pendingTeardownReason: String?
    private var pendingTeardownCompletion: (() -> Void)?
    private var pendingTeardownWaitSeconds: Double = 3.0

    private init() {}

    func logmsg(_ message: String) {
        print("[engine] \(message)")
        let callback = onLog
        DispatchQueue.main.async { callback?(message) }
    }

    /// Validate device/build against the signed profile distribution.
    func prepareProfile() -> Bool {
        _ = RemoteProfileUpdater.shared.ensureProfileForStartup()
        offsets_init()
        let ok = lara_profile_init(nil, nil)
        DispatchQueue.main.async {
            self.profileReady = ok
            self.hasOffsets = ok && emergencyfixfunctiontobereplacedlateronquestionmark()
        }
        return ok
    }

    var machine: String { String(cString: lara_profile_current_machine()) }
    var build: String { String(cString: lara_profile_current_build()) }

    /// Executes lara's real `ds_run()` (libkrw ANE F2 backend). No simulated
    /// success is possible: `dsready` is set only when ds_run returns zero and
    /// the backend reports ready.
    func run(completion: ((Bool) -> Void)? = nil) {
        stateLock.lock()
        let blocked = dsrunning || lifecycleTeardownInFlight || backgroundActive || backgroundSuspendInFlight
        stateLock.unlock()
        guard !blocked else {
            completion?(false)
            return
        }

        let profileOK = lara_profile_init(nil, nil)
        profileReady = profileOK
        guard profileOK else {
            dsattempted = true
            dsfailed = true
            dsstatus = "No signed profile for \(machine) / \(build)"
            logmsg("(profile) \(dsstatus)")
            completion?(false)
            return
        }

        lifecycleGeneration &+= 1
        let generation = lifecycleGeneration
        stateLock.lock()
        runToken &+= 1
        let token = runToken
        stateLock.unlock()

        dsrunning = true
        dsready = false
        dsfailed = false
        dsattempted = true
        dsprogress = 0
        dsstatus = "Starting kernel R/W"

        ds_set_log_callback { messageCStr in
            guard let messageCStr else { return }
            let message = String(cString: messageCStr)
            laramgr.shared.logmsg("(ds) \(message)")
        }
        ds_set_progress_callback { progress in
            DispatchQueue.main.async { laramgr.shared.dsprogress = progress }
        }
        ds_set_status_callback { statusCStr in
            guard let statusCStr else { return }
            let status = String(cString: statusCStr)
            DispatchQueue.main.async {
                if laramgr.shared.dsrunning { laramgr.shared.dsstatus = status }
            }
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = ds_run()
            DispatchQueue.main.async {
                guard let self else { return }
                self.stateLock.lock()
                let stale = self.runToken != token || self.lifecycleGeneration != generation
                self.stateLock.unlock()
                guard !stale else { return }
                self.dsrunning = false
                let success = result == 0 && ds_is_ready()
                self.dsready = success
                self.dsfailed = !success
                self.dsprogress = 1
                if success {
                    self.kernbase = ds_get_kernel_base()
                    self.kernslide = ds_get_kernel_slide()
                    self.dsstatus = "Kernel R/W ready"
                    self.logmsg(String(format: "(ds) kernel_base=0x%llx slide=0x%llx", self.kernbase, self.kernslide))
                } else {
                    self.dsstatus = self.dsstatus.isEmpty ? "Exploit failed (code \(result))" : self.dsstatus
                    self.logmsg("(ds) failed result=\(result) \(self.dsstatus)")
                }
                completion?(success)
                if let reason = self.pendingTeardownReason {
                    let pendingCompletion = self.pendingTeardownCompletion
                    let pendingWait = self.pendingTeardownWaitSeconds
                    self.pendingTeardownReason = nil
                    self.pendingTeardownCompletion = nil
                    self.pendingTeardownWaitSeconds = 3.0
                    self.performLifecycleTeardown(reason: reason, completion: pendingCompletion,
                                                  waitSeconds: pendingWait)
                }
            }
        }
    }

    func cancelRun() {
        guard dsrunning else { return }
        ds_request_cancel()
        dsstatus = "Cancelling…"
        logmsg("(ds) cancel requested")
    }

    /// Attach a real RemoteCall session. The constructor performs the whole
    /// lara/Terminus handshake, there is no IPC or mock fallback.
    func rcinit(process: String = "SpringBoard", completion: ((Bool) -> Void)? = nil) {
        guard dsready, !lifecycleTeardownInFlight, !backgroundActive, !backgroundSuspendInFlight else {
            if !dsready { logmsg("(rc) kernel R/W is not ready") }
            completion?(false)
            return
        }
        guard !rcready, !rcrunning else {
            completion?(rcready)
            return
        }
        rcrunning = true
        rcLastError = nil
        let generation = lifecycleGeneration
        logmsg("(rc) initializing on \(process)")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let session = RemoteCall(process: process, useMigFilterBypass: false)
            let error = session == nil ? RemoteCall.lastInitError() : nil
            DispatchQueue.main.async {
                guard let self else { return }
                let stale = self.lifecycleGeneration != generation || self.backgroundActive
                if stale || !self.dsready {
                    self.rcrunning = false
                    if let session { self.destroySession(session) }
                    completion?(false)
                    return
                }
                self.rcrunning = false
                if let session {
                    self.sbProc = session
                    self.rcready = true
                    self.rcLastError = nil
                    self.logmsg("(rc) ready")
                    completion?(true)
                } else {
                    self.rcLastError = error ?? "RemoteCall initialization failed"
                    self.logmsg("(rc) failed: \(self.rcLastError ?? "")")
                    completion?(false)
                }
            }
        }
    }

    private func destroySession(_ session: RemoteCall) {
        cleanupQueue.async {
            _ = session.destroy()
        }
    }

    /// Destroys the SpringBoard RemoteCall session without touching kernel R/W.
    func remoteReset(completion: (() -> Void)? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        // Gravity borrows the RemoteCall session through CHRemote. Restore
        // SpringBoard icons before that session is released.
        SileoLiteVisualTweaks.cleanupAllIfActive()
        SileoLiteVisualTweaks.releaseSession()
        lifecycleGeneration &+= 1
        let session = sbProc
        sbProc = nil
        rcready = false
        rcrunning = false
        guard let session else { completion?(); return }
        cleanupQueue.async {
            _ = session.destroy()
            DispatchQueue.main.async { completion?() }
        }
    }

    // MARK: - Lifecycle teardown

    /// Full teardown for an explicit respring. The WebKit pressure payload must
    /// not be shown until RemoteCall, the lara carrier and libkrw are released.
    func teardownForLifecycle(reason: String, completion: (() -> Void)? = nil, waitSeconds: Double = 3.0) {
        guard !lifecycleTeardownInFlight else {
            completion?()
            return
        }
        if dsrunning {
            pendingTeardownReason = reason
            pendingTeardownCompletion = completion
            pendingTeardownWaitSeconds = waitSeconds
            ds_request_cancel()
            logmsg("lifecycle teardown deferred until exploit init exits (\(reason))")
            return
        }
        performLifecycleTeardown(reason: reason, completion: completion, waitSeconds: waitSeconds)
    }

    private func performLifecycleTeardown(reason: String, completion: (() -> Void)?,
                                          waitSeconds: Double) {
        guard !lifecycleTeardownInFlight else {
            completion?()
            return
        }
        lifecycleTeardownInFlight = true
        lifecycleGeneration &+= 1
        // Background-persistent visual effects stay in SpringBoard so the user
        // can see them on the Home Screen. Respring/termination clean them up.
        if reason != "background" {
            SileoLiteVisualTweaks.cleanupAllIfActive()
        }
        SileoLiteVisualTweaks.releaseSession()
        let hadDS = dsready || ds_is_ready()
        let hadRC = rcready || sbProc != nil
        let session = sbProc
        sbProc = nil
        rcready = false
        rcrunning = false
        rcLastError = nil
        dsready = false
        dsrunning = false
        dsattempted = false
        dsfailed = false
        vfsready = false
        sbxready = false
        backgroundActive = false
        logmsg("lifecycle teardown (\(reason)): hadDs=\(hadDS) hadRc=\(hadRC)")
        let semaphore = DispatchSemaphore(value: 0)
        cleanupQueue.async {
            session?.destroy()
            ds_fini()
            semaphore.signal()
        }
        if semaphore.wait(timeout: .now() + waitSeconds) == .timedOut {
            logmsg("lifecycle teardown timed out (\(reason)); not proceeding with live kernel state")
            cleanupQueue.async { [weak self] in
                DispatchQueue.main.async {
                    self?.lifecycleTeardownInFlight = false
                    self?.logmsg("lifecycle teardown finished late (\(reason))")
                    completion?()
                }
            }
            return
        }
        lifecycleTeardownInFlight = false
        logmsg("lifecycle teardown done (\(reason))")
        completion?()
    }

    /// Last-chance synchronous cleanup on process termination. The socket
    /// carrier and RemoteCall session must be gone before libkrw teardown.
    func terminateForLifecycle() {
        lifecycleGeneration &+= 1
        let wasBackgroundSuspended = backgroundActive
        SileoLiteVisualTweaks.cleanupAllIfActive()
        SileoLiteVisualTweaks.releaseSession()
        ds_request_cancel()
        let session = sbProc
        sbProc = nil
        rcready = false
        rcrunning = false
        rcLastError = nil
        let hadDS = dsready || dsrunning || ds_is_ready()
        dsready = false
        dsrunning = false
        dsattempted = false
        dsfailed = false
        vfsready = false
        sbxready = false
        backgroundActive = false
        pendingTeardownReason = nil
        pendingTeardownCompletion = nil
        if hadDS || session != nil {
            if wasBackgroundSuspended {
                // The carrier is already suspended. Do not block main for an
                // ANE teardown that can exceed UIKit's 5 second termination
                // watchdog; a suspended context is safe to drop (and was
                // previously validated by background SIGKILL tests).
                cleanupQueue.async {
                    session?.destroy()
                    ds_fini()
                }
            } else {
                cleanupQueue.sync {
                    session?.destroy()
                    ds_fini()
                }
            }
            if wasBackgroundSuspended {
                logmsg("lifecycle terminate: background-suspended cleanup scheduled")
            } else {
                logmsg("lifecycle terminate: RemoteCall and libkrw cleaned")
            }
        }
        lifecycleTeardownInFlight = false
    }

    /// Backgrounding must destroy the SpringBoard RemoteCall thread and suspend
    /// the kernel socket carrier; leaving it while suspended caused sbflush
    /// panics when iOS killed the app from the switcher.
    func suspendForBackground(completion: @escaping (Bool) -> Void) {
        // The app lifecycle can deliver background/inactive notifications more
        // than once. Re-suspending an already suspended carrier corrupts the
        // socket queue and makes the next RemoteCall init fail with
        // "Session initialization failed". Make this transition idempotent.
        guard !backgroundSuspendInFlight, !lifecycleTeardownInFlight, !backgroundActive else {
            completion(false)
            return
        }
        backgroundSuspendInFlight = true
        backgroundActive = true
        lifecycleGeneration &+= 1
        // Native visual effects are intentionally left alive while the app is
        // suspended; releasing RemoteCall does not remove SpringBoard layers
        // or CoreMotion timers owned by the target.
        SileoLiteVisualTweaks.releaseSession()
        let hadRC = rcready || sbProc != nil
        wasRcReadyForBackground = hadRC
        let session = sbProc
        sbProc = nil
        rcready = false
        rcrunning = false
        rcLastError = nil
        let hadDS = dsready || ds_is_ready()
        logmsg("lifecycle background: suspending RemoteCall/carrier (hadRc=\(hadRC))")
        cleanupQueue.async {
            session?.destroy()
            if hadDS {
                ds_suspend_carrier()
            }
            DispatchQueue.main.async {
                self.backgroundSuspendInFlight = false
                completion(hadRC)
            }
        }
    }

    #if !targetEnvironment(simulator)
    /// Resume the carrier without rerunning ds_run(). RemoteCall is reattached
    /// by RemoteCallBridge only if it was connected before backgrounding.
    func resumeCarrierForForeground(completion: @escaping (Bool) -> Void) {
        let shouldResume = backgroundActive
        backgroundActive = false
        guard shouldResume, dsready || ds_is_ready() else {
            completion(false)
            return
        }
        lifecycleGeneration &+= 1
        cleanupQueue.async {
            let carrier = ds_resume_carrier()
            DispatchQueue.main.async {
                self.logmsg("lifecycle foreground: carrier resume rc=\(carrier)")
                completion(carrier >= 0)
            }
        }
    }
    #endif

    /// Dangerous legacy lara API. The package runtime deliberately does not
    /// initialize VFS write primitives, so this path always rejects requests.
    func vfszeropage(at path: String, dumb: Bool) -> Bool {
        logmsg("(vfs) system page mutation is disabled in Sileo-lite runtime")
        return false
    }
}

func cyLog(_ message: String) {
    laramgr.shared.logmsg(message)
}
