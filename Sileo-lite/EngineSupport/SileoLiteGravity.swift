import Foundation

/// The checked-in lara "Gravity Lite" core is a RemoteCall-only port of
/// Julio Verne's Gravity tweak. Sileo-lite compiles the same C implementation
/// and exposes it to JavaScript tweaks through JSTweakEngine's `sileo_gravity_*`
/// bridge functions. No fake or local-only animation is used.
private func sileoLiteGravityLogTrampoline(_ message: UnsafePointer<CChar>?) {
    guard let message else { return }
    let line = String(cString: message)
    DispatchQueue.main.async {
        laramgr.shared.logmsg("(gravity) \(line)")
    }
}

enum SileoLiteGravity {
    private static var didBootstrap = false
    private static var active = false

    private static func bindSessionLocked() -> Bool {
        if !didBootstrap {
            didBootstrap = true
            ch_set_log_callback(sileoLiteGravityLogTrampoline)
        }
        guard laramgr.shared.dsready, laramgr.shared.rcready,
              let proc = laramgr.shared.sbProc else { return false }
        ch_remote_set_session(proc)
        return true
    }

    static func apply(includeDock: Bool, allowsRotation: Bool, magnitude: Double,
                      bounce: Double, friction: Double, resistance: Double,
                      angularResistance: Double, explosionForce: Double) -> Bool {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else {
            laramgr.shared.logmsg("(gravity) RemoteCall session is not ready")
            return false
        }
        let ok = ch_gravity_apply_ex(includeDock, allowsRotation,
                                     magnitude, bounce, friction, resistance,
                                     angularResistance, explosionForce)
        active = ok
        laramgr.shared.logmsg("(gravity) apply \(ok ? "ok" : "failed")")
        return ok
    }

    static func update(angle: Double, magnitude: Double) -> Bool {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return false }
        return ch_gravity_update_angle(angle, magnitude)
    }

    static func explode(force: Double) -> Bool {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return false }
        return ch_gravity_explosion(force)
    }

    static func stop() -> Bool {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return false }
        let ok = ch_gravity_stop()
        active = false
        return ok
    }

    /// Called before RemoteCall is destroyed. Restores icon positions while
    /// the SpringBoard session is still alive.
    static func stopIfActive() {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard active else { return }
        if bindSessionLocked() {
            _ = ch_gravity_stop()
        }
        active = false
    }

    /// Drops the C layer's borrowed RemoteCall pointer before the session is
    /// destroyed. The next gravity call re-binds it.
    static func releaseSession() {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        ch_remote_set_session(nil)
    }
}
