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
        guard !dsrunning else {
            stateLock.unlock()
            completion?(false)
            return
        }
        stateLock.unlock()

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
                let stale = self.runToken != token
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
            }
        }
    }

    /// Attach a real RemoteCall session. The constructor performs the whole
    /// lara/Terminus handshake, there is no IPC or mock fallback.
    func rcinit(process: String = "SpringBoard", completion: ((Bool) -> Void)? = nil) {
        guard dsready else {
            logmsg("(rc) kernel R/W is not ready")
            completion?(false)
            return
        }
        guard !rcready, !rcrunning else {
            completion?(rcready)
            return
        }
        rcrunning = true
        rcLastError = nil
        logmsg("(rc) initializing on \(process)")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let token: UInt64? = self.map { owner -> UInt64 in
                owner.stateLock.lock()
                defer { owner.stateLock.unlock() }
                return owner.runToken
            }
            let session = RemoteCall(process: process, useMigFilterBypass: false)
            let error = session == nil ? RemoteCall.lastInitError() : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.stateLock.lock()
                let stale = self.runToken != token
                self.stateLock.unlock()
                if stale || !self.dsready {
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
        let cleanup = DispatchQueue.global(qos: .utility)
        cleanup.async {
            _ = session.destroy()
        }
    }

    /// Destroys the SpringBoard RemoteCall session without touching kernel R/W.
    func remoteReset(completion: (() -> Void)? = nil) {
        let session = sbProc
        sbProc = nil
        rcready = false
        dispatchPrecondition(condition: .onQueue(.main))
        guard let session else { completion?(); return }
        DispatchQueue.global(qos: .utility).async {
            _ = session.destroy()
            DispatchQueue.main.async { completion?() }
        }
    }

    /// Tear down a session before an explicitly requested respring. Actual
    /// respring is performed by RespringManager via libkrw/SpringBoard.
    func resetForRespring(completion: @escaping () -> Void) {
        remoteReset(completion: completion)
    }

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
