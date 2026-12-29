import Foundation
import Combine

enum RemoteCallState: Equatable, Sendable {
    case unsupported
    case disconnected
    case initializing
    case connected
    case failed(String)

    var title: String {
        switch self {
        case .unsupported: return "Unsupported in simulator"
        case .disconnected: return "Not connected"
        case .initializing: return "Initializing"
        case .connected: return "Connected"
        case .failed: return "Failed"
        }
    }
}

enum RemoteCallError: LocalizedError {
    case unsupportedInSimulator
    case kernelNotReady
    case initializationFailed(String)
    case notConnected
    case invalidFunction(String)
    case duplicateInFlight(String)
    case timedOut(String)
    case disconnectedDuringCall

    var errorDescription: String? {
        switch self {
        case .unsupportedInSimulator: return "RemoteCall requires a live arm64 iOS 27 device session"
        case .kernelNotReady: return "Kernel R/W must be initialized before RemoteCall"
        case .initializationFailed(let reason): return "RemoteCall initialization failed: \(reason)"
        case .notConnected: return "No remote session is bound"
        case .invalidFunction(let name): return "Remote function is not resolvable: \(name)"
        case .duplicateInFlight(let key): return "A command with idempotency key \(key) is already queued or running"
        case .timedOut(let name): return "Remote command '\(name)' timed out"
        case .disconnectedDuringCall: return "The target connection was lost during the command"
        }
    }
}

/// Queues actual RemoteCall invocations with request IDs, per-call timeouts,
/// cancellation, and idempotency keys. No fake reply is generated when the
/// engine or a symbol is unavailable.
@MainActor
final class RemoteCallBridge: ObservableObject {
    static let shared = RemoteCallBridge()

    @Published private(set) var state: RemoteCallState
    @Published private(set) var sessionPID: Int32 = 0
    @Published private(set) var lastError: String?
    @Published private(set) var lastRequestID: UUID?
    @Published private(set) var pendingOperations = 0
    @Published private(set) var completedOperations = 0
    @Published private(set) var failedOperations = 0
    @Published private(set) var lastLatencyMilliseconds = 0

    #if !targetEnvironment(simulator)
    private let engine = laramgr.shared
    private var backgroundCyclePending = false
    private var backgroundShouldReconnect = false
    private var backgroundSuspendInFlight = false
    private var connectionAttemptInFlight = false
    #endif

    private init() {
        #if targetEnvironment(simulator)
        state = .unsupported
        #endif
        #if !targetEnvironment(simulator)
        state = laramgr.shared.rcready ? .connected : .disconnected
        sessionPID = laramgr.shared.sbProc?.pid ?? 0
        #endif
    }

    /// Establish the real SpringBoard session using lara's RemoteCall.
    @discardableResult
    func connect() async -> Bool {
        #if targetEnvironment(simulator)
        state = .unsupported
        lastError = RemoteCallError.unsupportedInSimulator.localizedDescription
        return false
        #else
        guard !backgroundCyclePending else {
            lastError = "Background lifecycle is in progress"
            return false
        }
        if engine.rcready, engine.sbProc != nil {
            state = .connected
            sessionPID = engine.sbProc?.pid ?? 0
            return true
        }
        guard KernelRWBridge.shared.state == .ready, engine.dsready else {
            lastError = RemoteCallError.kernelNotReady.localizedDescription
            state = .disconnected
            AppLog.shared.log(.warning, .remoteCall, "Cannot initialize RemoteCall: kernel R/W is not ready")
            return false
        }
        if engine.rcrunning {
            lastError = "Initialization is already in progress"
            return false
        }
        connectionAttemptInFlight = true
        defer { connectionAttemptInFlight = false }
        state = .initializing
        lastError = nil
        AppLog.shared.log(.info, .remoteCall, "Initializing SpringBoard RemoteCall")
        let ok: Bool = await withCheckedContinuation { continuation in
            engine.rcinit(process: "SpringBoard") { success in
                continuation.resume(returning: success)
            }
        }
        guard ok, let proc = engine.sbProc else {
            let detail = engine.rcLastError?.nonEmpty ?? "Session initialization failed"
            state = .failed(detail)
            lastError = detail
            AppLog.shared.log(.error, .remoteCall, "RemoteCall initialization failed", detail: detail)
            return false
        }
        sessionPID = proc.pid
        state = .connected
        lastError = nil
        AppLog.shared.log(.success, .remoteCall, "RemoteCall session attached", detail: "SpringBoard pid \(proc.pid)")
        // Verify with a real call rather than trusting the constructor alone.
        do {
            let reply = try await execute(name: "getpid", args: [], timeoutMilliseconds: 1500, idempotencyKey: nil)
            guard reply.value > 0 else {
                throw RemoteCallError.initializationFailed("getpid returned 0")
            }
            if reply.value != UInt64(proc.pid) {
                AppLog.shared.log(.warning, .remoteCall, "Remote session pid differs from local cache", detail: "remote=\(reply.value) cached=\(proc.pid)")
            }
        } catch {
            let detail = error.localizedDescription
            await disconnect(keepEngine: true)
            state = .failed(detail)
            lastError = detail
            AppLog.shared.log(.error, .remoteCall, "RemoteCall health check failed", detail: detail)
            return false
        }
        return true
        #endif
    }

    func disconnect(keepEngine: Bool = true) async {
        #if targetEnvironment(simulator)
        state = .unsupported
        sessionPID = 0
        #else
        await RemoteOperationScheduler.shared.drain()
        engine.remoteReset()
        sessionPID = 0
        pendingOperations = 0
        if keepEngine {
            state = engine.dsready ? .disconnected : .failed("Kernel R/W session is no longer ready")
        }
        AppLog.shared.log(.info, .remoteCall, "RemoteCall session released")
        #endif
    }

    /// Backgrounding tears down the SpringBoard worker/socket carrier while
    /// preserving the ds_run context. This is the lifecycle fix for sbflush
    /// panics after app-switcher kills.
    func suspendForBackground() async {
        #if targetEnvironment(simulator)
        state = .unsupported
        #else
        guard !backgroundCyclePending else {
            AppLog.shared.log(.debug, .remoteCall, "Background suspension already pending; ignoring duplicate")
            return
        }
        backgroundCyclePending = true
        backgroundSuspendInFlight = true
        defer { backgroundSuspendInFlight = false }
        await RemoteOperationScheduler.shared.drain()
        var waited = 0
        while connectionAttemptInFlight || state == .initializing {
            if waited == 0 {
                AppLog.shared.log(.debug, .remoteCall,
                                  "Waiting for in-flight RemoteCall initialization before background suspend")
            }
            guard waited < 100 else {
                AppLog.shared.log(.warning, .remoteCall,
                                  "RemoteCall initialization did not settle before background suspend")
                break
            }
            try? await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
        let wasConnected = state == .connected
        let hadRemote: Bool = await withCheckedContinuation { continuation in
            engine.suspendForBackground { hadRemote in
                continuation.resume(returning: hadRemote)
            }
        }
        sessionPID = 0
        pendingOperations = 0
        state = .disconnected
        backgroundShouldReconnect = wasConnected && hadRemote
        AppLog.shared.log(.info, .remoteCall, "RemoteCall suspended for background",
                          detail: "wasConnected=\(wasConnected) reconstructed=\(backgroundShouldReconnect)")
        #endif
    }

    /// Resume the carrier (never ds_run) and report whether RemoteCall should
    /// be reattached. The caller reconnects through the regular bridge.
    func resumeAfterBackgroundIfNeeded() async -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        var waited = 0
        while backgroundSuspendInFlight {
            guard waited < 100 else { return false }
            try? await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
        guard backgroundCyclePending else { return false }
        backgroundCyclePending = false
        let shouldReconnect = backgroundShouldReconnect
        backgroundShouldReconnect = false
        let resumed: Bool = await withCheckedContinuation { continuation in
            engine.resumeCarrierForForeground { resumed in
                continuation.resume(returning: resumed)
            }
        }
        guard resumed else {
            AppLog.shared.log(.error, .remoteCall, "Could not resume the kernel carrier after background")
            return false
        }
        return shouldReconnect && engine.dsready
        #endif
    }

    /// Full lifecycle teardown used before a confirmed respring. It destroys
    /// RemoteCall and calls ds_fini before the WebKit payload is shown.
    func teardownForLifecycle(reason: String) async {
        #if targetEnvironment(simulator)
        state = .unsupported
        sessionPID = 0
        #else
        await RemoteOperationScheduler.shared.drain()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.teardownForLifecycle(reason: reason) {
                continuation.resume()
            }
        }
        backgroundCyclePending = false
        backgroundShouldReconnect = false
        sessionPID = 0
        pendingOperations = 0
        state = .disconnected
        lastError = nil
        AppLog.shared.log(.info, .remoteCall, "RemoteCall and kernel context torn down",
                          detail: reason)
        #endif
    }

    /// Executes a remote function by symbol name. `args` are register arguments
    /// understood by RemoteCall's existing ABI (not a new IPC protocol).
    func execute(name: String, args: [UInt64] = [], timeoutMilliseconds: Int32 = 1000,
                 idempotencyKey: String? = nil) async throws -> RemoteCallReply {
        #if targetEnvironment(simulator)
        throw RemoteCallError.unsupportedInSimulator
        #else
        guard state == .connected, engine.rcready, engine.sbProc != nil else {
            throw RemoteCallError.notConnected
        }
        guard name.utf8.count <= 128, !name.isEmpty,
              name.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value < 127 }) else {
            throw RemoteCallError.invalidFunction(name)
        }
        let id = UUID()
        lastRequestID = id
        pendingOperations += 1
        let started = Date()
        AppLog.shared.log(.debug, .remoteCall, "Remote command queued", detail: "id=\(id.uuidString) symbol=\(name) timeout=\(timeoutMilliseconds)ms")
        do {
            let value = try await RemoteOperationScheduler.shared.submit(
                id: id, name: name, args: args, timeoutMilliseconds: max(50, timeoutMilliseconds),
                idempotencyKey: idempotencyKey)
            let elapsed = Int(Date().timeIntervalSince(started) * 1000)
            lastLatencyMilliseconds = elapsed
            completedOperations += 1
            pendingOperations = max(0, pendingOperations - 1)
            if elapsed > Int(timeoutMilliseconds) {
                throw RemoteCallError.timedOut(name)
            }
            AppLog.shared.log(.debug, .remoteCall, "Remote command completed", detail: "id=\(id.uuidString) symbol=\(name) elapsed=\(elapsed)ms")
            return RemoteCallReply(requestID: id, value: value, roundTripMilliseconds: elapsed)
        } catch {
            if !(error is CancellationError) && !(error is RemoteCallError && "\(error)".contains("duplicate")) {
                failedOperations += 1
            }
            pendingOperations = max(0, pendingOperations - 1)
            lastError = error.localizedDescription
            if !(error is CancellationError) {
                AppLog.shared.log(.error, .remoteCall, "Remote command failed", detail: "id=\(id.uuidString) symbol=\(name): \(error.localizedDescription)")
            }
            throw error
        }
        #endif
    }

    /// One bounded recovery attempt after an explicit health failure: drain,
    /// destroy the old session, then attach again. Never loops indefinitely.
    @discardableResult
    func recoverConnection() async -> Bool {
        #if targetEnvironment(simulator)
        state = .unsupported
        return false
        #else
        if state == .connected {
            do {
                let reply = try await execute(name: "getpid", args: [], timeoutMilliseconds: 1500, idempotencyKey: "health-\(UUID().uuidString)")
                if reply.value > 0 { return true }
            } catch {
                AppLog.shared.log(.warning, .remoteCall, "Remote health check failed; attempting one recovery")
            }
        }
        await disconnect(keepEngine: true)
        return await connect()
        #endif
    }

    func healthCheck() async -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        guard state == .connected else { return false }
        do {
            let reply = try await execute(name: "getpid", args: [], timeoutMilliseconds: 1500, idempotencyKey: nil)
            return reply.value > 0
        } catch {
            return false
        }
        #endif
    }
}

struct RemoteCallReply: Sendable {
    let requestID: UUID
    let value: UInt64
    let roundTripMilliseconds: Int
}

#if !targetEnvironment(simulator)
private final class RemoteOperationScheduler: @unchecked Sendable {
    static let shared = RemoteOperationScheduler()
    private struct Pending {
        let name: String
        let args: [UInt64]
        let timeoutMilliseconds: Int32
        let key: String?
        let continuation: CheckedContinuation<UInt64, Error>
    }
    private struct CacheEntry { let value: UInt64; let date: Date }

    private let queue = DispatchQueue(label: "com.sileolite.remote-call.queue", qos: .userInitiated)
    private let lock = NSLock()
    private var pending: [UUID: Pending] = [:]
    private var order: [UUID] = []
    private var cancelled = Set<UUID>()
    private var activeID: UUID?
    private var activeKey: String?
    private var workerScheduled = false
    private var cache: [String: CacheEntry] = [:]
    private var drainWaiters: [CheckedContinuation<Void, Never>] = []

    func submit(id: UUID, name: String, args: [UInt64], timeoutMilliseconds: Int32, idempotencyKey: String?) async throws -> UInt64 {
        if Task.isCancelled { throw CancellationError() }
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt64, Error>) in
                lock.lock()
                cache = cache.filter { Date().timeIntervalSince($0.value.date) < 60 }
                if let key = idempotencyKey, let cached = cache[key] {
                    lock.unlock()
                    continuation.resume(returning: cached.value)
                    return
                }
                if let key = idempotencyKey {
                    let duplicate = activeKey == key || order.contains(where: { pending[$0]?.key == key })
                    if duplicate {
                        lock.unlock()
                        continuation.resume(throwing: RemoteCallError.duplicateInFlight(key))
                        return
                    }
                }
                if Task.isCancelled || cancelled.contains(id) {
                    cancelled.remove(id)
                    lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                pending[id] = Pending(name: name, args: args, timeoutMilliseconds: timeoutMilliseconds, key: idempotencyKey, continuation: continuation)
                order.append(id)
                let startWorker = !workerScheduled
                if startWorker { workerScheduled = true }
                lock.unlock()
                if startWorker { queue.async { [weak self] in self?.processNext() } }
            }
        }, onCancel: {
            self.cancel(id: id)
        })
    }

    private func cancel(id: UUID) {
        var cancelledContinuation: CheckedContinuation<UInt64, Error>?
        lock.lock()
        if activeID == id {
            cancelled.insert(id)
        } else if pending[id] != nil {
            cancelledContinuation = pending.removeValue(forKey: id)?.continuation
            order.removeAll { $0 == id }
            if order.isEmpty && activeID == nil {
                workerScheduled = false
                resumeDrainWaiters()
            }
        }
        lock.unlock()
        cancelledContinuation?.resume(throwing: CancellationError())
    }

    private func processNext() {
        cleanCache()
        lock.lock()
        if order.isEmpty {
            workerScheduled = false
            activeID = nil
            activeKey = nil
            resumeDrainWaiters()
            lock.unlock()
            return
        }
        let id = order.removeFirst()
        guard let operation = pending[id] else {
            lock.unlock()
            queue.async { [weak self] in self?.processNext() }
            return
        }
        activeID = id
        activeKey = operation.key
        let wasCancelled = cancelled.contains(id)
        lock.unlock()

        if wasCancelled {
            finish(id: id, result: .failure(CancellationError()))
            queue.async { [weak self] in self?.processNext() }
            return
        }
        let result = perform(operation)
        finish(id: id, result: result)
        queue.async { [weak self] in self?.processNext() }
    }

    private func finish(id: UUID, result: Result<UInt64, Error>) {
        var continuation: CheckedContinuation<UInt64, Error>?
        var elapsedWasCancelled = false
        lock.lock()
        if let operation = pending.removeValue(forKey: id) {
            continuation = operation.continuation
            elapsedWasCancelled = cancelled.remove(id) != nil
            if case .success(let value) = result, let key = operation.key, !elapsedWasCancelled {
                cache[key] = CacheEntry(value: value, date: Date())
            }
        }
        if activeID == id {
            activeID = nil
            activeKey = nil
        }
        lock.unlock()
        if elapsedWasCancelled {
            continuation?.resume(throwing: CancellationError())
        } else {
            continuation?.resume(with: result)
        }
    }

    private func perform(_ operation: Pending) -> Result<UInt64, Error> {
        guard laramgr.shared.dsready, laramgr.shared.rcready, let session = laramgr.shared.sbProc else {
            return .failure(RemoteCallError.notConnected)
        }
        let RTLD_DEFAULT = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(RTLD_DEFAULT, operation.name) else { return .failure(RemoteCallError.invalidFunction(operation.name)) }
        let deadline = Date().addingTimeInterval(Double(operation.timeoutMilliseconds) / 1000.0 + 0.35)
        var args = operation.args
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        let value: UInt64 = operation.name.withCString { cName -> UInt64 in
            args.withUnsafeMutableBufferPointer { buffer -> UInt64 in
                UInt64(session.doStable(withTimeout: operation.timeoutMilliseconds,
                                        functionName: UnsafeMutablePointer(mutating: cName),
                                        functionPointer: symbol,
                                        args: buffer.baseAddress,
                                        argCount: UInt(buffer.count)))
            }
        }
        if Date() > deadline {
            return .failure(RemoteCallError.timedOut(operation.name))
        }
        return .success(value)
    }

    private func cleanCache() {
        lock.lock()
        cache = cache.filter { Date().timeIntervalSince($0.value.date) < 60 }
        lock.unlock()
    }

    private func resumeDrainWaiters() {
        let waiters = drainWaiters
        drainWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    func drain() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            if order.isEmpty && activeID == nil {
                lock.unlock()
                continuation.resume()
            } else {
                drainWaiters.append(continuation)
                lock.unlock()
                // Cancel queued work so disconnect/recovery cannot wait for an
                // unbounded user backlog. Active calls remain bounded by their
                // own RemoteCall timeout.
                lock.lock()
                let queued = order
                order.removeAll()
                let operations = queued.compactMap { pending.removeValue(forKey: $0) }
                lock.unlock()
                for op in operations { op.continuation.resume(throwing: CancellationError()) }
                if activeID == nil && drainWaiters.isEmpty { continuation.resume() }
            }
        }
    }
}
#endif
