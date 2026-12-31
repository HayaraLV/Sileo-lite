//
//  JSTweakEngine.swift
//  lara
//
//  JavaScriptCore runner for QuickLoader / RepoTweaks scripts.
//  Uses lara's existing RemoteCall primitives (remote_sel / remote_getClass /
//  remote_msg / remote_NSString) and lara's VFS page-zero primitive.
//  Timer/queue lifecycle follows Cyanide's QuickLoader (AGPL-3.0).
//

import Foundation
import JavaScriptCore
import UIKit
import Darwin

let cyRemoteLock = NSRecursiveLock()
private let cyMaterialKitAssetsPath = "/System/Library/PrivateFrameworks/MaterialKit.framework/Assets.car"

final class JSTweakEngine {
    private let label: String
    private let queue: DispatchQueue
    private let stateLock = NSRecursiveLock()
    private var generation: UInt64 = 1
    private var shuttingDown = false
    private var cleanupInProgress = false
    private var cleanupGeneration: UInt64?
    private var context: JSContext?
    private var timers: [Int: DispatchSourceTimer] = [:]
    private var cleanupCallbacks: [JSValue] = []
    private var nextTimerID = 0
    private var values: [String: String] = [:]
    private var prefTypes: [String: String] = [:]
    private var selCache: [String: UInt64] = [:]
    private var classCache: [String: UInt64] = [:]
    private var logHandler: ((String) -> Void)?
    private var switchCallbacks: [JSValue] = []
    private var prefCallbacks: [JSValue] = []
    private var hooks: [HookRecord] = []
    private var hookTimer: DispatchSourceTimer?
    private var goneActions: [(handle: UInt64, selector: String, arg: Double)] = []
    private var goneSeen: Set<String> = []
    private let screenInfo: (width: Double, height: Double, scale: Double)

    private final class HookRecord: @unchecked Sendable {
        let className: String
        let selector: String
        let meta: Bool
        let callback: JSValue
        let seen = NSMutableSet()
        init(className: String, selector: String, meta: Bool, callback: JSValue) {
            self.className = className
            self.selector = selector
            self.meta = meta
            self.callback = callback
        }
    }

    init(label: String) {
        self.label = label
        self.queue = DispatchQueue(label: "com.roooot.lara.jstweak.\(label)")
        self.logHandler = { message in
            laramgr.shared.logmsg("(js) \(message)")
        }
        let bounds = UIScreen.main.bounds
        self.screenInfo = (Double(bounds.width), Double(bounds.height), Double(UIScreen.main.scale))
    }

    deinit {
        cancelAllTimers()
    }

    var hasActiveTimers: Bool {
        withState { !timers.isEmpty }
    }

    func setLogHandler(_ handler: @escaping (String) -> Void) {
        logHandler = handler
    }

    private func log(_ message: String) {
        if let handler = logHandler {
            handler(message)
        } else {
            cyLog("[\(label)] \(message)")
        }
    }

    private func withState<T>(_ body: () -> T) -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return body()
    }

    private func isActive(_ gen: UInt64) -> Bool {
        // Bridge calls stay usable while `on_cleanup` handlers run so a tweak
        // can restore what it changed before the JSContext is released.
        withState {
            if !shuttingDown && generation == gen { return true }
            return cleanupInProgress && cleanupGeneration == gen
        }
    }

    private func cancelAllTimers() {
        stateLock.lock()
        let sources = timers.values
        timers.removeAll()
        let hook = hookTimer
        hookTimer = nil
        stateLock.unlock()
        for source in sources {
            source.cancel()
        }
        hook?.cancel()
    }

    private func bumpGeneration(shuttingDown down: Bool) -> UInt64 {
        stateLock.lock()
        generation &+= 1
        if generation == 0 { generation = 1 }
        shuttingDown = down
        cleanupInProgress = false
        cleanupGeneration = nil
        let gen = generation
        stateLock.unlock()
        return gen
    }

    func run(script: String, name: String, values: [String: String], types: [String: String] = [:], completion: ((Bool) -> Void)? = nil) {
        let gen = bumpGeneration(shuttingDown: false)
        withState {
            self.values = values
            self.prefTypes = types
            self.selCache.removeAll()
            self.classCache.removeAll()
            self.cleanupCallbacks.removeAll()
            self.switchCallbacks.removeAll()
            self.prefCallbacks.removeAll()
            self.hooks.removeAll()
            self.goneActions.removeAll()
            self.goneSeen.removeAll()
        }
        cancelAllTimers()
        queue.async { [weak self] in
            guard let self else { return }
            guard self.isActive(gen) else { return }
            self.log("[\(name)] initializing JS environment")
            let ctx = JSContext()
            guard let ctx else {
                self.log("[\(name)] failed to create JSContext")
                DispatchQueue.main.async { completion?(false) }
                return
            }
            ctx.exceptionHandler = { _, exception in
                self.log("[\(name)] JS ERROR: \(exception?.toString() ?? "unknown")")
            }
            self.installBridge(into: ctx, gen: gen, name: name)
            self.installRuntimePrelude(into: ctx, gen: gen)
            self.withState { self.context = ctx }
            self.log("[\(name)] executing script")
            _ = ctx.evaluateScript(script)
            let failed = ctx.exception != nil
            if failed {
                self.log("[\(name)] execution failed")
            } else {
                self.log("[\(name)] execution complete")
            }
            DispatchQueue.main.async { completion?(!failed) }
        }
    }

    /// Applies new configuration values to a running JSContext without
    /// recreating it. Returns `true` when at least one registered `onPrefs`
    /// callback ran (and therefore the tweak handled the update itself); the
    /// caller may restart the tweak when `false`.
    func updatePreferences(values: [String: String], types: [String: String], completion: @escaping (Bool) -> Void) {
        let gen = withState { generation }
        withState {
            self.values = values
            self.prefTypes = types
        }
        queue.async { [weak self] in
            guard let self, self.isActive(gen), let ctx = self.withState({ self.context }) else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let payload: [String: Any] = ["values": values, "types": types]
            if let data = try? JSONSerialization.data(withJSONObject: payload),
               let json = String(data: data, encoding: .utf8) {
                _ = ctx.evaluateScript("var __sl_pref_data = \(json);")
                if ctx.exception != nil { ctx.exception = nil }
            }
            // Keep Cyanide-style injected globals (`var dockColor = ...`)
            // in sync too, so tweaks written with `// @param` variables see
            // the live value even if they do not call `pref(key)`.
            var assignments = ""
            for (key, raw) in values where JSTweakParams.validIdentifier(key) {
                let type = types[key] ?? ""
                let literal: String
                switch type {
                case "toggle":
                    literal = JSTweakParams.boolValue(raw) ? "true" : "false"
                case "slider", "number":
                    literal = JSTweakParams.jsNumberLiteral(raw)
                default:
                    literal = JSTweakParams.jsStringLiteral(raw)
                }
                assignments += "\(key) = \(literal);\n"
            }
            if !assignments.isEmpty {
                _ = ctx.evaluateScript(assignments)
                if ctx.exception != nil { ctx.exception = nil }
            }
            let callbacks = self.withState { self.prefCallbacks }
            guard !callbacks.isEmpty else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            for callback in callbacks {
                guard self.isActive(gen) else { break }
                _ = callback.call(withArguments: [])
                if ctx.exception != nil { ctx.exception = nil }
            }
            DispatchQueue.main.async { completion(true) }
        }
    }

    func stop(completion: (() -> Void)? = nil) {
        let previousGeneration = withState { generation }
        let (callbacks, switches, gone) = withState { () -> ([JSValue], [JSValue], [(handle: UInt64, selector: String, arg: Double)]) in
            let callbacks = cleanupCallbacks
            cleanupCallbacks.removeAll()
            let switches = switchCallbacks
            switchCallbacks.removeAll()
            let gone = goneActions
            goneActions.removeAll()
            hooks.removeAll()
            prefCallbacks.removeAll()
            return (callbacks, switches, gone)
        }
        let gen = bumpGeneration(shuttingDown: true)
        cancelAllTimers()
        withState {
            self.selCache.removeAll()
            self.classCache.removeAll()
        }
        queue.async { [weak self] in
            guard let self else { return }
            if self.withState({ self.generation == gen }) {
                let hasWork = !callbacks.isEmpty || !switches.isEmpty || !gone.isEmpty
                if hasWork {
                    self.withState {
                        self.cleanupInProgress = true
                        self.cleanupGeneration = previousGeneration
                    }
                    if !switches.isEmpty {
                        for callback in switches {
                            _ = callback.call(withArguments: [false])
                        }
                    }
                    if !gone.isEmpty {
                        for action in gone {
                            self.performGoneAction(handle: action.handle, selector: action.selector, arg: action.arg)
                        }
                    }
                    if !callbacks.isEmpty {
                        self.log("running \(callbacks.count) cleanup handler(s)")
                        for callback in callbacks {
                            _ = callback.call(withArguments: [])
                        }
                    }
                    self.withState {
                        self.cleanupInProgress = false
                        self.cleanupGeneration = nil
                    }
                }
                self.withState {
                    self.context = nil
                }
            }
            DispatchQueue.main.async { completion?() }
        }
    }

    // MARK: - Bridge

    private func install<T>(_ name: String, _ block: T, in ctx: JSContext) {
        ctx.setObject(unsafeBitCast(block, to: AnyObject.self), forKeyedSubscript: name as NSString)
    }

    private func jsToU64(_ value: JSValue?) -> UInt64 {
        guard let value else { return 0 }
        if value.isString {
            let text = (value.toString() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.lowercased().hasPrefix("0x") {
                return UInt64(text.dropFirst(2), radix: 16) ?? 0
            }
            return UInt64(text, radix: 16) ?? 0
        }
        if value.isNumber {
            let d = value.toDouble()
            if !d.isFinite || d < 0 { return 0 }
            return UInt64(d)
        }
        return 0
    }

    private func jsString(_ value: JSValue?) -> String {
        guard let value else { return "" }
        if value.isString || value.isNumber { return value.toString() ?? "" }
        return ""
    }

    private func hexString(_ value: UInt64) -> String {
        String(format: "0x%llx", value)
    }

    private func activeRemote() -> (RemoteCall, UInt64)? {
        let mgr = laramgr.shared
        guard mgr.dsready, mgr.rcready, let proc = mgr.sbProc else { return nil }
        return (proc, 0)
    }

    private func remoteSelector(_ proc: RemoteCall, _ name: String) -> UInt64 {
        if let cached = withState({ selCache[name] }) { return cached }
        let sel = name.withCString { remote_sel(proc, $0) }
        if sel != 0 { withState { selCache[name] = sel } }
        return sel
    }

    private func remoteClass(_ proc: RemoteCall, _ name: String) -> UInt64 {
        if let cached = withState({ classCache[name] }) { return cached }
        let cls = name.withCString { remote_getClass(proc, $0) }
        if cls != 0 { withState { classCache[name] = cls } }
        return cls
    }

    private func remoteMsg(selName: String, target: UInt64, args: [UInt64], onMain: Bool) -> UInt64 {
        guard target != 0 else { return 0 }
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard let (proc, _) = activeRemote() else { return 0 }
        let sel = remoteSelector(proc, selName)
        guard sel != 0 else { return 0 }
        var a = args
        while a.count < 4 { a.append(0) }
        if onMain {
            var result: UInt64 = 0
            _ = proc.doSync(onMainThread: {
                result = remote_msg(proc, target, sel, a[0], a[1], a[2], a[3])
                return true
            })
            return result
        }
        return remote_msg(proc, target, sel, a[0], a[1], a[2], a[3])
    }

    private func remoteResponds(target: UInt64, selector: String) -> Bool {
        guard target != 0 else { return false }
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard let (proc, _) = activeRemote() else { return false }
        // Cyanide scripts pass either a selector name or the hex pointer
        // returned by r_sel(); accept both forms.
        let sel: UInt64
        let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("0x") {
            sel = UInt64(trimmed.dropFirst(2), radix: 16) ?? 0
        } else {
            sel = remoteSelector(proc, selector)
        }
        guard sel != 0 else { return false }
        let respondsSel = remoteSelector(proc, "respondsToSelector:")
        guard sel != 0, respondsSel != 0 else { return false }
        return (remote_msg(proc, target, respondsSel, sel, 0, 0, 0) & 0xffffffff) != 0
    }

    private func remoteNSString(_ string: String) -> UInt64 {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard let (proc, _) = activeRemote() else { return 0 }
        let raw = string.withCString { remote_NSString(proc, $0) }
        guard raw != 0 else { return 0 }
        let retainSel = remoteSelector(proc, "retain")
        guard retainSel != 0 else { return 0 }
        let retained = remote_msg(proc, raw, retainSel, 0, 0, 0, 0)
        return retained != 0 ? retained : 0
    }

    private func installBridge(into ctx: JSContext, gen: UInt64, name: String) {
        let logBlock: @convention(block) (JSValue) -> Void = { [weak self] value in
            guard let self, self.isActive(gen) else { return }
            self.log("[\(name)] \(value.toString() ?? "")")
        }
        install("__sl_log", logBlock, in: ctx)
        install("log", logBlock, in: ctx)

        let prefStr: @convention(block) (JSValue) -> String = { [weak self] key in
            guard let self, self.isActive(gen) else { return "" }
            let k = key.toString() ?? ""
            return self.withState { self.values[k] ?? "" }
        }
        install("r_pref_str", prefStr, in: ctx)

        let prefNum: @convention(block) (JSValue) -> NSNumber = { [weak self] key in
            guard let self, self.isActive(gen) else { return NSNumber(value: 0) }
            let k = key.toString() ?? ""
            let raw = self.withState { self.values[k] ?? "" }
            return NSNumber(value: Double(raw) ?? 0)
        }
        install("r_pref_num", prefNum, in: ctx)

        let prefBool: @convention(block) (JSValue) -> NSNumber = { [weak self] key in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let k = key.toString() ?? ""
            let raw = self.withState { self.values[k] ?? "" }
            return NSNumber(value: JSTweakParams.boolValue(raw))
        }
        install("r_pref_bool", prefBool, in: ctx)

        let rClass: @convention(block) (JSValue) -> String = { [weak self] nameVal in
            guard let self, self.isActive(gen), let (proc, _) = self.activeRemote() else { return "0x0" }
            let clsName = nameVal.toString() ?? ""
            cyRemoteLock.lock()
            let cls = self.remoteClass(proc, clsName)
            cyRemoteLock.unlock()
            return self.hexString(cls)
        }
        install("r_class", rClass, in: ctx)

        let rSel: @convention(block) (JSValue) -> String = { [weak self] selVal in
            guard let self, self.isActive(gen), let (proc, _) = self.activeRemote() else { return "0x0" }
            let selName = selVal.toString() ?? ""
            cyRemoteLock.lock()
            let sel = self.remoteSelector(proc, selName)
            cyRemoteLock.unlock()
            return self.hexString(sel)
        }
        install("r_sel", rSel, in: ctx)

        let rResponds: @convention(block) (JSValue, JSValue) -> NSNumber = { [weak self] targetVal, selVal in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let target = self.jsToU64(targetVal)
            let sel = selVal.toString() ?? ""
            return NSNumber(value: self.remoteResponds(target: target, selector: sel))
        }
        install("r_responds", rResponds, in: ctx)

        let rMsg: @convention(block) (JSValue, JSValue, JSValue, JSValue, JSValue, JSValue) -> String = { [weak self] targetVal, selVal, a1, a2, a3, a4 in
            guard let self, self.isActive(gen) else { return "0x0" }
            let target = self.jsToU64(targetVal)
            let sel = selVal.toString() ?? ""
            let args = [self.jsToU64(a1), self.jsToU64(a2), self.jsToU64(a3), self.jsToU64(a4)]
            let res = self.remoteMsg(selName: sel, target: target, args: args, onMain: false)
            return self.hexString(res)
        }
        install("r_msg2", rMsg, in: ctx)

        let rMsgMain: @convention(block) (JSValue, JSValue, JSValue, JSValue, JSValue, JSValue) -> String = { [weak self] targetVal, selVal, a1, a2, a3, a4 in
            guard let self, self.isActive(gen) else { return "0x0" }
            let target = self.jsToU64(targetVal)
            let sel = selVal.toString() ?? ""
            let args = [self.jsToU64(a1), self.jsToU64(a2), self.jsToU64(a3), self.jsToU64(a4)]
            let res = self.remoteMsg(selName: sel, target: target, args: args, onMain: true)
            return self.hexString(res)
        }
        install("r_msg2_main", rMsgMain, in: ctx)

        let rNsStr: @convention(block) (JSValue) -> String = { [weak self] strVal in
            guard let self, self.isActive(gen) else { return "0x0" }
            let s = strVal.toString() ?? ""
            let ptr = self.remoteNSString(s)
            return self.hexString(ptr)
        }
        install("r_nsstr", rNsStr, in: ctx)

        let zeroPage: @convention(block) (JSValue, JSValue) -> NSNumber = { [weak self] pathVal, offsetVal in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let path = pathVal.toString() ?? ""
            let offset = self.jsToU64(offsetVal)
            guard path == cyMaterialKitAssetsPath else {
                self.log("dz_zero_system_file_page refused: path not allowlisted")
                return NSNumber(value: false)
            }
            guard offset == 0 else {
                self.log("dz_zero_system_file_page refused: only offset 0 is allowed")
                return NSNumber(value: false)
            }
            guard laramgr.shared.vfsready else {
                self.log("dz_zero_system_file_page failed: vfs not ready")
                return NSNumber(value: false)
            }
            let ok = laramgr.shared.vfszeropage(at: path, dumb: false)
            return NSNumber(value: ok)
        }
        install("dz_zero_system_file_page", zeroPage, in: ctx)

        // Persistent tweaks register a restore function here. It runs once on
        // stop, before timers/context are released, so system changes can be
        // rolled back when the user switches the tweak off.
        let onCleanup: @convention(block) (JSValue) -> NSNumber = { [weak self] value in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            guard value.isObject else {
                self.log("on_cleanup ignored: argument is not a function")
                return NSNumber(value: false)
            }
            self.withState { self.cleanupCallbacks.append(value) }
            self.log("cleanup handler registered")
            return NSNumber(value: true)
        }
        install("on_cleanup", onCleanup, in: ctx)

        installVisualBridges(into: ctx, gen: gen)

        let setIntervalBlock: @convention(block) (JSValue, JSValue) -> NSNumber = { [weak self] fn, delay in
            guard let self, self.isActive(gen) else { return NSNumber(value: 0) }
            return self.makeTimer(fn: fn, delay: delay, repeating: true, gen: gen)
        }
        install("setInterval", setIntervalBlock, in: ctx)

        let clearIntervalBlock: @convention(block) (JSValue) -> Void = { [weak self] timerVal in
            guard let self, self.isActive(gen) else { return }
            self.clearTimer(id: Int(timerVal.toInt32()))
        }
        install("clearInterval", clearIntervalBlock, in: ctx)

        let setTimeoutBlock: @convention(block) (JSValue, JSValue) -> NSNumber = { [weak self] fn, delay in
            guard let self, self.isActive(gen) else { return NSNumber(value: 0) }
            return self.makeTimer(fn: fn, delay: delay, repeating: false, gen: gen)
        }
        install("setTimeout", setTimeoutBlock, in: ctx)

        let clearTimeoutBlock: @convention(block) (JSValue) -> Void = { [weak self] timerVal in
            guard let self, self.isActive(gen) else { return }
            self.clearTimer(id: Int(timerVal.toInt32()))
        }
        install("clearTimeout", clearTimeoutBlock, in: ctx)

        // MARK: Compatibility runtime bridges (Samae/JinSB-style scripts)

        let slClass: @convention(block) (JSValue) -> String = { [weak self] nameVal in
            guard let self, self.isActive(gen) else { return "0x0" }
            let cls = self.bridgeClassHandle(name: nameVal.toString() ?? "")
            return cls == 0 ? "0x0" : self.hexString(cls)
        }
        install("__sl_class", slClass, in: ctx)

        let slCall: @convention(block) (JSValue, JSValue, JSValue) -> String = { [weak self] handleVal, selVal, argsVal in
            guard let self, self.isActive(gen) else { return "{\"__error\":\"runtime stopped\"}" }
            let handle = self.parseHandle(handleVal.toString() ?? "")
            return self.bridgeCall(handle: handle, selector: selVal.toString() ?? "", args: argsVal)
        }
        install("__sl_call", slCall, in: ctx)

        let slHasSelector: @convention(block) (JSValue, JSValue) -> NSNumber = { [weak self] handleVal, selVal in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let handle = self.parseHandle(handleVal.toString() ?? "")
            return NSNumber(value: self.bridgeHasSelector(handle: handle, selector: selVal.toString() ?? ""))
        }
        install("__sl_has_selector", slHasSelector, in: ctx)

        let slViews: @convention(block) (JSValue) -> [String] = { [weak self] nameVal in
            guard let self, self.isActive(gen) else { return [] }
            return self.bridgeViews(name: nameVal.toString() ?? "")
        }
        install("__sl_views", slViews, in: ctx)

        let slHook: @convention(block) (JSValue, JSValue, JSValue) -> NSNumber = { [weak self] classVal, selVal, fnVal in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            var className = classVal.toString() ?? ""
            var meta = false
            if className.hasPrefix("+") { meta = true; className.removeFirst() }
            else if className.hasPrefix("-") { className.removeFirst() }
            let selector = selVal.toString() ?? ""
            guard !className.isEmpty, !selector.isEmpty, fnVal.isObject else { return NSNumber(value: false) }
            guard self.bridgeClassHasMethod(name: className, selector: selector, meta: meta) else { return NSNumber(value: false) }
            self.withState {
                self.hooks.append(HookRecord(className: className, selector: selector, meta: meta, callback: fnVal))
            }
            self.startHookTimer(gen: gen)
            return NSNumber(value: true)
        }
        install("__sl_hook", slHook, in: ctx)

        let slOnSwitch: @convention(block) (JSValue) -> NSNumber = { [weak self] fnVal in
            guard let self, self.isActive(gen), fnVal.isObject else { return NSNumber(value: false) }
            self.withState { self.switchCallbacks.append(fnVal) }
            return NSNumber(value: true)
        }
        install("__sl_onSwitch", slOnSwitch, in: ctx)

        let slOnPrefs: @convention(block) (JSValue) -> NSNumber = { [weak self] fnVal in
            guard let self, self.isActive(gen), fnVal.isObject else { return NSNumber(value: false) }
            self.withState { self.prefCallbacks.append(fnVal) }
            return NSNumber(value: true)
        }
        install("__sl_onPrefs", slOnPrefs, in: ctx)

        let slAfter: @convention(block) (JSValue, JSValue, JSValue) -> NSNumber = { [weak self] secondsVal, fnVal, repeatVal in
            guard let self, self.isActive(gen), fnVal.isObject else { return NSNumber(value: 0) }
            let seconds = max(0.02, secondsVal.toDouble())
            let repeating = repeatVal.toBool()
            return self.makeTimerSeconds(fn: fnVal, seconds: seconds, repeating: repeating, gen: gen)
        }
        install("__sl_after", slAfter, in: ctx)

        let slClearTimer: @convention(block) (JSValue) -> Void = { [weak self] timerVal in
            guard let self, self.isActive(gen) else { return }
            self.clearTimer(id: Int(timerVal.toInt32()))
        }
        install("__sl_clearTimer", slClearTimer, in: ctx)

        let slWhenGone: @convention(block) (JSValue, JSValue, JSValue) -> NSNumber = { [weak self] handleVal, selVal, argVal in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let handle = self.parseHandle(handleVal.toString() ?? "")
            let selector = selVal.toString() ?? ""
            guard handle != 0, !selector.isEmpty else { return NSNumber(value: false) }
            let key = String(format: "%llx %@", handle, selector)
            self.withState {
                if !self.goneSeen.contains(key) {
                    self.goneSeen.insert(key)
                    self.goneActions.append((handle, selector, argVal.toDouble()))
                }
            }
            return NSNumber(value: true)
        }
        install("__sl_whenGone", slWhenGone, in: ctx)

        let slNoop: @convention(block) () -> Void = { }
        install("__noop", slNoop, in: ctx)
    }

    // MARK: - Compatibility runtime helpers

    private enum SlNodeTarget {
        case arg(Int)
        case array(Int, Int)
    }

    private static let jsRuntimePrelude = #"""
    var __sl_noop = function() {};
    function __wrap(h) {
      return new Proxy({ __h: h }, {
        get(t, k) {
          if (k === '__h') return h;
          if (k === 'call') return function(s, ...a) { return __send(h, String(s), a); };
          if (k === 'toString' || k === Symbol.toPrimitive) {
            return function() { return String(__send(h, 'description', [])); };
          }
          if (typeof k !== 'string' || k === 'then' || k === 'toJSON') return undefined;
          return function(...a) { return __send(h, k, a); };
        }
      });
    }
    function __sl_revive(v) {
      if (Array.isArray(v)) {
        var arr = [];
        for (var i = 0; i < v.length; i++) arr.push(__sl_revive(v[i]));
        return arr;
      }
      if (v && typeof v === 'object') {
        if (typeof v.__obj === 'string') return __wrap(v.__obj);
        var out = {};
        for (var k in v) {
          if (Object.prototype.hasOwnProperty.call(v, k)) out[k] = __sl_revive(v[k]);
        }
        return out;
      }
      return v;
    }
    function __sl_decode(json) {
      var v = JSON.parse(json);
      if (v && typeof v === 'object' && !Array.isArray(v)) {
        if (typeof v.__error === 'string') throw new Error(v.__error);
        if (v.__undefined === true) return undefined;
      }
      return __sl_revive(v);
    }
    function __send(h, name, args) {
      return __sl_decode(__sl_call(String(h), String(name), args || []));
    }
    function cls(name) {
      var h = __sl_class(String(name));
      return (h && h !== '0x0') ? __wrap(h) : null;
    }
    function views(name) {
      var a = __sl_views(String(name));
      if (!a) return [];
      var out = [];
      for (var i = 0; i < a.length; i++) {
        if (a[i] && a[i] !== '0x0') out.push(__wrap(a[i]));
      }
      return out;
    }
    function hook(c, sel, fn) { return __sl_hook(String(c), String(sel), fn); }
    function always(c, sel, v) { return false; }
    function onPrefs(fn) { __sl_onPrefs(fn); }
    function onSwitch(fn) { __sl_onSwitch(fn); }
    function whenGone(obj, sel, arg) {
      if (!obj) return;
      var h = (typeof obj === 'object' && obj.__h) ? obj.__h : null;
      if (!h && typeof obj === 'string') h = obj;
      if (h) __sl_whenGone(h, String(sel), arg || 0);
    }
    function after(seconds, fn) { __sl_after(Number(seconds), fn, false); }
    function every(seconds, fn) {
      var id = __sl_after(Number(seconds), fn, true);
      return function() { if (id) __sl_clearTimer(id); };
    }
    function pref(key) {
      var d = __sl_pref_data;
      if (!d || !d.values) return undefined;
      var k = String(key);
      if (!Object.prototype.hasOwnProperty.call(d.values, k)) return undefined;
      var raw = String(d.values[k]);
      var t = (d.types && d.types[k]) || '';
      if (t === 'toggle') return raw === 'true' || raw === '1' || raw === 'yes' || raw === 'on';
      if (t === 'slider' || t === 'number') {
        var n = Number(raw);
        return isFinite(n) ? n : 0;
      }
      if (!t) {
        if (raw === 'true') return true;
        if (raw === 'false') return false;
        if (raw.trim() !== '' && isFinite(Number(raw))) return Number(raw);
      }
      return raw;
    }
    function __sl_orig(h, sel) {
      if (sel === 'copyWithZone:') {
        try { return __send(h, 'copy', []); } catch (_) { return null; }
      }
      return undefined;
    }
    function __sl_orig_fn(h, sel) {
      return function() { return __sl_orig(h, sel); };
    }
    function log() {
      var parts = [];
      for (var i = 0; i < arguments.length; i++) {
        var x = arguments[i];
        if (typeof x === 'string') parts.push(x);
        else if (x && typeof x === 'object' && x.__h) parts.push(String(x));
        else if (typeof x === 'undefined') parts.push('undefined');
        else {
          try { parts.push(JSON.stringify(x)); } catch (_) { parts.push(String(x)); }
        }
      }
      __sl_log(parts.join(' '));
    }
    """#

    private func installRuntimePrelude(into ctx: JSContext, gen: UInt64) {
        _ = ctx.evaluateScript(Self.jsRuntimePrelude)
        if let exception = ctx.exception {
            log("runtime prelude failed: \(exception.toString() ?? "unknown")")
            ctx.exception = nil
        }
        let (values, types) = withState { (self.values, self.prefTypes) }
        let payload: [String: Any] = ["values": values, "types": types]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let json = String(data: data, encoding: .utf8) {
            _ = ctx.evaluateScript("var __sl_pref_data = \(json);")
        }
        let device = currentDeviceInfo()
        if let data = try? JSONSerialization.data(withJSONObject: device),
           let json = String(data: data, encoding: .utf8) {
            _ = ctx.evaluateScript("var device = \(json);")
        }
        _ = gen
    }

    private func currentDeviceInfo() -> [String: Any] {
        var info = utsname()
        uname(&info)
        let machine = withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return [
            "model": machine,
            "system": UIDevice.current.systemVersion,
            "width": screenInfo.width,
            "height": screenInfo.height,
            "scale": screenInfo.scale,
            "duo": false
        ]
    }

    private func parseHandle(_ text: String) -> UInt64 {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().hasPrefix("0x") { s.removeFirst(2) }
        return UInt64(s, radix: 16) ?? 0
    }

    private func withRemoteSession<T>(_ body: (RemoteCall) -> T) -> T? {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard let (proc, _) = activeRemote() else { return nil }
        ch_remote_set_session(proc)
        return body(proc)
    }

    private func bridgeClassHandle(name: String) -> UInt64 {
        withRemoteSession { proc in remoteClass(proc, name) } ?? 0
    }

    private func bridgeClassHasMethod(name: String, selector: String, meta: Bool) -> Bool {
        withRemoteSession { _ in
            name.withCString { cName in
                selector.withCString { cSel in
                    ch_js_class_has_method(cName, cSel, meta ? 1 : 0) != 0
                }
            }
        } ?? false
    }

    private func bridgeHasSelector(handle: UInt64, selector: String) -> Bool {
        guard handle != 0 else { return false }
        return withRemoteSession { _ in
            selector.withCString { cSel in
                ch_js_has_selector(handle, cSel) != 0
            }
        } ?? false
    }

    private func bridgeViews(name: String) -> [String] {
        guard !name.isEmpty else { return [] }
        return withRemoteSession { proc in
            let cls = remoteClass(proc, name)
            guard cls != 0 else { return [] }
            var out = [UInt64](repeating: 0, count: 512)
            let count = out.withUnsafeMutableBufferPointer { buf -> Int32 in
                guard let base = buf.baseAddress else { return 0 }
                return ch_collect_views_in_windows_main(cls, base, Int32(buf.count))
            }
            guard count > 0 else { return [] }
            var handles: [String] = []
            handles.reserveCapacity(Int(count))
            for i in 0..<Int(count) {
                let raw = out[i]
                guard raw != 0 else { continue }
                let kept = ch_js_keep(raw)
                let handle = kept != 0 ? kept : raw
                handles.append(hexString(handle))
            }
            return handles
        } ?? []
    }

    private func errorJSON(_ message: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: ["__error": message]),
           let json = String(data: data, encoding: .utf8) {
            return json
        }
        return "{\"__error\":\"Objective-C call failed\"}"
    }

    private func setSlArgNull(_ target: SlNodeTarget) {
        switch target {
        case .arg(let i): ch_js_arg_null(Int32(i))
        case .array(let i, let item): ch_js_array_null(Int32(i), Int32(item))
        }
    }
    private func setSlArgNumber(_ target: SlNodeTarget, _ value: Double) {
        switch target {
        case .arg(let i): ch_js_arg_number(Int32(i), value)
        case .array(let i, let item): ch_js_array_number(Int32(i), Int32(item), value)
        }
    }
    private func setSlArgBool(_ target: SlNodeTarget, _ value: Bool) {
        switch target {
        case .arg(let i): ch_js_arg_bool(Int32(i), value ? 1 : 0)
        case .array(let i, let item): ch_js_array_bool(Int32(i), Int32(item), value ? 1 : 0)
        }
    }
    private func setSlArgString(_ target: SlNodeTarget, _ value: String) {
        value.withCString { ptr in
            switch target {
            case .arg(let i): ch_js_arg_string(Int32(i), ptr)
            case .array(let i, let item): ch_js_array_string(Int32(i), Int32(item), ptr)
            }
        }
    }
    private func setSlArgObject(_ target: SlNodeTarget, _ handle: UInt64) {
        switch target {
        case .arg(let i): ch_js_arg_object(Int32(i), handle)
        case .array(let i, let item): ch_js_array_object(Int32(i), Int32(item), handle)
        }
    }
    private func setSlArgArray(_ target: SlNodeTarget, count: Int) {
        switch target {
        case .arg(let i): ch_js_arg_array(Int32(i), Int32(count))
        case .array(let i, let item): ch_js_arg_array(Int32(i), Int32(item))
        }
    }

    private func encodeSlValue(_ value: JSValue?, target: SlNodeTarget, depth: Int) {
        guard let value, !value.isUndefined, !value.isNull else {
            setSlArgNull(target)
            return
        }
        if value.isBoolean {
            setSlArgBool(target, value.toBool())
        } else if value.isNumber {
            let d = value.toDouble()
            if d.isFinite { setSlArgNumber(target, d) } else { setSlArgNull(target) }
        } else if value.isString {
            setSlArgString(target, value.toString() ?? "")
        } else if value.isArray {
            if case .array = target, depth >= 1 {
                setSlArgNull(target)
                return
            }
            if depth > 2 {
                setSlArgNull(target)
                return
            }
            let rawCount = Int(value.objectForKeyedSubscript("length")?.toInt32() ?? 0)
            let count = min(max(rawCount, 0), 512)
            setSlArgArray(target, count: count)
            for item in 0..<count {
                encodeSlValue(value.atIndex(item), target: targetForItem(target, item), depth: depth + 1)
            }
        } else if value.isObject {
            if let h = value.objectForKeyedSubscript("__h"), h.isString {
                setSlArgObject(target, parseHandle(h.toString() ?? ""))
            } else {
                setSlArgObject(target, 0)
            }
        } else {
            setSlArgNull(target)
        }
    }

    private func targetForItem(_ target: SlNodeTarget, _ item: Int) -> SlNodeTarget {
        switch target {
        case .arg(let i): return .array(i, item)
        case .array: return target
        }
    }

    private func bridgeCall(handle: UInt64, selector: String, args: JSValue) -> String {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard handle != 0, !selector.isEmpty else { return errorJSON("invalid receiver or selector") }
        guard let (proc, _) = activeRemote() else { return errorJSON("remote session is not connected") }
        ch_remote_set_session(proc)
        let rawCount = args.isArray ? Int(args.objectForKeyedSubscript("length")?.toInt32() ?? 0) : 0
        let argc = min(max(rawCount, 0), 8)
        ch_js_call_begin(handle, selector, Int32(argc))
        for i in 0..<argc {
            encodeSlValue(args.atIndex(i), target: .arg(i), depth: 0)
        }
        var err = [CChar](repeating: 0, count: 512)
        let ptr = err.withUnsafeMutableBufferPointer { buf in
            ch_js_call_finish(buf.baseAddress!, buf.count)
        }
        if let ptr {
            let result = String(cString: ptr)
            free(ptr)
            return result
        }
        let message = String(cString: err)
        return errorJSON(message.isEmpty ? "Objective-C call failed" : message)
    }

    private func startHookTimer(gen: UInt64) {
        if withState({ hookTimer != nil }) { return }
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + .milliseconds(300),
                        repeating: .milliseconds(350),
                        leeway: .milliseconds(40))
        source.setEventHandler { [weak self] in
            self?.pollHooks(gen: gen)
        }
        var installed = false
        withState {
            if isActive(gen) && hookTimer == nil {
                hookTimer = source
                installed = true
            }
        }
        if installed { source.resume() } else { source.cancel() }
    }

    private func pollHooks(gen: UInt64) {
        guard isActive(gen) else { return }
        let snapshot = withState { hooks }
        guard !snapshot.isEmpty else { return }
        guard let ctx = withState({ context }) else { return }
        let wrap = ctx.objectForKeyedSubscript("__wrap")
        let noop = ctx.objectForKeyedSubscript("__sl_noop")
        let origFactory = ctx.objectForKeyedSubscript("__sl_orig_fn")
        var handlesByClass: [String: [String]] = [:]
        for hook in snapshot {
            guard isActive(gen) else { return }
            let handles: [String]
            if let cached = handlesByClass[hook.className] {
                handles = cached
            } else {
                handles = bridgeViews(name: hook.className)
                handlesByClass[hook.className] = handles
            }
            for hex in handles {
                if hook.selector == "didMoveToWindow" {
                    if hook.seen.contains(hex) { continue }
                    hook.seen.add(hex)
                }
                guard let proxy = wrap?.call(withArguments: [hex]) else { continue }
                let orig = origFactory?.call(withArguments: [hex, hook.selector]) ?? noop
                autoreleasepool {
                    if let orig {
                        _ = hook.callback.call(withArguments: [proxy, orig])
                    } else {
                        _ = hook.callback.call(withArguments: [proxy])
                    }
                    if ctx.exception != nil { ctx.exception = nil }
                }
            }
        }
    }

    private func performGoneAction(handle: UInt64, selector: String, arg: Double) {
        cyRemoteLock.lock()
        defer { cyRemoteLock.unlock() }
        guard handle != 0, !selector.isEmpty, let (proc, _) = activeRemote() else { return }
        ch_remote_set_session(proc)
        ch_js_call_begin(handle, selector, 1)
        ch_js_arg_number(0, arg)
        var err = [CChar](repeating: 0, count: 256)
        let ptr = err.withUnsafeMutableBufferPointer { buf in
            ch_js_call_finish(buf.baseAddress!, buf.count)
        }
        if let ptr { free(ptr) }
    }

    /// Thin JavaScript bridge to the Larp-iOS native visual core. Each effect
    /// is applied by real SpringBoard code; Sileo-lite never fakes success here.
    private func installVisualBridges(into ctx: JSContext, gen: UInt64) {
        func boolOption(_ options: JSValue, _ key: String, default fallback: Bool) -> Bool {
            guard let value = options.objectForKeyedSubscript(key), !value.isUndefined else { return fallback }
            return value.toBool()
        }
        func doubleOption(_ options: JSValue, _ key: String, default fallback: Double) -> Double {
            guard let value = options.objectForKeyedSubscript(key), !value.isUndefined else { return fallback }
            return value.toDouble()
        }
        func intOption(_ options: JSValue, _ key: String, default fallback: Int32) -> Int32 {
            guard let value = options.objectForKeyedSubscript(key), !value.isUndefined else { return fallback }
            return value.toInt32()
        }
        func stringOption(_ options: JSValue, _ key: String, default fallback: String = "") -> String {
            guard let value = options.objectForKeyedSubscript(key),
                  !value.isUndefined, !value.isNull else { return fallback }
            return value.toString() ?? fallback
        }

        let gravityApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let mode = options.objectForKeyedSubscript("mode")?.toString() ?? "fall"
            let result = SileoLiteVisualTweaks.gravityApply(
                mode: mode,
                strength: doubleOption(options, "strength", default: 1.0),
                bounce: doubleOption(options, "bounce", default: 0.35))
            self.log("sileo_gravity_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_gravity_apply", gravityApply, in: ctx)

        let gravityStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.gravityStop()
            self.log("sileo_gravity_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_gravity_stop", gravityStop, in: ctx)

        let snowApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.snowApply(
                density: doubleOption(options, "density", default: 20),
                size: doubleOption(options, "size", default: 5),
                speed: doubleOption(options, "speed", default: 60),
                fillScreen: boolOption(options, "fillScreen", default: false))
            self.log("sileo_snow_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_snow_apply", snowApply, in: ctx)

        let snowStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.snowStop()
            self.log("sileo_snow_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_snow_stop", snowStop, in: ctx)

        let shapesApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.iconShapesApply(
                shape: Int(intOption(options, "shape", default: 0)),
                customMaskPath: stringOption(options, "customMask"))
            self.log("sileo_icon_shapes_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_icon_shapes_apply", shapesApply, in: ctx)

        let shapesStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.iconShapesStop()
            self.log("sileo_icon_shapes_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_icon_shapes_stop", shapesStop, in: ctx)

        let bounceApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.iconBounceApply(
                lift: doubleOption(options, "lift", default: 12))
            self.log("sileo_icon_bounce_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_icon_bounce_apply", bounceApply, in: ctx)

        let bounceStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.iconBounceStop()
            self.log("sileo_icon_bounce_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_icon_bounce_stop", bounceStop, in: ctx)

        let cylinderApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.cylinderApply(
                rotation: doubleOption(options, "rotation", default: 90),
                reverse: boolOption(options, "reverse", default: false))
            self.log("sileo_cylinder_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_cylinder_apply", cylinderApply, in: ctx)

        let cylinderStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.cylinderStop()
            self.log("sileo_cylinder_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_cylinder_stop", cylinderStop, in: ctx)

        let orbitApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let customImage = stringOption(options, "customPNG")
            let result = SileoLiteVisualTweaks.sileoOrbitApply(
                speed: doubleOption(options, "speed", default: 6.0),
                size: doubleOption(options, "size", default: 64.0),
                range: doubleOption(options, "range", default: 0.9),
                customImagePath: customImage)
            self.log("sileo_icon_orbit_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_icon_orbit_apply", orbitApply, in: ctx)

        let orbitStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.sileoOrbitStop()
            self.log("sileo_icon_orbit_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_icon_orbit_stop", orbitStop, in: ctx)

        let aniTimeApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let tint = stringOption(options, "tint")
            let result = SileoLiteVisualTweaks.aniTimeApply(
                animated: boolOption(options, "animated", default: true),
                height: doubleOption(options, "height", default: 92.0),
                offset: doubleOption(options, "offset", default: 0.0),
                tintHex: tint.isEmpty ? nil : tint,
                seconds: boolOption(options, "seconds", default: false))
            self.log("sileo_anitime_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_anitime_apply", aniTimeApply, in: ctx)

        let aniTimeStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.aniTimeStop()
            self.log("sileo_anitime_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_anitime_stop", aniTimeStop, in: ctx)

        let statusClockApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.statusClockApply(
                format: stringOption(options, "format"))
            self.log("sileo_status_clock_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_status_clock_apply", statusClockApply, in: ctx)

        let statusClockStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.statusClockStop()
            self.log("sileo_status_clock_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_status_clock_stop", statusClockStop, in: ctx)

        let statusBarColorsApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.statusBarColorsApply(
                wifi: stringOption(options, "wifi"),
                cellular: stringOption(options, "cellular"),
                network: stringOption(options, "network"),
                battery: stringOption(options, "battery"))
            self.log("sileo_statusbar_colors_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_statusbar_colors_apply", statusBarColorsApply, in: ctx)

        let statusBarColorsStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.statusBarColorsStop()
            self.log("sileo_statusbar_colors_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_statusbar_colors_stop", statusBarColorsStop, in: ctx)

        let islandGlowApply: @convention(block) (JSValue) -> NSNumber = { [weak self] options in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.islandGlowApply(
                color: stringOption(options, "color"),
                radius: doubleOption(options, "radius", default: 18),
                opacity: doubleOption(options, "opacity", default: 0.8),
                keepVisible: boolOption(options, "keepVisible", default: true))
            self.log("sileo_island_glow_apply -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_island_glow_apply", islandGlowApply, in: ctx)

        let islandGlowStop: @convention(block) () -> NSNumber = { [weak self] in
            guard let self, self.isActive(gen) else { return NSNumber(value: false) }
            let result = SileoLiteVisualTweaks.islandGlowStop()
            self.log("sileo_island_glow_stop -> \(result.0 ? "ok" : "failed"): \(result.1)")
            return NSNumber(value: result.0)
        }
        install("sileo_island_glow_stop", islandGlowStop, in: ctx)
    }

    private func makeTimer(fn: JSValue, delay: JSValue, repeating: Bool, gen: UInt64) -> NSNumber {
        var ms = delay.toUInt32()
        if repeating && ms < 16 { ms = 16 }
        if ms > 24 * 60 * 60 * 1000 { ms = 24 * 60 * 60 * 1000 }
        let interval = max(1, Int(ms))
        let id: Int = withState {
            nextTimerID += 1
            if nextTimerID == 0 { nextTimerID += 1 }
            return nextTimerID
        }
        let source = DispatchSource.makeTimerSource(queue: queue)
        if repeating {
            source.schedule(deadline: .now() + .milliseconds(interval),
                            repeating: .milliseconds(interval),
                            leeway: .milliseconds(max(1, interval / 10)))
        } else {
            source.schedule(deadline: .now() + .milliseconds(interval), repeating: .never)
        }
        source.setEventHandler { [weak self] in
            guard let self, self.isActive(gen) else { return }
            if !repeating {
                self.clearTimer(id: id, cancel: false)
                source.cancel()
            }
            _ = fn.call(withArguments: [])
            if let ctx = self.withState({ self.context }), ctx.exception != nil {
                ctx.exception = nil
            }
        }
        withState {
            if isActive(gen) {
                timers[id] = source
            } else {
                source.cancel()
            }
        }
        if isActive(gen) {
            source.resume()
            return NSNumber(value: id)
        }
        return NSNumber(value: 0)
    }

    private func makeTimerSeconds(fn: JSValue, seconds: Double, repeating: Bool, gen: UInt64) -> NSNumber {
        let clamped = max(0.02, min(seconds, 24 * 60 * 60.0))
        let ns = Int(clamped * 1_000_000_000.0)
        let id: Int = withState {
            nextTimerID += 1
            if nextTimerID == 0 { nextTimerID += 1 }
            return nextTimerID
        }
        let source = DispatchSource.makeTimerSource(queue: queue)
        let leeway = DispatchTimeInterval.milliseconds(max(1, Int(clamped * 100.0)))
        if repeating {
            source.schedule(deadline: .now() + .nanoseconds(ns),
                            repeating: .nanoseconds(ns),
                            leeway: leeway)
        } else {
            source.schedule(deadline: .now() + .nanoseconds(ns), repeating: .never)
        }
        source.setEventHandler { [weak self] in
            guard let self, self.isActive(gen) else { return }
            if !repeating {
                self.clearTimer(id: id, cancel: false)
                source.cancel()
            }
            _ = fn.call(withArguments: [])
            if let ctx = self.withState({ self.context }), ctx.exception != nil {
                ctx.exception = nil
            }
        }
        withState {
            if isActive(gen) {
                timers[id] = source
            } else {
                source.cancel()
            }
        }
        if isActive(gen) {
            source.resume()
            return NSNumber(value: id)
        }
        return NSNumber(value: 0)
    }

    private func clearTimer(id: Int, cancel: Bool = true) {
        let key = id
        var source: DispatchSourceTimer?
        stateLock.lock()
        source = timers.removeValue(forKey: key)
        stateLock.unlock()
        if cancel { source?.cancel() }
    }
}
