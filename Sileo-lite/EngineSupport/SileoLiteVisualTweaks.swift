import Foundation

private func sileoLiteVisualLogTrampoline(_ message: UnsafePointer<CChar>?) {
    guard let message else { return }
    let line = String(cString: message)
    DispatchQueue.main.async {
        laramgr.shared.logmsg("(visual) \(line)")
    }
}

/// Bridges the Larp-iOS native visual core to Sileo-lite's JavaScript tweaks.
/// Gravity, snow, icon shapes, icon bounce and cylinder are real SpringBoard
/// effects. Gravity's newer Lighthouse/Larp implementation uses native
/// CoreMotion + scheduled NSInvocation chains, so the effect can remain active
/// while Sileo-lite is in the background and RemoteCall is detached.
enum SileoLiteVisualTweaks {
    private static var didBootstrap = false
    private static var activeGravity = false
    private static var activeSnow = false
    private static var activeShapes = false
    private static var activeBounce = false
    private static var activeCylinder = false
    private static var activeOrbit = false
    private static var pendingOrbitStop = false
    private static var pendingGravityStop = false
    private static var activeAniTime = false
    private static var pendingAniTimeStop = false

    private static func bindSessionLocked() -> Bool {
        if !didBootstrap {
            didBootstrap = true
            ch_set_log_callback(sileoLiteVisualLogTrampoline)
        }
        guard laramgr.shared.dsready, laramgr.shared.rcready,
              let proc = laramgr.shared.sbProc else { return false }
        ch_remote_set_session(proc)
        return true
    }

    private static func call(_ work: (RemoteCall) -> (Bool, String)) -> (Bool, String) {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked(), let proc = laramgr.shared.sbProc else {
            return (false, "RemoteCall session is not ready.")
        }
        return work(proc)
    }

    static func gravityApply(mode: String, strength: Double, bounce: Double) -> (Bool, String) {
        let result = call { proc in
            let mode = mode.lowercased()
            if mode == "shake" {
                let text = lara_gravity_toggle(proc) ?? "Gravity: no response."
                activeGravity = text.hasPrefix("Motion ready")
                return (activeGravity, text)
            }
            let text = lara_gravity(proc, true, strength, bounce) ?? "Gravity: no response."
            guard text.hasPrefix("Gravity enabled") else {
                activeGravity = false
                return (false, text)
            }
            if mode == "tilt" {
                let motion = lara_gravity_motion(proc) ?? "Tilt & Shake: no response."
                if motion.hasPrefix("Motion ready") {
                    activeGravity = true
                    return (true, text + " Tilt & Shake enabled.")
                }
                // Fixed gravity is already active and is still a valid effect.
                activeGravity = true
                return (true, text + " Tilt unavailable: " + motion)
            }
            activeGravity = true
            return (true, text)
        }
        if result.0 { pendingGravityStop = false }
        return result
    }

    static func gravityStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_gravity(proc, false, 1.0, 0.35) ?? "Gravity: no response."
            let ok = !text.lowercased().contains("failed") && !text.lowercased().contains("not ready")
            if ok {
                activeGravity = false
                pendingGravityStop = false
            } else {
                pendingGravityStop = true
            }
            return (ok, text)
        }
        // `call` does not run the closure while RemoteCall is detached. The
        // effect stays in SpringBoard (background: persist), so remember that
        // the user asked to remove it and replay the cleanup on reconnect.
        if !result.0 { pendingGravityStop = true }
        return result
    }

    /// Re-run a Gravity cleanup that was requested while RemoteCall was
    /// detached (for example, switching Gravity off after returning from the
    /// Home Screen). Called after an explicit/recovered connection.
    static func flushPendingGravityCleanup() -> (Bool, String) {
        guard pendingGravityStop else { return (true, "No pending Gravity cleanup.") }
        let result = call { proc in
            let text = lara_gravity(proc, false, 1.0, 0.35) ?? "Gravity: no response."
            let ok = !text.lowercased().contains("failed") && !text.lowercased().contains("not ready")
            if ok {
                activeGravity = false
                pendingGravityStop = false
            }
            return (ok, text)
        }
        if result.0 { pendingGravityStop = false }
        return result
    }

    /// Reconcile a stale Gravity effect after an app relaunch or after the
    /// package was disabled while the cleanup could not run.
    static func forceGravityStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_gravity(proc, false, 1.0, 0.35) ?? "Gravity: no response."
            let ok = !text.lowercased().contains("failed") && !text.lowercased().contains("not ready")
            if ok {
                activeGravity = false
                pendingGravityStop = false
            }
            return (ok, text)
        }
        return result
    }

    static func snowApply(density: Double, size: Double, speed: Double, fillScreen: Bool) -> (Bool, String) {
        let result = call { proc in
            let text = lara_home_snow(proc, true, density, size, speed, fillScreen)
                ?? "Snow: no response."
            activeSnow = text.hasPrefix("Snow applied")
            return (activeSnow, text)
        }
        return result
    }

    static func snowStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_home_snow(proc, false, 0, 0, 0, false) ?? "Snow: no response."
            let ok = !text.lowercased().contains("failed")
            activeSnow = false
            return (ok, text)
        }
        return result
    }

    static func iconShapesApply(shape: Int) -> (Bool, String) {
        let result = call { proc in
            let text = lara_icon_shapes(proc, true, Int32(shape)) ?? "Icon shapes: no response."
            activeShapes = text.contains("mask applied")
            return (activeShapes, text)
        }
        return result
    }

    static func iconShapesStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_icon_shapes(proc, false, 0) ?? "Icon shapes: no response."
            let ok = text.contains("restored")
            activeShapes = false
            return (ok, text)
        }
        return result
    }

    private static func tweakLoaderCall(_ work: () -> Bool) -> (Bool, String) {
        let result = call { _ in
            let ok = work()
            return (ok, ok ? "SpringBoard accepted the effect." : "SpringBoard rejected the effect.")
        }
        return result
    }

    static func iconBounceApply(lift: Double) -> (Bool, String) {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return (false, "RemoteCall session is not ready.") }
        let ok = lara_icon_bounce(true, lift)
        activeBounce = ok
        return (ok, ok ? "Icon bounce enabled for the Home Screen." : "Icon bounce could not be enabled.")
    }

    static func iconBounceStop() -> (Bool, String) {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return (false, "RemoteCall session is not ready.") }
        let ok = lara_icon_bounce(false, 0)
        activeBounce = false
        return (ok, ok ? "Icon bounce removed." : "Icon bounce could not be removed.")
    }

    static func cylinderApply(rotation: Double, reverse: Bool) -> (Bool, String) {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return (false, "RemoteCall session is not ready.") }
        let ok = lara_cylinder(true, rotation, reverse)
        activeCylinder = ok
        return (ok, ok ? "Cylinder perspective enabled for the Home Screen." : "Cylinder could not be enabled.")
    }

    static func cylinderStop() -> (Bool, String) {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return (false, "RemoteCall session is not ready.") }
        let ok = lara_cylinder(false, 0, false)
        activeCylinder = false
        return (ok, ok ? "Cylinder perspective removed." : "Cylinder could not be removed.")
    }

    /// Original Sileo-lite effect: the app's own icon is sent to SpringBoard
    /// and floats across the Home Screen in a repeating Core Animation motion.
    static func sileoOrbitApply(speed: Double, size: Double, range: Double,
                                customImagePath: String = "") -> (Bool, String) {
        let customData: Data?
        if customImagePath.isEmpty {
            customData = nil
        } else {
            guard let data = SileoImageStorage.data(for: customImagePath) else {
                return (false, "Sileo Orbit: the selected PNG could not be read. Choose it again in Change.")
            }
            customData = data
        }
        let result = call { proc in
            let text = lara_sileo_orbit_image(proc, true, speed, size, range, customData)
                ?? "Sileo Orbit: no response."
            activeOrbit = text.hasPrefix("Sileo Orbit applied")
            if activeOrbit { pendingOrbitStop = false }
            return (activeOrbit, text)
        }
        return result
    }

    // MARK: - AniTime (Larp's AnimeClock / FlexClock character clock)

    static func aniTimeApply(animated: Bool, height: Double, offset: Double,
                             tintHex: String?, seconds: Bool) -> (Bool, String) {
        let result = call { proc in
            let text = lara_flexclock(proc, true, animated, height, offset, tintHex, seconds)
                ?? "AniTime: no response."
            activeAniTime = text.hasPrefix("Anime clock applied")
            if activeAniTime { pendingAniTimeStop = false }
            return (activeAniTime, text)
        }
        return result
    }

    static func aniTimeStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_flexclock(proc, false, true, 92, 0, nil, false)
                ?? "AniTime: no response."
            let lower = text.lowercased()
            let ok = !lower.contains("failed") && !lower.contains("could not")
                && !lower.contains("not ready")
            if ok {
                activeAniTime = false
                pendingAniTimeStop = false
            } else {
                pendingAniTimeStop = true
            }
            return (ok, text)
        }
        if !result.0 { pendingAniTimeStop = true }
        return result
    }

    static func flushPendingAniTimeCleanup() -> (Bool, String) {
        guard pendingAniTimeStop else { return (true, "No pending AniTime cleanup.") }
        let result = call { proc in
            let text = lara_flexclock(proc, false, true, 92, 0, nil, false)
                ?? "AniTime: no response."
            let lower = text.lowercased()
            let ok = !lower.contains("failed") && !lower.contains("could not")
                && !lower.contains("not ready")
            if ok {
                activeAniTime = false
                pendingAniTimeStop = false
            }
            return (ok, text)
        }
        if result.0 { pendingAniTimeStop = false }
        return result
    }

    static func forceAniTimeStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_flexclock(proc, false, true, 92, 0, nil, false)
                ?? "AniTime: no response."
            let lower = text.lowercased()
            let ok = !lower.contains("failed") && !lower.contains("could not")
                && !lower.contains("not ready")
            if ok {
                activeAniTime = false
                pendingAniTimeStop = false
            }
            return (ok, text)
        }
        return result
    }

    static func sileoOrbitStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_sileo_orbit(proc, false, 6.0, 64.0, 0.9)
                ?? "Sileo Orbit: no response."
            let ok = !text.lowercased().contains("failed")
            if ok { activeOrbit = false }
            pendingOrbitStop = !ok
            return (ok, text)
        }
        // `call` returns here without running its closure when remote is
        // unavailable, so remember that cleanup still has to happen.
        if !result.0 { pendingOrbitStop = true }
        return result
    }

    /// Re-run an Orbit cleanup that was requested while RemoteCall was
    /// detached. Called after an explicit/recovered connection.
    static func flushPendingOrbitCleanup() -> (Bool, String) {
        guard pendingOrbitStop else { return (true, "No pending Orbit cleanup.") }
        let result = call { proc in
            let text = lara_sileo_orbit(proc, false, 6.0, 64.0, 0.9)
                ?? "Sileo Orbit: no response."
            let ok = !text.lowercased().contains("failed")
            if ok {
                activeOrbit = false
                pendingOrbitStop = false
            }
            return (ok, text)
        }
        if result.0 { pendingOrbitStop = false }
        return result
    }

    /// Reconcile the persistent SpringBoard overlay after app relaunch: a
    /// disabled Orbit package must not leave its old window on screen.
    static func forceOrbitStop() -> (Bool, String) {
        let result = call { proc in
            let text = lara_sileo_orbit(proc, false, 6.0, 64.0, 0.9)
                ?? "Sileo Orbit: no response."
            let ok = !text.lowercased().contains("failed")
            if ok {
                activeOrbit = false
                pendingOrbitStop = false
            }
            return (ok, text)
        }
        return result
    }

    /// Graceful termination/respring only. This is deliberately NOT called on
    /// background, where background-persistent visual effects must keep running
    /// in SpringBoard so the user can see them on the Home Screen.
    static func cleanupAllIfActive() {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard bindSessionLocked() else { return }
        if activeGravity { _ = lara_gravity(laramgr.shared.sbProc, false, 1.0, 0.35) }
        if activeSnow { _ = lara_home_snow(laramgr.shared.sbProc, false, 0, 0, 0, false) }
        if activeShapes { _ = lara_icon_shapes(laramgr.shared.sbProc, false, 0) }
        if activeBounce { _ = lara_icon_bounce(false, 0) }
        if activeCylinder { _ = lara_cylinder(false, 0, false) }
        if activeOrbit { _ = lara_sileo_orbit(laramgr.shared.sbProc, false, 6.0, 64.0, 0.9) }
        if activeAniTime { _ = lara_flexclock(laramgr.shared.sbProc, false, true, 92, 0, nil, false) }
        pendingOrbitStop = false
        pendingGravityStop = false
        pendingAniTimeStop = false
        activeGravity = false
        activeSnow = false
        activeShapes = false
        activeBounce = false
        activeCylinder = false
        activeOrbit = false
        activeAniTime = false
    }

    static func releaseSession() {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        ch_remote_set_session(nil)
    }
}
