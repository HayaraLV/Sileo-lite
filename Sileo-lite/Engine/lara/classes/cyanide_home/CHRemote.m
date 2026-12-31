//
//  CHRemote.m
//  lara-f2 — Cyanide Home/SpringBoard port
//
//  Adapted from Cyanide's remote_objc.m (AGPL-3.0, kolbicz/Cyanide) and
//  rewired onto lara's RemoteCall primitive (no Cyanide exploit/offsets).
//

#import "CHRemote.h"
#import <dlfcn.h>
#import <pthread.h>
#import <stdlib.h>
#import <string.h>
#import <unistd.h>
#import <stdio.h>

static RemoteCall *gCHRemoteProc = nil;
static int gCHRemotePid = 0;
static uint64_t gCHRemoteTask = 0;
static int gCHRemoteLastPid = 0;
static uint64_t gCHRemoteLastTask = 0;
static uint64_t gCHRemoteGeneration = 0;
static pthread_mutex_t gCHRemoteLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t gOpLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t gOpCond = PTHREAD_COND_INITIALIZER;
static int gOpActiveCount = 0;
static bool gOpDraining = false;
static void (*gCHLogCallback)(const char *message) = NULL;
static int gCHDebugCalls = 0;
static int gCHDebugBudget = 0;

void ch_remote_set_debug_calls(int on) {
    gCHDebugCalls = on ? 1 : 0;
    gCHDebugBudget = on ? 300 : 0;
}

static void ch_debug_call(const char *kind, const char *selName, uint64_t obj, uint64_t a0) {
    if (!gCHDebugCalls || gCHDebugBudget <= 0) return;
    gCHDebugBudget--;
    char buf[220];
    snprintf(buf, sizeof(buf), "[RC] %s %s obj=0x%llx a0=0x%llx (%d left)\n",
             kind, selName ? selName : "?", (unsigned long long)obj,
             (unsigned long long)a0, gCHDebugBudget);
    fputs(buf, stdout);
    fflush(stdout);
}

void ch_set_log_callback(void (*cb)(const char *message)) {
    gCHLogCallback = cb;
}

void ch_logf(const char *fmt, ...) {
    char buf[2048];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    if (gCHLogCallback) {
        gCHLogCallback(buf);
    } else {
        fputs(buf, stdout);
        fflush(stdout);
    }
}

void ch_remote_set_session(RemoteCall *proc) {
    int pid = proc ? (int)proc.pid : 0;
    uint64_t task = proc ? proc.taskAddr : 0;
    pthread_mutex_lock(&gCHRemoteLock);
    // Rebinding the identical session must be idempotent so caches, retained
    // invocations, keep ring and scratch buffer are not leaked on every action.
    if (gCHRemoteProc == proc && gCHRemotePid == pid && gCHRemoteTask == task) {
        pthread_mutex_unlock(&gCHRemoteLock);
        return;
    }
    if (!proc) {
        // Detach the destroyed/lifecycle session but keep the last target
        // identity + generation: if the same SpringBoard process comes back
        // (background/foreground), its retained invocation cache and scratch
        // memory are still valid in that process and can be reused. A new
        // SpringBoard (respring) changes pid/task and gets a new generation.
        gCHRemoteProc = nil;
        gCHRemotePid = 0;
        gCHRemoteTask = 0;
        pthread_mutex_unlock(&gCHRemoteLock);
        return;
    }
    bool sameTarget = (pid > 0 && task != 0 &&
                       pid == gCHRemoteLastPid && task == gCHRemoteLastTask);
    if (!sameTarget) gCHRemoteGeneration++;
    gCHRemoteLastPid = pid;
    gCHRemoteLastTask = task;
    gCHRemoteProc = proc;
    gCHRemotePid = pid;
    gCHRemoteTask = task;
    pthread_mutex_unlock(&gCHRemoteLock);
}

RemoteCall *ch_remote_get_session(void) {
    pthread_mutex_lock(&gCHRemoteLock);
    RemoteCall *p = gCHRemoteProc;
    pthread_mutex_unlock(&gCHRemoteLock);
    return p;
}

bool ch_remote_session_is_broken(void) {
    RemoteCall *p = ch_remote_get_session();
    return p ? (p.isBroken != NO) : false;
}

int remote_call_current_pid(void) {
    RemoteCall *p = ch_remote_get_session();
    return p ? (int)p.pid : 0;
}

uint64_t remote_call_current_process_generation(void) {
    pthread_mutex_lock(&gCHRemoteLock);
    uint64_t gen = gCHRemoteGeneration;
    pthread_mutex_unlock(&gCHRemoteLock);
    return gen;
}

bool remote_call_uses_vphone_bridge(void) {
    return false;
}

bool ch_remote_read(uint64_t src, void *dst, uint64_t size) {
    RemoteCall *p = ch_remote_get_session();
    if (!p || !dst || p.isBroken) return false;
    return [p remoteRead:src to:dst size:size];
}

uint64_t ch_remote_read64(uint64_t src) {
    RemoteCall *p = ch_remote_get_session();
    if (!p || p.isBroken) return 0;
    uint64_t v = 0;
    if (![p remoteRead:src to:&v size:sizeof(v)]) return 0;
    return v;
}

bool ch_remote_write(uint64_t dst, const void *src, uint64_t size) {
    RemoteCall *p = ch_remote_get_session();
    if (!p || !src || p.isBroken) return false;
    return [p remote_write:dst from:src size:size];
}

bool ch_remote_write64(uint64_t dst, uint64_t value) {
    RemoteCall *p = ch_remote_get_session();
    if (!p || p.isBroken) return false;
    return [p remote_write64:dst value:value];
}

bool ch_remote_writeStr(uint64_t dst, const char *str) {
    RemoteCall *p = ch_remote_get_session();
    if (!p || !str || p.isBroken) return false;
    return [p remote_write:dst string:str];
}

// Blanket delay paid before every remote ObjC interaction. It exists to give
// SpringBoard a moment to finish whatever the previous call kicked off, but it
// was applied unconditionally — including to pure queries that have no side
// effects at all. At 50ms a tweak issuing a few hundred messages spends most of
// its wall-clock time asleep here. r_settle_us() tunes it at runtime.
static useconds_t gSettleUS = 50000;

// Settle policy. The default reproduces the historical behaviour exactly.
//   RSettleCompatible - 50 ms before every mutating message (as shipped).
//   RSettleFast       - same rule, 5 ms.
//   RSettleAsyncOnly  - only settle when work is genuinely still in flight,
//                       i.e. after an r_msg2_main_async() dispatch made with
//                       waitUntilDone:NO. Every other path goes through
//                       do_remote_call_stable(), which does not return until
//                       the target has finished running the selector, so there
//                       is nothing left to wait for.
static int gSettleMode = 0;
static bool gSettleOwed = false;
// Review F-25: settle policy (mode/delay), the async settle debt and the
// counters below are shared by every thread that sends remote messages.
// gSettleLock makes each read-modify-write atomic (in particular the
// read-and-clear of the debt, so concurrent callers can't both skip or both
// lose it). The sleep itself happens outside the lock, as before.
static pthread_mutex_t gSettleLock = PTHREAD_MUTEX_INITIALIZER;

// Rough accounting so the cost is visible in the log instead of guessed at.
static uint64_t gRemoteMsgCount = 0;
static uint64_t gSettleCount = 0;
static uint64_t gSettleSleptUS = 0;
// Every RemoteCall made through this file (r_msg, r_msg_main's internals,
// malloc/free, ...), not just the settled messages counted above.
static uint64_t gRoundTripCount = 0;
// Synchronous main-thread dispatches and the time spent blocked in them
// (round trip + SpringBoard main-queue wait + the selector itself).
static uint64_t gMainCallCount = 0;
static uint64_t gMainWaitUS = 0;

// Sends a prepared invocation to SpringBoard's main thread and waits.
static void r_invoke_on_main_wait(uint64_t inv, uint64_t performSel, uint64_t invokeSel)
{
    uint64_t t0 = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
    r_msg(inv, performSel, invokeSel, 0, 1, 0);
    uint64_t t1 = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
    __atomic_fetch_add(&gMainCallCount, 1, __ATOMIC_RELAXED);
    __atomic_fetch_add(&gMainWaitUS, (t1 - t0) / 1000, __ATOMIC_RELAXED);
}

#define R_OBJC_CACHE_CAP 192
#define R_OBJC_CACHE_NAME_MAX 96

typedef struct {
    int pid;
    uint64_t gen;   // remote_call_current_process_generation() (review F-25)
    char name[R_OBJC_CACHE_NAME_MAX];
    uint64_t value;
} RemoteObjCCacheEntry;

static pthread_mutex_t gObjCCacheLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t gRemoteCallLock = PTHREAD_MUTEX_INITIALIZER;
static bool gCHQuiesced = false;
static RemoteObjCCacheEntry gSelCache[R_OBJC_CACHE_CAP];
static RemoteObjCCacheEntry gClassCache[R_OBJC_CACHE_CAP];
static int gSelCacheNext = 0;
static int gClassCacheNext = 0;

static bool r_cacheable_name(const char *name)
{
    return name && name[0] && strlen(name) < R_OBJC_CACHE_NAME_MAX;
}

static uint64_t r_cache_lookup(RemoteObjCCacheEntry *cache, int pid, uint64_t gen, const char *name)
{
    if (pid <= 0 || !gen || !r_cacheable_name(name)) return 0;

    uint64_t value = 0;
    pthread_mutex_lock(&gObjCCacheLock);
    for (int i = 0; i < R_OBJC_CACHE_CAP; i++) {
        if (cache[i].pid == pid && cache[i].gen == gen && cache[i].value &&
            strcmp(cache[i].name, name) == 0) {
            value = cache[i].value;
            break;
        }
    }
    pthread_mutex_unlock(&gObjCCacheLock);
    return value;
}

static void r_cache_store(RemoteObjCCacheEntry *cache, int *nextSlot, int pid, uint64_t gen, const char *name, uint64_t value)
{
    if (pid <= 0 || !gen || !value || !r_cacheable_name(name)) return;

    pthread_mutex_lock(&gObjCCacheLock);
    for (int i = 0; i < R_OBJC_CACHE_CAP; i++) {
        if (cache[i].pid == pid && cache[i].gen == gen && strcmp(cache[i].name, name) == 0) {
            cache[i].value = value;
            pthread_mutex_unlock(&gObjCCacheLock);
            return;
        }
    }

    int slot = -1;
    for (int i = 0; i < R_OBJC_CACHE_CAP; i++) {
        // An entry of an older incarnation of this pid is dead: reuse it.
        if (cache[i].pid == 0 || cache[i].value == 0 ||
            (cache[i].pid == pid && cache[i].gen != gen)) {
            slot = i;
            break;
        }
    }
    if (slot < 0) {
        slot = *nextSlot;
        *nextSlot = (*nextSlot + 1) % R_OBJC_CACHE_CAP;
    }

    cache[slot].pid = pid;
    cache[slot].gen = gen;
    strncpy(cache[slot].name, name, sizeof(cache[slot].name) - 1);
    cache[slot].name[sizeof(cache[slot].name) - 1] = '\0';
    cache[slot].value = value;
    pthread_mutex_unlock(&gObjCCacheLock);
}

static void r_settle(void)
{
    useconds_t sleepUS = 0;
    bool report = false;
    uint64_t msgs = 0, settles = 0, slept = 0;
    pthread_mutex_lock(&gSettleLock);
    gRemoteMsgCount++;
    msgs = gRemoteMsgCount;
    // Async-only: pay the debt left by a fire-and-forget dispatch, nothing else.
    bool skip = false;
    if (gSettleMode == 2) {
        if (!gSettleOwed) skip = true;
        else gSettleOwed = false;
    }
    if (!skip) {
        if (gSettleUS) {
            sleepUS = gSettleUS;
            gSettleCount++;
            gSettleSleptUS += gSettleUS;
        }
        // Periodic cost report — a tweak that feels slow can be checked
        // against this instead of guessed at.
        if ((gRemoteMsgCount % 250) == 0) {
            report = true;
            settles = gSettleCount;
            slept = gSettleSleptUS;
        }
    }
    pthread_mutex_unlock(&gSettleLock);

    if (sleepUS) usleep(sleepUS);
    if (report) {
        ch_logf("[R_OBJC] %llu remote messages, %llu settles, %llu ms slept in settles\n",
               msgs, settles, slept / 1000);
    }
}

// respondsToSelector: and friends are pure queries: they mutate nothing, so
// there is nothing for SpringBoard to settle after. Count them, never sleep.
static void r_settle_query(void)
{
    pthread_mutex_lock(&gSettleLock);
    gRemoteMsgCount++;
    pthread_mutex_unlock(&gSettleLock);
}

// Deliberately conservative allowlist of selectors that only read state.
// Enumerating an array or asking a view for its superview cannot leave
// SpringBoard with work in flight, so paying the settle for them is pure loss —
// and these are exactly the selectors that appear inside the per-page and
// per-window loops that make a tweak apply feel slow. Anything that allocates,
// mutates, or triggers layout must NOT be added here.
static bool r_selector_is_pure_query(const char *selName)
{
    static const char *const kPureQueries[] = {
        "count",
        "objectAtIndex:",
        "objectForKey:",
        "superview",
        "subviews",
        "windows",
        "isKindOfClass:",
        "respondsToSelector:",
        "isDock",
        // Property getters on SBIconListView / SBIconListModel. These are the
        // hottest selectors in the SBC arrange path -- every page_model_at() is
        // a "model" and every icon count is an "icons" -- and neither mutates
        // anything, so settling after them was pure loss.
        "model",
        "icons",
        "iconListViewCount",
        "iconListViewAtIndex:",
        "visibleIconListViews",
        "iconListViews",
        // SBApplication flags read for every app by Hide New App Dots.
        "_isNewlyInstalled",
        "_isRecentlyUpdated",
        NULL,
    };
    for (int i = 0; kPureQueries[i]; i++) {
        if (strcmp(selName, kPureQueries[i]) == 0) return true;
    }
    return false;
}

// Settle unless the selector is a known read-only query.
static void r_settle_for(const char *selName)
{
    if (selName && r_selector_is_pure_query(selName)) {
        r_settle_query();
        return;
    }
    r_settle();
}

void r_perf_report(const char *label)
{
    pthread_mutex_lock(&gSettleLock);
    uint64_t msgs = gRemoteMsgCount, settles = gSettleCount, slept = gSettleSleptUS;
    pthread_mutex_unlock(&gSettleLock);
    ch_logf("[R_OBJC] %s: %llu remote messages, %llu settles, %llu ms slept\n",
           label ?: "totals", msgs, settles, slept / 1000);
}

void r_settle_set_mode(int mode)
{
    if (mode < 0 || mode > 2) mode = 0;
    pthread_mutex_lock(&gSettleLock);
    gSettleMode = mode;
    gSettleUS = (mode == 1) ? 5000 : 50000;
    gSettleOwed = false;
    useconds_t us = gSettleUS;
    pthread_mutex_unlock(&gSettleLock);
    ch_logf("[R_OBJC] settle mode=%d (%s), settle=%u us\n", mode,
           mode == 0 ? "compatible" : mode == 1 ? "fast" : "async-only",
           (unsigned)us);
}

int r_settle_get_mode(void)
{
    pthread_mutex_lock(&gSettleLock);
    int mode = gSettleMode;
    pthread_mutex_unlock(&gSettleLock);
    return mode;
}

// Records the settle debt of a successful fire-and-forget dispatch.
static void r_settle_owe(void)
{
    pthread_mutex_lock(&gSettleLock);
    gSettleOwed = true;
    pthread_mutex_unlock(&gSettleLock);
}

uint64_t r_perf_round_trips(void)
{
    return __atomic_load_n(&gRoundTripCount, __ATOMIC_RELAXED);
}

void r_perf_snapshot(RPerfSnapshot *out)
{
    if (!out) return;
    out->rcCalls = __atomic_load_n(&gRoundTripCount, __ATOMIC_RELAXED);
    out->mainCalls = __atomic_load_n(&gMainCallCount, __ATOMIC_RELAXED);
    out->mainWaitUS = __atomic_load_n(&gMainWaitUS, __ATOMIC_RELAXED);
    pthread_mutex_lock(&gSettleLock);
    out->settleSleptUS = gSettleSleptUS;
    pthread_mutex_unlock(&gSettleLock);
}

void r_perf_reset(void)
{
    pthread_mutex_lock(&gSettleLock);
    gRemoteMsgCount = 0;
    gSettleCount = 0;
    gSettleSleptUS = 0;
    pthread_mutex_unlock(&gSettleLock);
}

// Per-thread call status (see r_last_call_ok / r_last_main_ok).
static __thread bool t_r_last_ok = false;
static __thread bool t_r_main_ok = false;

bool r_last_call_ok(void) { return t_r_last_ok; }
bool r_last_main_ok(void) { return t_r_main_ok; }
// Whether the last r_msg_main_raw got as far as handing the call to the main
// thread: false means it failed during setup and nothing can have run.
static __thread bool t_r_main_sent = false;
bool r_last_main_sent(void) { return t_r_main_sent; }
static __thread bool t_r_async_maybe_ran = false;
bool r_last_async_maybe_ran(void) { return t_r_async_maybe_ran; }

static uint64_t r_call_stable(int timeout, const char *fnName,
                              uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3,
                              uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7)
{
    pthread_mutex_lock(&gRemoteCallLock);
    __atomic_fetch_add(&gRoundTripCount, 1, __ATOMIC_RELAXED);
    RemoteCall *proc = ch_remote_get_session();
    if (!proc || !fnName || gCHQuiesced) {
        t_r_last_ok = false;
        pthread_mutex_unlock(&gRemoteCallLock);
        return 0;
    }
    if (proc.isBroken) {
        // Preserve the first failure reason recorded in proc.lastError.
        t_r_last_ok = false;
        pthread_mutex_unlock(&gRemoteCallLock);
        return 0;
    }
    void *fnPtr = dlsym(RTLD_DEFAULT, fnName);
    if (!fnPtr) {
        t_r_last_ok = false;
        pthread_mutex_unlock(&gRemoteCallLock);
        return 0;
    }
    uint64_t args[8] = { a0, a1, a2, a3, a4, a5, a6, a7 };
    proc.lastError = nil;
    uint64_t ret = (uint64_t)[proc doRemoteCallStableWithTimeout:timeout
                                                     functionName:(char *)fnName
                                                  functionPointer:fnPtr
                                                             args:args
                                                         argCount:8];
    t_r_last_ok = (proc.lastError == nil && !proc.isBroken);
    pthread_mutex_unlock(&gRemoteCallLock);
    return ret;
}

// Whole-operation admission/drain gate. Lock order: gOpLock -> gRemoteCallLock
// -> gCHRemoteLock. Lifecycle teardown/suspend calls ch_remote_begin_drain()
// immediately on the main thread, then ch_remote_wait_drain()/quiesce(true) on
// cleanupQueue so teardown waits for the entire operation (not just one RPC).
bool ch_remote_begin_operation(void)
{
    pthread_mutex_lock(&gOpLock);
    bool admitted = (!gOpDraining && !__atomic_load_n(&gCHQuiesced, __ATOMIC_ACQUIRE));
    if (admitted) gOpActiveCount++;
    pthread_mutex_unlock(&gOpLock);
    return admitted;
}

void ch_remote_end_operation(void)
{
    pthread_mutex_lock(&gOpLock);
    if (gOpActiveCount > 0) {
        gOpActiveCount--;
        if (gOpActiveCount == 0) pthread_cond_broadcast(&gOpCond);
    }
    pthread_mutex_unlock(&gOpLock);
}

void ch_remote_begin_drain(void)
{
    pthread_mutex_lock(&gOpLock);
    gOpDraining = true;
    pthread_mutex_unlock(&gOpLock);
}

void ch_remote_wait_drain(void)
{
    pthread_mutex_lock(&gOpLock);
    gOpDraining = true;
    while (gOpActiveCount > 0) {
        pthread_cond_wait(&gOpCond, &gOpLock);
    }
    pthread_mutex_unlock(&gOpLock);
}

// Wait for any in-flight whole operation and remote call, then stop accepting
// new ones until the caller resumes.
void ch_remote_quiesce(bool on)
{
    if (on) {
        pthread_mutex_lock(&gOpLock);
        gOpDraining = true;
        while (gOpActiveCount > 0) {
            pthread_cond_wait(&gOpCond, &gOpLock);
        }
        pthread_mutex_lock(&gRemoteCallLock);
        __atomic_store_n(&gCHQuiesced, true, __ATOMIC_RELEASE);
        pthread_mutex_unlock(&gRemoteCallLock);
        pthread_mutex_unlock(&gOpLock);
    } else {
        pthread_mutex_lock(&gOpLock);
        pthread_mutex_lock(&gRemoteCallLock);
        __atomic_store_n(&gCHQuiesced, false, __ATOMIC_RELEASE);
        pthread_mutex_unlock(&gRemoteCallLock);
        gOpDraining = false;
        pthread_cond_broadcast(&gOpCond);
        pthread_mutex_unlock(&gOpLock);
    }
}

// Re-enable RPCs after a newly-created session binds. Unlike quiesce(false)
// this never clears the lifecycle drain flag: creating a RemoteCall inside an
// admitted operation must not reopen admission while teardown is draining.
void ch_remote_clear_quiesced(void)
{
    pthread_mutex_lock(&gOpLock);
    pthread_mutex_lock(&gRemoteCallLock);
    __atomic_store_n(&gCHQuiesced, false, __ATOMIC_RELEASE);
    pthread_mutex_unlock(&gRemoteCallLock);
    pthread_mutex_unlock(&gOpLock);
}

bool ch_remote_is_quiesced(void)
{
    return __atomic_load_n(&gCHQuiesced, __ATOMIC_ACQUIRE);
}

uint64_t ch_r_call_addr(int timeout, uint64_t pcAddr, const char *fnName,
                        uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3,
                        uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7)
{
    pthread_mutex_lock(&gRemoteCallLock);
    __atomic_fetch_add(&gRoundTripCount, 1, __ATOMIC_RELAXED);
    RemoteCall *proc = ch_remote_get_session();
    if (!proc || !pcAddr || gCHQuiesced) {
        t_r_last_ok = false;
        pthread_mutex_unlock(&gRemoteCallLock);
        return 0;
    }
    if (proc.isBroken) {
        t_r_last_ok = false;
        pthread_mutex_unlock(&gRemoteCallLock);
        return 0;
    }
    uint64_t args[8] = { a0, a1, a2, a3, a4, a5, a6, a7 };
    proc.lastError = nil;
    uint64_t ret = (uint64_t)[proc doRemoteCallStableWithTimeout:timeout
                                                     functionName:(char *)(fnName ?: "rc")
                                                  functionPointer:(void *)(uintptr_t)pcAddr
                                                             args:args
                                                         argCount:8];
    t_r_last_ok = (proc.lastError == nil && !proc.isBroken);
    pthread_mutex_unlock(&gRemoteCallLock);
    return ret;
}

uint32_t r_settle_us(uint32_t usec)
{
    pthread_mutex_lock(&gSettleLock);
    uint32_t old = (uint32_t)gSettleUS;
    gSettleUS = (useconds_t)usec;
    pthread_mutex_unlock(&gSettleLock);
    return old;
}

bool r_is_objc_ptr(uint64_t ptr)
{
    return ptr >= 0x100000000ULL;
}

uint64_t r_dlsym_call(int timeout, const char *fnName,
                      uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3,
                      uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7)
{
    return r_call_stable(timeout, fnName, a0, a1, a2, a3, a4, a5, a6, a7);
}

uint64_t r_alloc_str(const char *s)
{
    if (!s) return 0;
    uint64_t len = strlen(s) + 1;
    uint64_t buf = r_call_stable(R_TIMEOUT, "malloc", len, 0, 0, 0, 0, 0, 0, 0);
    if (buf) ch_remote_writeStr(buf, s);
    return buf;
}

void r_free(uint64_t ptr)
{
    if (!ptr) return;
    r_call_stable(R_TIMEOUT, "free", ptr, 0, 0, 0, 0, 0, 0, 0);
}

uint64_t r_sel(const char *name)
{
    int pid = remote_call_current_pid();
    uint64_t gen = remote_call_current_process_generation();
    uint64_t cached = r_cache_lookup(gSelCache, pid, gen, name);
    if (cached) { t_r_last_ok = true; return cached; }

    uint64_t s = r_alloc_str(name);
    if (!s) return 0;
    uint64_t sel = r_call_stable(R_TIMEOUT, "sel_registerName", s, 0, 0, 0, 0, 0, 0, 0);
    r_free(s);
    r_cache_store(gSelCache, &gSelCacheNext, pid, gen, name, sel);
    return sel;
}

uint64_t r_class(const char *name)
{
    int pid = remote_call_current_pid();
    uint64_t gen = remote_call_current_process_generation();
    uint64_t cached = r_cache_lookup(gClassCache, pid, gen, name);
    if (cached) { t_r_last_ok = true; return cached; }

    uint64_t s = r_alloc_str(name);
    if (!s) return 0;
    uint64_t c = r_call_stable(R_TIMEOUT, "objc_getClass", s, 0, 0, 0, 0, 0, 0, 0);
    r_free(s);
    r_cache_store(gClassCache, &gClassCacheNext, pid, gen, name, c);
    return c;
}

uint64_t r_msg(uint64_t obj, uint64_t sel,
               uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3)
{
    if (!obj || !sel) { t_r_last_ok = false; return 0; }
    return r_call_stable(R_TIMEOUT, "objc_msgSend",
                         obj, sel, a0, a1, a2, a3, 0, 0);
}

// A retain result is usable only when the RPC completed and returned an
// Objective-C pointer. If completion is unknown, the retain may or may not
// have run; callers must not hand the autoreleased object to later code or
// attempt a compensating release that could over-release it.
static uint64_t r_retain_checked(uint64_t obj, bool *callCompleted)
{
    if (callCompleted) *callCompleted = false;
    if (!r_is_objc_ptr(obj)) return 0;
    uint64_t retainSel = r_sel("retain");
    if (!retainSel) return 0;

    uint64_t retained = r_msg(obj, retainSel, 0, 0, 0, 0);
    bool completed = r_last_call_ok();
    if (callCompleted) *callCompleted = completed;
    if (!completed || !r_is_objc_ptr(retained)) return 0;
    return retained;
}

static uint64_t r_msg_retained_return(uint64_t obj, uint64_t sel,
                                      uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3)
{
    if (!obj || !sel) return 0;

    if (remote_call_uses_vphone_bridge()) {
        uint64_t retained = r_call_stable(R_TIMEOUT, "objc_msgSend_retain",
                                          obj, sel, a0, a1, a2, a3, 0, 0);
        return (r_last_call_ok() && r_is_objc_ptr(retained)) ? retained : 0;
    }

    uint64_t ret = r_msg(obj, sel, a0, a1, a2, a3);
    if (!r_last_call_ok() || !r_is_objc_ptr(ret)) return 0;

    bool retainCompleted = false;
    uint64_t retained = r_retain_checked(ret, &retainCompleted);
    if (!retained) {
        // Only compensate when the retain definitely completed. An unknown
        // retain outcome cannot be safely balanced without risking overrelease.
        if (retainCompleted) {
            r_msg(ret, r_sel("release"), 0, 0, 0, 0);
        }
        return 0;
    }
    return retained;
}

uint64_t r_msg2(uint64_t obj, const char *selName,
                uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3)
{
    if (!obj || !selName) return 0;
    ch_debug_call("msg", selName, obj, a0);
    uint64_t sel = r_sel(selName);
    if (!sel) return 0;
    r_settle_for(selName);
    return r_msg(obj, sel, a0, a1, a2, a3);
}

static uint64_t r_method_signature(uint64_t obj, uint64_t sel)
{
    if (!r_is_objc_ptr(obj) || !sel) return 0;

    uint64_t sigSel = r_sel("methodSignatureForSelector:");
    uint64_t sig = r_msg_retained_return(obj, sigSel, sel, 0, 0, 0);
    if (r_is_objc_ptr(sig)) return sig;

    uint64_t cls = r_call_stable(R_TIMEOUT, "object_getClass",
                                 obj, 0, 0, 0, 0, 0, 0, 0);
    if (!r_is_objc_ptr(cls)) return 0;

    uint64_t method = r_call_stable(R_TIMEOUT, "class_getInstanceMethod",
                                    cls, sel, 0, 0, 0, 0, 0, 0);
    if (!method) return 0;

    uint64_t types = r_call_stable(R_TIMEOUT, "method_getTypeEncoding",
                                   method, 0, 0, 0, 0, 0, 0, 0);
    if (!types) return 0;

    uint64_t NSMethodSignature = r_class("NSMethodSignature");
    if (!r_is_objc_ptr(NSMethodSignature)) return 0;
    return r_msg_retained_return(NSMethodSignature,
                                 r_sel("signatureWithObjCTypes:"),
                                 types, 0, 0, 0);
}

static bool r_write_remote_arg(uint64_t remoteBuf, const void *arg, size_t argSize, size_t remoteSize)
{
    if (!remoteBuf || remoteSize == 0) return false;

    uint8_t stackBuf[64];
    void *localBuf = stackBuf;
    if (remoteSize > sizeof(stackBuf)) {
        localBuf = calloc(1, remoteSize);
        if (!localBuf) return false;
    } else {
        memset(stackBuf, 0, remoteSize);
    }

    if (arg && argSize) {
        size_t copySize = (argSize < remoteSize) ? argSize : remoteSize;
        memcpy(localBuf, arg, copySize);
    }

    bool ok = ch_remote_write(remoteBuf, localBuf, remoteSize);
    if (localBuf != stackBuf) free(localBuf);
    return ok;
}

// Cached main-thread invocations.
//
// The slow path below builds a fresh NSInvocation for every main-thread
// message: signature, invocation, numberOfArguments, setTarget, setSelector,
// a malloc/write/setArgument/free per argument, retainArguments, the perform,
// methodReturnLength, a malloc/getReturnValue/free, release -- ~23 RemoteCall
// round trips. Here one retained invocation is kept per (process, class,
// selector) with its argument count and return length, and a call only
// retargets it, copies the arguments in from a per-process scratch buffer and
// performs it: object_getClass + setTarget + one setArgument per argument +
// perform + getReturnValue, 4-8 round trips.
//
// Safe to reuse because the perform waits for completion (waitUntilDone:YES)
// and gInvLock is held for the whole call, so no two calls share an
// invocation at once.
//
// Object lifetimes must match the slow path, which callers were written
// against. That path's invocation had retainArguments, so it retained the
// returned object INSIDE -invoke on the main thread, and then leaked (its
// worker-thread autorelease pool never drains), keeping that object alive for
// good. Callers rely on it: r_msg2_main_retained fetches -windows / -subviews
// and only retains the autoreleased array on a SECOND main-thread hop; with
// nothing holding it, SpringBoard's run loop drained its pool in between and
// the retain hop's object_getClass PAC-faulted on the freed array (SpringBoard
// crash 2026-10-09 11:43:55, Double Tap to Lock). So each cached invocation
// has retainArguments too (target, object arguments and the return value are
// retained as they are set), and every returned object gets one more retain
// held in gInvKeep and released, on the main thread, only after
// R_INV_KEEP_CAP newer returns. Keyed by class (not object), because a
// freed object's address can be reused by another class with a different
// signature; a class object is keyed by its metaclass. A new SpringBoard
// (respring) has a new pid, so its entries never match. Anything unusual --
// an argument larger than a slot, a return value larger than the return
// slot, a failed build -- falls back to the slow path.
//
// Review F-25: "a new pid" is not enough — a pid can be reused by an
// unrelated process. Every entry, the scratch buffer and the keep ring are
// also tagged with remote_call_current_process_generation(); entries of an
// older incarnation of the same pid are dropped locally and never messaged.
#define R_INV_CACHE_CAP 128
#define R_INV_ARG_SLOT  64
#define R_INV_RET_SLOT  64
#define R_INV_SCRATCH   (4 * R_INV_ARG_SLOT + R_INV_RET_SLOT)
#define R_INV_KEEP_CAP  512

typedef struct {
    int pid;
    uint64_t gen;
    uint64_t cls;
    uint64_t sel;
    uint64_t inv;        // retained; 0 = this (class, selector) uses the slow path
    uint64_t numUserArgs;
    uint64_t retLen;
    bool retIsObject;    // return type '@': kept alive in gInvKeep
    uint64_t lastUse;
} RemoteInvocationEntry;

static pthread_mutex_t gInvLock = PTHREAD_MUTEX_INITIALIZER;
static RemoteInvocationEntry gInvCache[R_INV_CACHE_CAP];
static uint64_t gInvClock = 0;
static int gInvScratchPid = 0;
static uint64_t gInvScratchGen = 0;
static uint64_t gInvScratch = 0;   // 4 argument slots, then the return slot
static int gInvKeepPid = 0;
static uint64_t gInvKeepGen = 0;
static uint64_t gInvKeep[R_INV_KEEP_CAP];
static int gInvKeepNext = 0;

// Release on SpringBoard's main thread, async: a release can be the last one,
// and a UIView (or an array of them) must not be deallocated on our worker.
static void r_release_on_main_async(uint64_t obj)
{
    if (!obj) return;
    r_msg(obj, r_sel("performSelectorOnMainThread:withObject:waitUntilDone:"),
          r_sel("release"), 0, 0, 0);
}

static void r_inv_keep(int pid, uint64_t gen, uint64_t obj)
{
    if (gInvKeepPid != pid || gInvKeepGen != gen) {   // new process: the old entries died with it
        memset(gInvKeep, 0, sizeof(gInvKeep));
        gInvKeepNext = 0;
        gInvKeepPid = pid;
        gInvKeepGen = gen;
    }
    r_msg(obj, r_sel("retain"), 0, 0, 0, 0);
    uint64_t old = gInvKeep[gInvKeepNext];
    gInvKeep[gInvKeepNext] = obj;
    gInvKeepNext = (gInvKeepNext + 1) % R_INV_KEEP_CAP;
    r_release_on_main_async(old);
}

static RemoteInvocationEntry *r_inv_entry(int pid, uint64_t gen, uint64_t obj, uint64_t cls, uint64_t sel)
{
    RemoteInvocationEntry *victim = &gInvCache[0];
    for (int i = 0; i < R_INV_CACHE_CAP; i++) {
        RemoteInvocationEntry *e = &gInvCache[i];
        if (e->pid == pid && e->gen == gen && e->cls == cls && e->sel == sel) {
            e->lastUse = ++gInvClock;
            return e;
        }
        if (e->pid == 0) { victim = e; break; }
        if (e->lastUse < victim->lastUse) victim = e;
    }
    // Evict (an invocation from a dead process is just dropped).
    if (victim->pid == pid && victim->gen == gen && victim->inv) r_release_on_main_async(victim->inv);
    memset(victim, 0, sizeof(*victim));

    uint64_t inv = 0, numUserArgs = 0, retLen = 0;
    bool retIsObject = false;
    // Every setup call must verifiably complete. A lost reply would cache a
    // wrong shape for good: numberOfArguments read as 0 runs every later call
    // with zeroed arguments (e.g. removeIconAtIndex:0), and a retainArguments
    // that didn't run reopens the freed-return-value window the cache exists
    // to close. On any failure nothing is cached: this call takes the slow
    // path, and the next one tries to build the entry again.
    bool setupOK = true;
    uint64_t sig = r_method_signature(obj, sel);   // retained
    uint64_t NSInvocation = r_class("NSInvocation");
    if (r_is_objc_ptr(sig) && r_is_objc_ptr(NSInvocation)) {
        uint64_t numArgs = r_msg(sig, r_sel("numberOfArguments"), 0, 0, 0, 0);
        setupOK = setupOK && r_last_call_ok() && numArgs >= 2;
        numUserArgs = (numArgs > 2) ? (numArgs - 2) : 0;
        if (numUserArgs > 4) numUserArgs = 4;
        retLen = r_msg(sig, r_sel("methodReturnLength"), 0, 0, 0, 0);
        setupOK = setupOK && r_last_call_ok();
        // Is the return type '@'? Not via remote_read: the type string lives
        // in the dyld shared cache, which the shmem page mapping cannot map
        // (each attempt logged 3 errors and wiped the whole shmem cache).
        // strchr(t, '@') == t exactly when t[0] == '@': one call, no read.
        uint64_t retType = r_msg(sig, r_sel("methodReturnType"), 0, 0, 0, 0);
        setupOK = setupOK && r_last_call_ok();
        retIsObject = retType &&
            r_call_stable(R_TIMEOUT, "strchr", retType, '@', 0, 0, 0, 0, 0, 0) == retType;
        setupOK = setupOK && (!retType || r_last_call_ok());
        if (setupOK && retLen <= R_INV_RET_SLOT) {
            inv = r_msg_retained_return(NSInvocation, r_sel("invocationWithMethodSignature:"),
                                        sig, 0, 0, 0);
            if (r_is_objc_ptr(inv) && r_last_call_ok()) {
                r_msg(inv, r_sel("setSelector:"), sel, 0, 0, 0);
                setupOK = setupOK && r_last_call_ok();
                // Before any target/argument is set, so every later setter and
                // -invoke's return value are retained as they happen.
                r_msg(inv, r_sel("retainArguments"), 0, 0, 0, 0);
                setupOK = setupOK && r_last_call_ok();
            } else {
                setupOK = false;
            }
        }
    }
    if (r_is_objc_ptr(sig)) r_msg(sig, r_sel("release"), 0, 0, 0, 0);
    if (!setupOK) {
        if (r_is_objc_ptr(inv)) r_release_on_main_async(inv);
        ch_logf("[R_OBJC] invocation cache: setup reply lost — not cached, slow path this call\n");
        return victim;   // zeroed (pid 0, inv 0): the caller falls back, nothing is remembered
    }

    victim->pid = pid;
    victim->gen = gen;
    victim->cls = cls;
    victim->sel = sel;
    victim->inv = inv;
    victim->numUserArgs = numUserArgs;
    victim->retLen = retLen;
    victim->retIsObject = retIsObject;
    victim->lastUse = ++gInvClock;
    return victim;
}

// Outcome of the cached fast path. Only NOT_DISPATCHED may fall back to the
// slow path: once the invoke has been sent, the selector may already have run,
// and replaying a mutator would run it twice.
typedef enum {
    R_CACHED_NOT_DISPATCHED = 0,   // nothing ran; caller may use the slow path
    R_CACHED_OK,                   // ran, *retOut is its return value
    R_CACHED_FAILED,               // dispatch or result failed; *retOut = 0
} RCachedResult;

static RCachedResult r_msg_main_cached(uint64_t obj, uint64_t sel,
                                       const void *const args[4], const size_t sizes[4],
                                       uint64_t *retOut)
{
    int pid = remote_call_current_pid();
    uint64_t gen = remote_call_current_process_generation();
    if (pid <= 0 || !gen) return R_CACHED_NOT_DISPATCHED;
    for (int i = 0; i < 4; i++) if (sizes[i] > R_INV_ARG_SLOT) return R_CACHED_NOT_DISPATCHED;

    pthread_mutex_lock(&gInvLock);
    // Entries of an older incarnation of this pid point into a dead process
    // (or, after pid reuse, into an unrelated one): forget them locally.
    for (int i = 0; i < R_INV_CACHE_CAP; i++) {
        if (gInvCache[i].pid == pid && gInvCache[i].gen != gen) {
            memset(&gInvCache[i], 0, sizeof(gInvCache[i]));
        }
    }
    RCachedResult result = R_CACHED_NOT_DISPATCHED;
    do {
        if (gInvScratchPid != pid || gInvScratchGen != gen || !gInvScratch) {
            gInvScratch = r_call_stable(R_TIMEOUT, "calloc", 1, R_INV_SCRATCH, 0, 0, 0, 0, 0, 0);
            gInvScratchPid = gInvScratch ? pid : 0;
            gInvScratchGen = gInvScratch ? gen : 0;
            if (!gInvScratch) break;
        }
        uint64_t cls = r_call_stable(R_TIMEOUT, "object_getClass", obj, 0, 0, 0, 0, 0, 0, 0);
        if (!r_is_objc_ptr(cls)) break;
        RemoteInvocationEntry *e = r_inv_entry(pid, gen, obj, cls, sel);
        if (!e->inv) break;

        if (e->numUserArgs) {
            uint8_t local[4 * R_INV_ARG_SLOT];
            memset(local, 0, sizeof(local));
            for (uint64_t i = 0; i < e->numUserArgs; i++) {
                if (args[i] && sizes[i]) memcpy(local + i * R_INV_ARG_SLOT, args[i], sizes[i]);
            }
            if (!ch_remote_write(gInvScratch, local, (size_t)(e->numUserArgs * R_INV_ARG_SLOT))) break;
        }
        uint64_t retSlot = gInvScratch + 4 * R_INV_ARG_SLOT;
        if (e->retLen && !ch_remote_write64(retSlot, 0)) break;

        // The invocation is reused: a target or argument that failed to set
        // would leave the previous call's in place, and invoking would hit
        // the wrong object. Every setter must land before the invoke.
        r_msg(e->inv, r_sel("setTarget:"), obj, 0, 0, 0);
        if (!t_r_last_ok) break;
        uint64_t selSetArg = r_sel("setArgument:atIndex:");
        bool argsSet = true;
        for (uint64_t i = 0; i < e->numUserArgs && argsSet; i++) {
            r_msg(e->inv, selSetArg, gInvScratch + i * R_INV_ARG_SLOT, i + 2, 0, 0);
            argsSet = t_r_last_ok;
        }
        if (!argsSet) break;

        uint64_t performSel = r_sel("performSelectorOnMainThread:withObject:waitUntilDone:");
        uint64_t invokeSel = r_sel("invoke");
        if (!performSel || !invokeSel) break;
        // From here on the selector may have run: never fall back.
        result = R_CACHED_FAILED;
        *retOut = 0;
        r_invoke_on_main_wait(e->inv, performSel, invokeSel);
        if (!t_r_last_ok) {
            ch_logf("[R_OBJC] main-thread dispatch failed (completion unknown)\n");
            break;
        }

        uint64_t ret = 0;
        if (e->retLen) {
            // Without a confirmed getReturnValue:, the invocation's buffer
            // (or the zeroed slot) says nothing about this call.
            r_msg(e->inv, r_sel("getReturnValue:"), retSlot, 0, 0, 0);
            if (!t_r_last_ok) break;
            ret = ch_remote_read64(retSlot);
            // The invocation already holds it (retainArguments); this keeps it
            // alive past the next call on the same invocation, as the slow
            // path's leaked invocations did.
            if (e->retIsObject && ret) r_inv_keep(pid, gen, ret);
        }
        *retOut = ret;
        result = R_CACHED_OK;
    } while (0);
    pthread_mutex_unlock(&gInvLock);
    return result;
}

uint64_t r_msg_main_raw(uint64_t obj, uint64_t sel,
                        const void *a0, size_t a0Size,
                        const void *a1, size_t a1Size,
                        const void *a2, size_t a2Size,
                        const void *a3, size_t a3Size)
{
    t_r_main_sent = false;
    if (!r_is_objc_ptr(obj) || !sel) { t_r_main_ok = false; return 0; }

    const void *const cachedArgs[4] = { a0, a1, a2, a3 };
    const size_t cachedSizes[4] = { a0Size, a1Size, a2Size, a3Size };
    uint64_t cachedRet = 0;
    RCachedResult cached = r_msg_main_cached(obj, sel, cachedArgs, cachedSizes, &cachedRet);
    if (cached != R_CACHED_NOT_DISPATCHED) {
        t_r_main_sent = true;   // FAILED is only reported once the dispatch started
        t_r_main_ok = (cached == R_CACHED_OK);
        return cachedRet;
    }
    t_r_main_ok = false;

    uint64_t sig = r_method_signature(obj, sel);
    if (!r_is_objc_ptr(sig) || !r_last_call_ok()) return 0;

    uint64_t NSInvocation = r_class("NSInvocation");
    if (!r_is_objc_ptr(NSInvocation)) return 0;

    uint64_t inv = r_msg_retained_return(NSInvocation,
                                         r_sel("invocationWithMethodSignature:"),
                                         sig, 0, 0, 0);
    if (!r_is_objc_ptr(inv) || !r_last_call_ok()) return 0;

    uint64_t numArgs = r_msg2(sig, "numberOfArguments", 0, 0, 0, 0);
    if (!r_last_call_ok() || numArgs < 2 || numArgs > 6) {
        r_msg2(inv, "release", 0, 0, 0, 0);
        return 0;
    }
    uint64_t maxUserArgs = (numArgs > 2) ? (numArgs - 2) : 0;

    r_msg2(inv, "setTarget:", obj, 0, 0, 0);
    bool argsOK = t_r_last_ok;
    r_msg2(inv, "setSelector:", sel, 0, 0, 0);
    argsOK = argsOK && t_r_last_ok;

    const void *argData[4] = { a0, a1, a2, a3 };
    size_t argSizes[4] = { a0Size, a1Size, a2Size, a3Size };
    for (uint64_t i = 0; i < maxUserArgs; i++) {
        size_t argBufLen = (argSizes[i] > 8) ? argSizes[i] : 8;
        uint64_t argBuf = r_call_stable(R_TIMEOUT, "malloc",
                                        argBufLen, 0, 0, 0, 0, 0, 0, 0);
        if (!argBuf) {
            argsOK = false;
            continue;
        }
        if (r_write_remote_arg(argBuf, argData[i], argSizes[i], argBufLen)) {
            r_msg2(inv, "setArgument:atIndex:", argBuf, i + 2, 0, 0);
            if (!t_r_last_ok) argsOK = false;
        } else {
            argsOK = false;
        }
        r_free(argBuf);
    }

    if (!argsOK) {
        r_msg2(inv, "release", 0, 0, 0, 0);
        return 0;
    }

    r_msg2(inv, "retainArguments", 0, 0, 0, 0);
    if (!r_last_call_ok()) {
        r_msg2(inv, "release", 0, 0, 0, 0);
        return 0;
    }

    uint64_t performSel = r_sel("performSelectorOnMainThread:withObject:waitUntilDone:");
    uint64_t invokeSel = r_sel("invoke");
    if (!performSel || !invokeSel) {
        r_msg2(inv, "release", 0, 0, 0, 0);
        return 0;
    }
    t_r_main_sent = true;
    r_invoke_on_main_wait(inv, performSel, invokeSel);
    if (!t_r_last_ok) {
        // The selector may or may not have run; report failure, don't retry.
        ch_logf("[R_OBJC] main-thread dispatch failed (completion unknown)\n");
        r_msg2(inv, "release", 0, 0, 0, 0);
        return 0;
    }

    uint64_t ret = 0;
    bool retOK = true;
    uint64_t retLen = r_msg2(sig, "methodReturnLength", 0, 0, 0, 0);
    if (!t_r_last_ok) retOK = false;
    if (retLen > 0) {
        uint64_t retBufLen = (retLen > 8) ? retLen : 8;
        uint64_t retBuf = r_call_stable(R_TIMEOUT, "malloc",
                                        retBufLen, 0, 0, 0, 0, 0, 0, 0);
        retOK = retOK && retBuf && ch_remote_write64(retBuf, 0);
        if (retOK) {
            r_msg2(inv, "getReturnValue:", retBuf, 0, 0, 0);
            retOK = t_r_last_ok;
            if (retOK) ret = ch_remote_read64(retBuf);
        }
        if (retBuf) r_free(retBuf);
    }

    r_msg2(inv, "release", 0, 0, 0, 0);
    t_r_main_ok = retOK;
    return ret;
}

uint64_t r_msg_main(uint64_t obj, uint64_t sel,
                    uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3)
{
    if (remote_call_uses_vphone_bridge()) {
        uint64_t ret = r_call_stable(R_TIMEOUT, "objc_msgSend_main",
                                     obj, sel, a0, a1, a2, a3, 0, 0);
        t_r_main_ok = t_r_last_ok;
        return ret;
    }

    uint64_t args[4] = { a0, a1, a2, a3 };
    return r_msg_main_raw(obj, sel,
                          &args[0], sizeof(args[0]),
                          &args[1], sizeof(args[1]),
                          &args[2], sizeof(args[2]),
                          &args[3], sizeof(args[3]));
}

uint64_t r_msg2_main(uint64_t obj, const char *selName,
                     uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3)
{
    if (!obj || !selName) { t_r_main_ok = false; return 0; }
    ch_debug_call("main", selName, obj, a0);
    uint64_t sel = r_sel(selName);
    if (!sel) { t_r_main_ok = false; return 0; }
    r_settle_for(selName);
    return r_msg_main(obj, sel, a0, a1, a2, a3);
}

// Fire-and-forget variant: dispatches the call to main thread with
// waitUntilDone:NO and skips the return-value plumbing. Use this when the
// selector returns void and we don't need to wait — main thread retains the
// NSInvocation for the duration of the call, so it's safe to release here.
// Returns false when the invocation couldn't be built or the dispatch didn't
// complete; on a setter failure nothing is dispatched. A false after the
// perform itself means the selector may or may not run — never blindly retry.
static bool r_msg2_main_async_args(uint64_t obj, const char *selName,
                                   const void *const argData[4], const size_t argSizes[4])
{
    t_r_async_maybe_ran = false;
    if (!r_is_objc_ptr(obj) || !selName) return false;
    uint64_t sel = r_sel(selName);
    if (!sel) return false;
    r_settle_for(selName);

    uint64_t sig = 0;
    {
        uint64_t sigSel = r_sel("methodSignatureForSelector:");
        sig = r_msg(obj, sigSel, sel, 0, 0, 0);
    }
    if (!r_is_objc_ptr(sig)) return false;

    uint64_t NSInvocation = r_class("NSInvocation");
    if (!r_is_objc_ptr(NSInvocation)) return false;
    uint64_t inv = r_msg_retained_return(NSInvocation,
                                         r_sel("invocationWithMethodSignature:"),
                                         sig, 0, 0, 0);
    if (!r_is_objc_ptr(inv)) return false;

    uint64_t numArgs = r_msg2(sig, "numberOfArguments", 0, 0, 0, 0);
    bool argsOK = t_r_last_ok;
    uint64_t maxUserArgs = (numArgs > 2) ? (numArgs - 2) : 0;
    if (maxUserArgs > 4) maxUserArgs = 4;

    r_msg2(inv, "setTarget:", obj, 0, 0, 0);
    argsOK = argsOK && t_r_last_ok;
    r_msg2(inv, "setSelector:", sel, 0, 0, 0);
    argsOK = argsOK && t_r_last_ok;

    for (uint64_t i = 0; argsOK && i < maxUserArgs; i++) {
        size_t argBufLen = (argSizes[i] > 8) ? argSizes[i] : 8;
        uint64_t argBuf = r_call_stable(R_TIMEOUT, "malloc",
                                        argBufLen, 0, 0, 0, 0, 0, 0, 0);
        if (!argBuf) {
            argsOK = false;
            continue;
        }
        if (r_write_remote_arg(argBuf, argData[i], argSizes[i], argBufLen)) {
            r_msg2(inv, "setArgument:atIndex:", argBuf, i + 2, 0, 0);
            if (!t_r_last_ok) argsOK = false;
        } else {
            argsOK = false;
        }
        r_free(argBuf);
    }

    if (argsOK) {
        r_msg2(inv, "retainArguments", 0, 0, 0, 0);
        argsOK = t_r_last_ok;
    }

    uint64_t performSel = r_sel("performSelectorOnMainThread:withObject:waitUntilDone:");
    uint64_t invokeSel = r_sel("invoke");
    if (!argsOK || !performSel || !invokeSel) {
        r_msg2(inv, "release", 0, 0, 0, 0);
        return false;
    }

    r_msg(inv, performSel, invokeSel, 0, 0, 0);
    bool ok = t_r_last_ok;
    t_r_async_maybe_ran = !ok;
    if (!ok) ch_logf("[R_OBJC] async main-thread dispatch failed (completion unknown)\n");
    // performSelectorOnMainThread: retains the receiver until it has run.
    r_msg2(inv, "release", 0, 0, 0, 0);

    // Fire-and-forget: the main thread may still be running this when we
    // return, so the next remote interaction owes a settle. Record the debt
    // for an UNKNOWN outcome too: a lost reply can mean the invocation is
    // still queued on the main thread, and an unsettled dependent read or
    // mutation would race it. A debt for a call that truly never ran only
    // costs one settle delay — the safe side.
    r_settle_owe();
    return ok;
}

bool r_msg2_main_async(uint64_t obj, const char *selName,
                       uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3)
{
    const uint64_t args[4] = { a0, a1, a2, a3 };
    const void *const data[4] = { &args[0], &args[1], &args[2], &args[3] };
    const size_t sizes[4] = { 8, 8, 8, 8 };
    return r_msg2_main_async_args(obj, selName, data, sizes);
}

bool r_msg2_main_raw_async(uint64_t obj, const char *selName,
                           const void *a0, size_t a0Size,
                           const void *a1, size_t a1Size,
                           const void *a2, size_t a2Size,
                           const void *a3, size_t a3Size)
{
    const void *const data[4] = { a0, a1, a2, a3 };
    const size_t sizes[4] = { a0Size, a1Size, a2Size, a3Size };
    return r_msg2_main_async_args(obj, selName, data, sizes);
}

uint64_t r_msg2_main_raw(uint64_t obj, const char *selName,
                         const void *a0, size_t a0Size,
                         const void *a1, size_t a1Size,
                         const void *a2, size_t a2Size,
                         const void *a3, size_t a3Size)
{
    if (!obj || !selName) { t_r_main_ok = false; return 0; }
    ch_debug_call("main_raw", selName, obj, a0Size);
    uint64_t sel = r_sel(selName);
    if (!sel) { t_r_main_ok = false; return 0; }
    r_settle_for(selName);
    return r_msg_main_raw(obj, sel, a0, a0Size, a1, a1Size, a2, a2Size, a3, a3Size);
}

// Same flow as r_msg_main_raw, but copies the full method return buffer back
// into outBuf instead of truncating to 8 bytes. Used for selectors that return
// a struct larger than a register pair (e.g. CGRect from -convertRect:toView:).
bool r_msg2_main_struct_ret(uint64_t obj, const char *selName,
                            void *outBuf, size_t outSize,
                            const void *a0, size_t a0Size,
                            const void *a1, size_t a1Size,
                            const void *a2, size_t a2Size,
                            const void *a3, size_t a3Size)
{
    t_r_main_ok = false;
    if (!r_is_objc_ptr(obj) || !selName || !outBuf || outSize == 0) return false;
    uint64_t sel = r_sel(selName);
    if (!sel) return false;
    r_settle_for(selName);

    uint64_t sig = r_method_signature(obj, sel);   // retained
    if (!r_is_objc_ptr(sig)) return false;

    bool ok = false;
    uint64_t inv = 0;
    uint64_t NSInvocation = r_class("NSInvocation");
    if (!r_is_objc_ptr(NSInvocation)) goto out;

    inv = r_msg_retained_return(NSInvocation,
                                r_sel("invocationWithMethodSignature:"),
                                sig, 0, 0, 0);
    if (!r_is_objc_ptr(inv)) { inv = 0; goto out; }

    {
        uint64_t numArgs = r_msg2(sig, "numberOfArguments", 0, 0, 0, 0);
        if (!t_r_last_ok) goto out;
        uint64_t maxUserArgs = (numArgs > 2) ? (numArgs - 2) : 0;
        if (maxUserArgs > 4) maxUserArgs = 4;

        r_msg2(inv, "setTarget:", obj, 0, 0, 0);
        bool argsOK = t_r_last_ok;
        r_msg2(inv, "setSelector:", sel, 0, 0, 0);
        argsOK = argsOK && t_r_last_ok;

        const void *argData[4] = { a0, a1, a2, a3 };
        size_t argSizes[4] = { a0Size, a1Size, a2Size, a3Size };
        for (uint64_t i = 0; argsOK && i < maxUserArgs; i++) {
            size_t argBufLen = (argSizes[i] > 8) ? argSizes[i] : 8;
            uint64_t argBuf = r_call_stable(R_TIMEOUT, "malloc",
                                            argBufLen, 0, 0, 0, 0, 0, 0, 0);
            if (!argBuf) {
                argsOK = false;
                continue;
            }
            if (r_write_remote_arg(argBuf, argData[i], argSizes[i], argBufLen)) {
                r_msg2(inv, "setArgument:atIndex:", argBuf, i + 2, 0, 0);
                if (!t_r_last_ok) argsOK = false;
            } else {
                argsOK = false;
            }
            r_free(argBuf);
        }
        if (!argsOK) goto out;

        r_msg2(inv, "retainArguments", 0, 0, 0, 0);
        if (!t_r_last_ok) goto out;

        uint64_t performSel = r_sel("performSelectorOnMainThread:withObject:waitUntilDone:");
        uint64_t invokeSel = r_sel("invoke");
        if (!performSel || !invokeSel) goto out;
        r_invoke_on_main_wait(inv, performSel, invokeSel);
        if (!t_r_last_ok) {
            // The selector may or may not have run; report failure, don't retry.
            ch_logf("[R_OBJC] main-thread dispatch failed (completion unknown)\n");
            goto out;
        }

        uint64_t retLen = r_msg2(sig, "methodReturnLength", 0, 0, 0, 0);
        if (!t_r_last_ok || retLen < outSize) goto out;
        // calloc: a getReturnValue: that doesn't fill the buffer must not
        // hand back stale heap bytes as a valid result.
        uint64_t retBuf = r_call_stable(R_TIMEOUT, "calloc",
                                        1, retLen, 0, 0, 0, 0, 0, 0);
        if (!t_r_last_ok || !retBuf) goto out;
        r_msg2(inv, "getReturnValue:", retBuf, 0, 0, 0);
        if (t_r_last_ok) ok = ch_remote_read(retBuf, outBuf, outSize);
        r_free(retBuf);
    }

out:
    if (inv) r_msg2(inv, "release", 0, 0, 0, 0);
    r_msg(sig, r_sel("release"), 0, 0, 0, 0);
    t_r_main_ok = ok;
    return ok;
}

// [obj selName:a0] on the target's main run loop, `delay` seconds from now:
// an NSInvocation (arguments retained) whose -invoke is scheduled with
// performSelector:withObject:afterDelay: -- unlike that call alone, this
// passes non-object arguments such as a BOOL. The timer keeps the invocation
// alive; ours is released right away. Returns R_DELAY_NOT_SCHEDULED when
// nothing can fire, R_DELAY_SCHEDULED, or R_DELAY_UNKNOWN when the
// scheduling call was sent but its result was lost (treat as scheduled).
int r_invoke_after_delay(uint64_t obj, const char *selName, const void *a0, size_t a0Size, double delay)
{
    if (!r_is_objc_ptr(obj) || !selName || a0Size > 8) return R_DELAY_NOT_SCHEDULED;
    uint64_t sel = r_sel(selName);
    uint64_t invokeSel = r_sel("invoke");
    if (!sel || !invokeSel) return R_DELAY_NOT_SCHEDULED;
    uint64_t sig = r_method_signature(obj, sel);   // retained
    if (!r_is_objc_ptr(sig)) return R_DELAY_NOT_SCHEDULED;

    int result = R_DELAY_NOT_SCHEDULED;
    uint64_t inv = 0;
    uint64_t NSInvocation = r_class("NSInvocation");
    if (!r_is_objc_ptr(NSInvocation)) goto out;
    inv = r_msg_retained_return(NSInvocation, r_sel("invocationWithMethodSignature:"), sig, 0, 0, 0);
    if (!r_is_objc_ptr(inv)) { inv = 0; goto out; }
    {
        uint64_t numArgs = r_msg2(sig, "numberOfArguments", 0, 0, 0, 0);
        if (!t_r_last_ok || numArgs != (a0 ? 3u : 2u)) goto out;   // exactly the arguments we pass
        r_msg2(inv, "setTarget:", obj, 0, 0, 0);
        if (!t_r_last_ok) goto out;
        r_msg2(inv, "setSelector:", sel, 0, 0, 0);
        if (!t_r_last_ok) goto out;
        if (a0) {
            uint64_t argBuf = r_call_stable(R_TIMEOUT, "calloc", 1, 8, 0, 0, 0, 0, 0, 0);
            if (!t_r_last_ok || !argBuf) goto out;
            bool argOK = r_write_remote_arg(argBuf, a0, a0Size, 8);
            if (argOK) {
                r_msg2(inv, "setArgument:atIndex:", argBuf, 2, 0, 0);
                argOK = t_r_last_ok;
            }
            r_free(argBuf);
            if (!argOK) goto out;
        }
        r_msg2(inv, "retainArguments", 0, 0, 0, 0);
        if (!t_r_last_ok) goto out;
        // On the main thread: afterDelay: uses the calling thread's run loop,
        // and our synthetic call thread has none.
        uint64_t nilObject = 0;
        r_msg2_main_raw(inv, "performSelector:withObject:afterDelay:",
                        &invokeSel, sizeof(invokeSel), &nilObject, sizeof(nilObject),
                        &delay, sizeof(delay), NULL, 0);
        // A setup failure before the dispatch means no timer exists.
        result = r_last_main_ok() ? R_DELAY_SCHEDULED : r_last_main_sent() ? R_DELAY_UNKNOWN : R_DELAY_NOT_SCHEDULED;
    }
out:
    if (inv) r_msg2(inv, "release", 0, 0, 0, 0);
    r_msg(sig, r_sel("release"), 0, 0, 0, 0);
    return result;
}

uint64_t r_perform_main(uint64_t obj, uint64_t sel, uint64_t object, bool wait)
{
    if (!r_is_objc_ptr(obj) || !sel) return 0;
    if (remote_call_uses_vphone_bridge()) {
        return r_msg_main(obj, sel, object, 0, 0, 0);
    }

    uint64_t performSel = r_sel("performSelectorOnMainThread:withObject:waitUntilDone:");
    if (!performSel) return 0;
    uint64_t ret = r_msg(obj, performSel, sel, object, wait ? 1 : 0, 0);
    if (!wait) {
        // No-wait is fire-and-forget (r_msg2_main_async without the
        // invocation): the selector may run after we return — even when the
        // reply was lost — so the next remote interaction owes a settle.
        r_settle_owe();
    }
    return ret;
}

uint64_t r_cfstr(const char *s)
{
    if (!s) return 0;
    uint64_t buf = r_alloc_str(s);
    if (!buf) return 0;
    // CFStringCreateWithCString(alloc=NULL, cstr, encoding=kCFStringEncodingUTF8=0x08000100)
    uint64_t cf = r_call_stable(R_TIMEOUT, "CFStringCreateWithCString",
                                0, buf, 0x08000100, 0, 0, 0, 0, 0);
    r_free(buf);
    return cf;
}

uint64_t r_nsstr_retained(const char *s)
{
    if (!s) return 0;
    uint64_t buf = r_alloc_str(s);
    if (!buf) return 0;
    uint64_t NSString = r_class("NSString");
    if (!r_is_objc_ptr(NSString)) { r_free(buf); return 0; }
    uint64_t allocated = r_msg2(NSString, "alloc", 0, 0, 0, 0);
    if (!r_is_objc_ptr(allocated)) { r_free(buf); return 0; }
    uint64_t ns = r_msg2(allocated, "initWithUTF8String:", buf, 0, 0, 0);
    r_free(buf);
    return ns;
}

bool r_responds(uint64_t obj, const char *selName)
{
    if (!r_is_objc_ptr(obj)) return false;
    uint64_t sel = r_sel(selName);
    if (!sel) return false;
    uint64_t respondsSel = r_sel("respondsToSelector:");
    if (!respondsSel) return false;
    r_settle_query();  // pure query: nothing to settle
    uint64_t r = r_msg(obj, respondsSel, sel, 0, 0, 0);
    return (r & 0xff) != 0;
}

bool r_responds_main(uint64_t obj, const char *selName)
{
    if (!r_is_objc_ptr(obj)) return false;
    uint64_t sel = r_sel(selName);
    if (!sel) return false;
    uint64_t respondsSel = r_sel("respondsToSelector:");
    if (!respondsSel) return false;
    r_settle_query();  // pure query: nothing to settle
    uint64_t r = r_msg_main(obj, respondsSel, sel, 0, 0, 0);
    return (r & 0xff) != 0;
}

uint64_t r_ivar_value(uint64_t obj, const char *ivarName)
{
    if (!r_is_objc_ptr(obj)) return 0;
    uint64_t cls = r_call_stable(R_TIMEOUT, "object_getClass", obj, 0, 0, 0, 0, 0, 0, 0);
    if (!cls) return 0;
    uint64_t nameBuf = r_alloc_str(ivarName);
    if (!nameBuf) return 0;
    uint64_t ivar = r_call_stable(R_TIMEOUT, "class_getInstanceVariable",
                                  cls, nameBuf, 0, 0, 0, 0, 0, 0);
    r_free(nameBuf);
    if (!ivar) return 0;
    uint64_t offset = r_call_stable(R_TIMEOUT, "ivar_getOffset",
                                    ivar, 0, 0, 0, 0, 0, 0, 0);
    return ch_remote_read64(obj + offset);
}

uint64_t r_msg2_main_retained(uint64_t obj, const char *selName)
{
    uint64_t value = r_msg2_main(obj, selName, 0, 0, 0, 0);
    if (!r_last_main_ok() || !r_is_objc_ptr(value)) return 0;
    // retain is an atomic refcount bump, safe from any thread (r_release is
    // already off-main); a second main-thread hop only added ~5 round trips.
    bool retainCompleted = false;
    uint64_t retained = r_retain_checked(value, &retainCompleted);
    if (!retained) {
        if (retainCompleted) {
            r_msg(value, r_sel("release"), 0, 0, 0, 0);
        }
        return 0;
    }
    return retained;
}

void r_release(uint64_t obj)
{
    if (!r_is_objc_ptr(obj)) return;
    r_msg(obj, r_sel("release"), 0, 0, 0, 0);
}

int r_array_items_of_class(uint64_t array, uint64_t cls, uint64_t *out, int cap)
{
    if (!r_is_objc_ptr(array) || cap <= 0) return 0;
    uint64_t n = r_msg(array, r_sel("count"), 0, 0, 0, 0);
    if (n > 512) n = 512;
    uint64_t selObjAt = r_sel("objectAtIndex:");
    uint64_t selKind  = r_sel("isKindOfClass:");
    int found = 0;
    for (uint64_t i = 0; i < n && found < cap; i++) {
        uint64_t v = r_msg(array, selObjAt, i, 0, 0, 0);
        if (!r_is_objc_ptr(v)) continue;
        if (cls && !r_msg(v, selKind, cls, 0, 0, 0)) continue;
        out[found++] = v;
    }
    return found;
}

uint64_t r_invocation_retained(uint64_t sample, const char *selName,
                               const void *arg, size_t argSize)
{
    uint64_t sel = r_sel(selName);
    uint64_t NSInvocation = r_class("NSInvocation");
    if (!r_is_objc_ptr(sample) || !sel || !r_is_objc_ptr(NSInvocation)) return 0;
    uint64_t sig = r_msg(sample, r_sel("methodSignatureForSelector:"), sel, 0, 0, 0);
    if (!r_is_objc_ptr(sig)) return 0;
    uint64_t inv = r_msg(NSInvocation, r_sel("invocationWithMethodSignature:"), sig, 0, 0, 0);
    if (!r_is_objc_ptr(inv) || !r_last_call_ok()) return 0;
    bool retainCompleted = false;
    uint64_t retained = r_retain_checked(inv, &retainCompleted);
    if (!retained) {
        if (retainCompleted) {
            r_msg(inv, r_sel("release"), 0, 0, 0, 0);
        }
        return 0;   // not retained: don't hand out an autoreleased pointer
    }
    inv = retained;
    r_msg(inv, r_sel("setSelector:"), sel, 0, 0, 0);
    bool ok = r_last_call_ok();
    // NSInvocation copies the argument bytes, so the buffer is freed here.
    uint64_t mem = ok ? r_call_stable(R_TIMEOUT, "calloc", 1, argSize < 8 ? 8 : argSize,
                                      0, 0, 0, 0, 0, 0) : 0;
    ok = ok && mem && ch_remote_write(mem, arg, argSize);
    if (ok) {
        r_msg(inv, r_sel("setArgument:atIndex:"), mem, 2, 0, 0);
        ok = r_last_call_ok();   // a lost reply here could leave the argument unset
    }
    if (mem) r_free(mem);
    if (!ok) {
        r_release(inv);
        return 0;
    }
    return inv;
}

bool r_invocation_invoke_main(uint64_t inv, uint64_t target)
{
    if (!r_is_objc_ptr(inv) || !r_is_objc_ptr(target)) return false;
    r_msg(inv, r_sel("setTarget:"), target, 0, 0, 0);
    // A lost setTarget: reply may mean the target is still the PREVIOUS one;
    // invoking now could re-run the call on that object. Don't.
    if (!r_last_call_ok()) return false;
    r_invoke_on_main_wait(inv, r_sel("performSelectorOnMainThread:withObject:waitUntilDone:"),
                          r_sel("invoke"));
    return r_last_call_ok();
}

bool r_read_nsstring(uint64_t str, char *out, size_t outLen)
{
    if (!r_is_objc_ptr(str) || !out || outLen == 0) return false;
    memset(out, 0, outLen);

    uint64_t buf = r_dlsym_call(R_TIMEOUT, "malloc", outLen, 0, 0, 0, 0, 0, 0, 0);
    if (!buf) return false;
    r_dlsym_call(R_TIMEOUT, "memset", buf, 0, outLen, 0, 0, 0, 0, 0);

    bool copied = false;
    if (r_responds(str, "getCString:maxLength:encoding:")) {
        uint64_t ok = r_msg2(str, "getCString:maxLength:encoding:", buf, outLen, 4, 0);
        if ((ok & 0xff) && ch_remote_read(buf, out, outLen - 1)) {
            out[outLen - 1] = '\0';
            copied = out[0] != '\0';
        }
    }

    r_free(buf);
    return copied;
}


// MARK: - JavaScript tweak runtime bridge (JSTweakEngine)

#import <math.h>
#import <objc/runtime.h>

enum {
    CHJS_NODE_NULL = 0,
    CHJS_NODE_NUMBER = 1,
    CHJS_NODE_BOOL = 2,
    CHJS_NODE_STRING = 3,
    CHJS_NODE_OBJECT = 4,
    CHJS_NODE_ARRAY = 5,
};

enum {
    CHJS_MAX_ARGS = 8,
    CHJS_MAX_NEST = 4,
    CHJS_KEEP_CAP = 16384,
};

typedef struct CHJSNode {
    int kind;
    double number;
    int boolean;
    char *string;
    uint64_t object;
    struct CHJSNode *items;
    int count;
} CHJSNode;

typedef struct {
    uint64_t obj;
    char name[256];
    int argc;
    CHJSNode args[CHJS_MAX_ARGS];
    int active;
} CHJSCallState;

static _Thread_local CHJSCallState t_chjs_call;

static void chjs_node_clear(CHJSNode *n)
{
    if (!n) return;
    if (n->string) free(n->string);
    if (n->items) {
        for (int i = 0; i < n->count; i++) chjs_node_clear(&n->items[i]);
        free(n->items);
    }
    memset(n, 0, sizeof(*n));
}

static void chjs_call_clear(void)
{
    for (int i = 0; i < CHJS_MAX_ARGS; i++) chjs_node_clear(&t_chjs_call.args[i]);
    memset(&t_chjs_call, 0, sizeof(t_chjs_call));
}

static CHJSNode *chjs_arg_node(int index)
{
    if (!t_chjs_call.active || index < 0 || index >= t_chjs_call.argc) return NULL;
    return &t_chjs_call.args[index];
}

void ch_js_call_begin(uint64_t obj, const char *name, int argc)
{
    chjs_call_clear();
    if (argc < 0) argc = 0;
    if (argc > CHJS_MAX_ARGS) argc = CHJS_MAX_ARGS;
    t_chjs_call.obj = obj;
    t_chjs_call.argc = argc;
    t_chjs_call.active = 1;
    if (name) {
        strncpy(t_chjs_call.name, name, sizeof(t_chjs_call.name) - 1);
        t_chjs_call.name[sizeof(t_chjs_call.name) - 1] = '\0';
    }
}

void ch_js_arg_null(int index)
{
    CHJSNode *n = chjs_arg_node(index);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_NULL;
}

void ch_js_arg_number(int index, double value)
{
    CHJSNode *n = chjs_arg_node(index);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_NUMBER;
    n->number = value;
}

void ch_js_arg_bool(int index, int value)
{
    CHJSNode *n = chjs_arg_node(index);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_BOOL;
    n->boolean = value ? 1 : 0;
}

void ch_js_arg_string(int index, const char *value)
{
    CHJSNode *n = chjs_arg_node(index);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_STRING;
    n->string = value ? strdup(value) : NULL;
}

void ch_js_arg_object(int index, uint64_t obj)
{
    CHJSNode *n = chjs_arg_node(index);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_OBJECT;
    n->object = obj;
}

void ch_js_arg_array(int index, int count)
{
    CHJSNode *n = chjs_arg_node(index);
    if (!n) return;
    chjs_node_clear(n);
    if (count < 0) count = 0;
    if (count > 512) count = 512;
    n->kind = CHJS_NODE_ARRAY;
    n->count = count;
    if (count > 0) n->items = calloc((size_t)count, sizeof(CHJSNode));
}

static CHJSNode *chjs_array_item(int index, int item)
{
    CHJSNode *n = chjs_arg_node(index);
    if (!n || n->kind != CHJS_NODE_ARRAY || item < 0 || item >= n->count || !n->items) return NULL;
    return &n->items[item];
}

void ch_js_array_null(int index, int item)
{
    CHJSNode *n = chjs_array_item(index, item);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_NULL;
}

void ch_js_array_number(int index, int item, double value)
{
    CHJSNode *n = chjs_array_item(index, item);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_NUMBER;
    n->number = value;
}

void ch_js_array_bool(int index, int item, int value)
{
    CHJSNode *n = chjs_array_item(index, item);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_BOOL;
    n->boolean = value ? 1 : 0;
}

void ch_js_array_string(int index, int item, const char *value)
{
    CHJSNode *n = chjs_array_item(index, item);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_STRING;
    n->string = value ? strdup(value) : NULL;
}

void ch_js_array_object(int index, int item, uint64_t obj)
{
    CHJSNode *n = chjs_array_item(index, item);
    if (!n) return;
    chjs_node_clear(n);
    n->kind = CHJS_NODE_OBJECT;
    n->object = obj;
}

// Deduplicated retain table for remote objects exposed to JavaScript.
static uint64_t gCHJSKeep[CHJS_KEEP_CAP];
static int gCHJSKeepPid = 0;
static uint64_t gCHJSKeepGen = 0;
static int gCHJSKeepUsed = 0;

uint64_t ch_js_keep(uint64_t obj)
{
    if (!r_is_objc_ptr(obj)) return 0;
    int pid = remote_call_current_pid();
    uint64_t gen = remote_call_current_process_generation();
    if (pid != gCHJSKeepPid || gen != gCHJSKeepGen || gCHJSKeepUsed >= CHJS_KEEP_CAP - 8) {
        memset(gCHJSKeep, 0, sizeof(gCHJSKeep));
        gCHJSKeepPid = pid;
        gCHJSKeepGen = gen;
        gCHJSKeepUsed = 0;
    }
    uint64_t mask = CHJS_KEEP_CAP - 1;
    uint64_t slot = ((obj >> 4) * 11400714819323198485ULL) & mask;
    for (int i = 0; i < 32; i++) {
        uint64_t at = gCHJSKeep[(slot + (uint64_t)i) & mask];
        if (at == obj) return obj;
        if (at == 0) {
            bool completed = false;
            uint64_t kept = r_retain_checked(obj, &completed);
            if (!kept) {
                if (completed) {
                    // retain completed but returned no pointer: nothing safe to record
                }
                return 0;
            }
            gCHJSKeep[(slot + (uint64_t)i) & mask] = obj;
            gCHJSKeepUsed++;
            return kept;
        }
    }
    return obj;
}

void ch_js_release_on_main(uint64_t obj)
{
    if (!obj) return;
    r_release_on_main_async(obj);
}

static bool chjs_responds(uint64_t obj, const char *selName)
{
    if (!r_is_objc_ptr(obj) || !selName) return false;
    if (r_responds(obj, selName)) return true;
    uint64_t sel = r_sel(selName);
    if (!sel) return false;
    uint64_t cls = r_call_stable(R_TIMEOUT, "object_getClass", obj, 0, 0, 0, 0, 0, 0, 0);
    if (!r_is_objc_ptr(cls)) return false;
    uint64_t method = r_call_stable(R_TIMEOUT, "class_getInstanceMethod", cls, sel, 0, 0, 0, 0, 0, 0);
    return method != 0;
}

int ch_js_has_selector(uint64_t obj, const char *selName)
{
    return chjs_responds(obj, selName) ? 1 : 0;
}

int ch_js_class_has_method(const char *className, const char *selName, int meta)
{
    if (!className || !selName) return 0;
    uint64_t cls = r_class(className);
    if (!cls) return 0;
    uint64_t target = cls;
    if (meta) {
        target = r_call_stable(R_TIMEOUT, "object_getClass", cls, 0, 0, 0, 0, 0, 0, 0);
        if (!target) return 0;
    }
    uint64_t sel = r_sel(selName);
    if (!sel) return 0;
    uint64_t method = r_call_stable(R_TIMEOUT, "class_getInstanceMethod", target, sel, 0, 0, 0, 0, 0, 0);
    return method != 0;
}

static bool chjs_pick_selector(uint64_t obj, char *work, const int *inner, int innerCount,
                               int from, int left)
{
    if (left == 0) return chjs_responds(obj, work);
    for (int i = from; i + left <= innerCount; i++) {
        work[inner[i]] = ':';
        if (chjs_pick_selector(obj, work, inner, innerCount, i + 1, left - 1)) return true;
        work[inner[i]] = '_';
    }
    return false;
}

static void chjs_resolve_selector(uint64_t obj, const char *name, int argc, char *out, size_t cap)
{
    if (!out || cap == 0) return;
    out[0] = '\0';
    if (!name) return;
    strncpy(out, name, cap - 1);
    out[cap - 1] = '\0';
    if (strchr(name, ':') || !strchr(name, '_') || argc <= 0) return;
    size_t len = strlen(name);
    if (len == 0 || name[len - 1] != '_' || len >= cap) return;
    out[len - 1] = ':';
    int inner[64];
    int ic = 0;
    size_t lead = 0;
    while (lead < len && name[lead] == '_') lead++;
    for (size_t i = lead; i + 1 < len && ic < 64; i++) {
        if (name[i] == '_') inner[ic++] = (int)i;
    }
    if (ic < argc - 1) return;
    if (!chjs_pick_selector(obj, out, inner, ic, 0, argc - 1)) {
        for (int i = 0; i < ic; i++) out[inner[i]] = '_';
    }
}

static const char *chjs_skip_qualifiers(const char *t)
{
    while (t && *t && strchr("rnNoORV", *t)) t++;
    return t ? t : "";
}

typedef struct {
    char type;
    size_t offset;
} CHJSField;

static const char *chjs_flatten(const char *t, size_t base, CHJSField *out, int *n, int max,
                                size_t *size, size_t *align)
{
    t = chjs_skip_qualifiers(t);
    if (*t == '{') {
        const char *p = t + 1;
        while (*p && *p != '=' && *p != '}') p++;
        if (*p != '=') return NULL;
        p++;
        size_t off = 0, al = 1;
        while (*p && *p != '}') {
            if (*p == '"') {
                p++;
                while (*p && *p != '"') p++;
                if (*p) p++;
                continue;
            }
            size_t fs = 0, fa = 1;
            NSUInteger s2 = 0, a2 = 0;
            @try { NSGetSizeAndAlignment(p, &s2, &a2); } @catch (id e) { return NULL; }
            fa = a2 ?: 1;
            off = (off + fa - 1) / fa * fa;
            const char *next = chjs_flatten(p, base + off, out, n, max, &fs, &fa);
            if (!next) return NULL;
            off += s2;
            if (a2 > al) al = a2;
            p = next;
        }
        if (*p != '}') return NULL;
        if (size) *size = (off + al - 1) / al * al;
        if (align) *align = al;
        return p + 1;
    }
    if (!strchr("cislqCISLQBfd", *t) || *n >= max) return NULL;
    NSUInteger s = 0, a = 0;
    @try { NSGetSizeAndAlignment(t, &s, &a); } @catch (id e) { return NULL; }
    out[(*n)++] = (CHJSField){ *t, base };
    if (size) *size = s;
    if (align) *align = a;
    return t + 1;
}

static double chjs_num_get(char type, const void *p)
{
    switch (type) {
        case 'c': return *(const int8_t *)p;
        case 'i': return *(const int32_t *)p;
        case 's': return *(const int16_t *)p;
        case 'l': return *(const int32_t *)p;
        case 'q': return (double)*(const int64_t *)p;
        case 'C': return *(const uint8_t *)p;
        case 'I': return *(const uint32_t *)p;
        case 'S': return *(const uint16_t *)p;
        case 'L': return *(const uint32_t *)p;
        case 'Q': return (double)*(const uint64_t *)p;
        case 'B': return *(const uint8_t *)p != 0;
        case 'f': return *(const float *)p;
        case 'd': return *(const double *)p;
    }
    return 0;
}

static void chjs_num_set(char type, void *p, double v)
{
    switch (type) {
        case 'c': *(int8_t *)p = (int8_t)v; break;
        case 'i': case 'l': *(int32_t *)p = (int32_t)v; break;
        case 's': *(int16_t *)p = (int16_t)v; break;
        case 'q': *(int64_t *)p = (int64_t)v; break;
        case 'C': *(uint8_t *)p = (uint8_t)v; break;
        case 'I': case 'L': *(uint32_t *)p = (uint32_t)v; break;
        case 'S': *(uint16_t *)p = (uint16_t)v; break;
        case 'Q': *(uint64_t *)p = (uint64_t)v; break;
        case 'B': *(uint8_t *)p = v != 0; break;
        case 'f': *(float *)p = (float)v; break;
        case 'd': *(double *)p = v; break;
    }
}

typedef struct {
    char *p;
    size_t len;
    size_t cap;
} CHJSBuf;

static void chjs_buf_reserve(CHJSBuf *b, size_t extra)
{
    if (!b) return;
    size_t need = b->len + extra + 1;
    if (need <= b->cap) return;
    size_t cap = b->cap ? b->cap * 2 : 256;
    while (cap < need) cap *= 2;
    char *p = realloc(b->p, cap);
    if (!p) return;
    b->p = p;
    b->cap = cap;
}

static void chjs_buf_append(CHJSBuf *b, const char *s, size_t n)
{
    chjs_buf_reserve(b, n);
    if (!b->p) return;
    memcpy(b->p + b->len, s, n);
    b->len += n;
    b->p[b->len] = '\0';
}

static void chjs_buf_str(CHJSBuf *b, const char *s)
{
    if (s) chjs_buf_append(b, s, strlen(s));
}

static void chjs_buf_printf(CHJSBuf *b, const char *fmt, ...)
{
    char tmp[256];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(tmp, sizeof(tmp), fmt, ap);
    va_end(ap);
    if (n > 0) chjs_buf_append(b, tmp, (size_t)(n < (int)sizeof(tmp) ? n : (int)sizeof(tmp) - 1));
}

static void chjs_buf_json_string(CHJSBuf *b, const char *s)
{
    chjs_buf_append(b, "\"", 1);
    if (s) {
        for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
            unsigned char c = *p;
            switch (c) {
                case '"': chjs_buf_append(b, "\\\"", 2); break;
                case '\\': chjs_buf_append(b, "\\\\", 2); break;
                case '\b': chjs_buf_append(b, "\\b", 2); break;
                case '\f': chjs_buf_append(b, "\\f", 2); break;
                case '\n': chjs_buf_append(b, "\\n", 2); break;
                case '\r': chjs_buf_append(b, "\\r", 2); break;
                case '\t': chjs_buf_append(b, "\\t", 2); break;
                default:
                    if (c < 0x20) {
                        char esc[8];
                        snprintf(esc, sizeof(esc), "\\u%04x", c);
                        chjs_buf_str(b, esc);
                    } else {
                        chjs_buf_append(b, (const char *)&c, 1);
                    }
                    break;
            }
        }
    }
    chjs_buf_append(b, "\"", 1);
}

static void chjs_buf_json_number(CHJSBuf *b, double v)
{
    if (!isfinite(v)) { chjs_buf_str(b, "0"); return; }
    chjs_buf_printf(b, "%.17g", v);
}

static bool chjs_read_cstring(uint64_t remotePtr, char *out, size_t cap)
{
    if (!out || cap == 0) return false;
    out[0] = '\0';
    if (!remotePtr) return false;
    uint64_t dup = r_call_stable(R_TIMEOUT, "strdup", remotePtr, 0, 0, 0, 0, 0, 0, 0);
    if (dup) {
        bool ok = ch_remote_read(dup, out, cap - 1);
        out[cap - 1] = '\0';
        r_free(dup);
        if (ok) return true;
        out[0] = '\0';
    }
    if (ch_remote_read(remotePtr, out, cap - 1)) {
        out[cap - 1] = '\0';
        return true;
    }
    out[0] = '\0';
    return false;
}

typedef struct {
    uint64_t *objects;
    int objectCount;
    int objectCap;
    uint64_t *rawFree;
    int rawCount;
    int rawCap;
} CHJSKeepList;

static void chjs_keep_add_object(CHJSKeepList *k, uint64_t obj)
{
    if (!k || !obj) return;
    if (k->objectCount >= k->objectCap) {
        int cap = k->objectCap ? k->objectCap * 2 : 16;
        uint64_t *p = realloc(k->objects, (size_t)cap * sizeof(uint64_t));
        if (!p) return;
        k->objects = p;
        k->objectCap = cap;
    }
    k->objects[k->objectCount++] = obj;
}

static void chjs_keep_add_raw(CHJSKeepList *k, uint64_t ptr)
{
    if (!k || !ptr) return;
    if (k->rawCount >= k->rawCap) {
        int cap = k->rawCap ? k->rawCap * 2 : 8;
        uint64_t *p = realloc(k->rawFree, (size_t)cap * sizeof(uint64_t));
        if (!p) return;
        k->rawFree = p;
        k->rawCap = cap;
    }
    k->rawFree[k->rawCount++] = ptr;
}

static void chjs_keep_release(CHJSKeepList *k)
{
    if (!k) return;
    for (int i = 0; i < k->objectCount; i++) r_release(k->objects[i]);
    for (int i = 0; i < k->rawCount; i++) r_free(k->rawFree[i]);
    free(k->objects);
    free(k->rawFree);
    memset(k, 0, sizeof(*k));
}

static uint64_t chjs_make_number(const CHJSNode *n, CHJSKeepList *keep)
{
    if (!n) return 0;
    uint64_t cls = r_class("NSNumber");
    if (!r_is_objc_ptr(cls)) return 0;
    uint64_t num = 0;
    if (n->kind == CHJS_NODE_BOOL) {
        num = r_msg_retained_return(cls, r_sel("numberWithBool:"), n->boolean ? 1 : 0, 0, 0, 0);
    } else {
        double d = n->number;
        if (isfinite(d) && d == (double)(long long)d && fabs(d) < 4.5e15) {
            num = r_msg_retained_return(cls, r_sel("numberWithLongLong:"), (uint64_t)(long long)d, 0, 0, 0);
        } else {
            uint64_t ptr = r_msg2_main_raw(cls, "numberWithDouble:", &d, sizeof(d),
                                           NULL, 0, NULL, 0, NULL, 0);
            if (r_is_objc_ptr(ptr)) {
                bool completed = false;
                uint64_t kept = r_retain_checked(ptr, &completed);
                if (kept) num = kept;
                else if (completed) r_release(ptr);
            }
        }
    }
    if (num) chjs_keep_add_object(keep, num);
    return num;
}

static uint64_t chjs_make_object(const CHJSNode *n, CHJSKeepList *keep, int depth);

static uint64_t chjs_make_array(const CHJSNode *n, CHJSKeepList *keep, int depth)
{
    uint64_t cls = r_class("NSMutableArray");
    if (!r_is_objc_ptr(cls)) return 0;
    uint64_t arr = r_msg_retained_return(cls, r_sel("array"), 0, 0, 0, 0);
    if (!r_is_objc_ptr(arr)) return 0;
    chjs_keep_add_object(keep, arr);
    uint64_t addSel = r_sel("addObject:");
    for (int i = 0; i < n->count; i++) {
        uint64_t item = chjs_make_object(&n->items[i], keep, depth + 1);
        if (!item) {
            uint64_t nullCls = r_class("NSNull");
            if (r_is_objc_ptr(nullCls)) item = r_msg_retained_return(nullCls, r_sel("null"), 0, 0, 0, 0);
            if (item) chjs_keep_add_object(keep, item);
        }
        if (!item) continue;
        r_msg(arr, addSel, item, 0, 0, 0);
    }
    return arr;
}

static uint64_t chjs_make_object(const CHJSNode *n, CHJSKeepList *keep, int depth)
{
    if (!n || depth > CHJS_MAX_NEST) return 0;
    switch (n->kind) {
        case CHJS_NODE_NULL:
            return 0;
        case CHJS_NODE_NUMBER:
        case CHJS_NODE_BOOL:
            return chjs_make_number(n, keep);
        case CHJS_NODE_STRING: {
            if (!n->string) return 0;
            uint64_t s = r_nsstr_retained(n->string);
            if (s) chjs_keep_add_object(keep, s);
            return s;
        }
        case CHJS_NODE_OBJECT:
            return n->object;
        case CHJS_NODE_ARRAY:
            return chjs_make_array(n, keep, depth + 1);
    }
    return 0;
}

static bool chjs_marshal_arg(const CHJSNode *n, const char *rawType, uint8_t *buf,
                             size_t bufCap, CHJSKeepList *keep, int depth)
{
    const char *type = chjs_skip_qualifiers(rawType);
    if (!type || !*type) return false;
    switch (*type) {
        case 'v':
            return true;
        case '@': {
            if (type[1] == '?') return false;
            uint64_t ptr = 0;
            if (n && n->kind != CHJS_NODE_NULL) {
                ptr = chjs_make_object(n, keep, depth);
            }
            if (bufCap < sizeof(uint64_t)) return false;
            *(uint64_t *)buf = ptr;
            return true;
        }
        case '#': {
            uint64_t cls = 0;
            if (n && n->kind == CHJS_NODE_STRING && n->string) {
                cls = r_class(n->string);
            } else if (n && n->kind == CHJS_NODE_OBJECT) {
                cls = n->object;
            }
            if (bufCap < sizeof(uint64_t)) return false;
            *(uint64_t *)buf = cls;
            return true;
        }
        case ':': {
            uint64_t sel = 0;
            if (n && n->kind == CHJS_NODE_STRING && n->string) {
                sel = r_sel(n->string);
            } else if (n && n->kind == CHJS_NODE_OBJECT) {
                sel = n->object;
            }
            if (bufCap < sizeof(uint64_t)) return false;
            *(uint64_t *)buf = sel;
            return true;
        }
        case '*': {
            uint64_t ptr = 0;
            if (n && n->kind == CHJS_NODE_STRING && n->string) {
                ptr = r_alloc_str(n->string);
                chjs_keep_add_raw(keep, ptr);
            }
            if (bufCap < sizeof(uint64_t)) return false;
            *(uint64_t *)buf = ptr;
            return true;
        }
        case '^':
        case '?': {
            uint64_t ptr = 0;
            if (n && (n->kind == CHJS_NODE_NUMBER || n->kind == CHJS_NODE_BOOL)) {
                ptr = (uint64_t)(n->kind == CHJS_NODE_BOOL ? (n->boolean ? 1 : 0) : n->number);
            } else if (n && n->kind == CHJS_NODE_OBJECT) {
                ptr = n->object;
            }
            if (bufCap < sizeof(uint64_t)) return false;
            *(uint64_t *)buf = ptr;
            return true;
        }
        case '{': {
            CHJSField fields[32];
            int count = 0;
            if (!chjs_flatten(type, 0, fields, &count, 32, NULL, NULL)) return false;
            if (!n || n->kind != CHJS_NODE_ARRAY) {
                // Allow a single scalar for a one-field struct; otherwise fail.
                if (!n || count != 1) return false;
                chjs_num_set(fields[0].type, buf + fields[0].offset,
                             n->kind == CHJS_NODE_BOOL ? n->boolean : n->number);
                return true;
            }
            for (int i = 0; i < count; i++) {
                double v = 0;
                if (i < n->count && n->items) {
                    const CHJSNode *it = &n->items[i];
                    if (it->kind == CHJS_NODE_NUMBER) v = it->number;
                    else if (it->kind == CHJS_NODE_BOOL) v = it->boolean ? 1 : 0;
                }
                chjs_num_set(fields[i].type, buf + fields[i].offset, v);
            }
            return true;
        }
        default: {
            if (!strchr("cislqCISLQBfd", *type)) return false;
            double v = 0;
            if (n) {
                if (n->kind == CHJS_NODE_BOOL) v = n->boolean ? 1 : 0;
                else if (n->kind == CHJS_NODE_NUMBER) v = n->number;
                else if (n->kind == CHJS_NODE_STRING && n->string) v = atof(n->string);
                else if (n->kind != CHJS_NODE_NULL) return false;
            }
            chjs_num_set(*type, buf, v);
            return true;
        }
    }
}

static bool chjs_is_class(uint64_t obj, const char *name)
{
    uint64_t cls = r_class(name);
    if (!r_is_objc_ptr(obj) || !r_is_objc_ptr(cls)) return false;
    uint64_t sel = r_sel("isKindOfClass:");
    if (!sel) return false;
    uint64_t r = r_msg(obj, sel, cls, 0, 0, 0);
    return (r & 0xff) != 0;
}

static double chjs_call_double_value(uint64_t obj)
{
    uint64_t bits = r_msg2_main_raw(obj, "doubleValue", NULL, 0, NULL, 0, NULL, 0, NULL, 0);
    double d = 0;
    memcpy(&d, &bits, sizeof(d));
    return d;
}

static int chjs_call_bool_value(uint64_t obj)
{
    uint64_t bits = r_msg2_main_raw(obj, "boolValue", NULL, 0, NULL, 0, NULL, 0, NULL, 0);
    return (bits & 0xff) ? 1 : 0;
}

static void chjs_append_object_json(CHJSBuf *out, uint64_t obj, int depth);

static void chjs_append_array_json(CHJSBuf *out, uint64_t array, int depth)
{
    chjs_buf_str(out, "[");
    uint64_t count = r_msg(array, r_sel("count"), 0, 0, 0, 0);
    if (count > 512) count = 512;
    uint64_t objAt = r_sel("objectAtIndex:");
    for (uint64_t i = 0; i < count; i++) {
        if (i) chjs_buf_str(out, ",");
        uint64_t value = r_msg(array, objAt, i, 0, 0, 0);
        chjs_append_object_json(out, value, depth + 1);
    }
    chjs_buf_str(out, "]");
}

static void chjs_append_dictionary_json(CHJSBuf *out, uint64_t dict, int depth)
{
    if (depth > CHJS_MAX_NEST) { chjs_buf_str(out, "null"); return; }
    chjs_buf_str(out, "{");
    uint64_t keys = r_msg(dict, r_sel("allKeys"), 0, 0, 0, 0);
    if (r_is_objc_ptr(keys)) {
        uint64_t count = r_msg(keys, r_sel("count"), 0, 0, 0, 0);
        if (count > 256) count = 256;
        uint64_t objAt = r_sel("objectAtIndex:");
        uint64_t objectForKey = r_sel("objectForKey:");
        for (uint64_t i = 0; i < count; i++) {
            uint64_t key = r_msg(keys, objAt, i, 0, 0, 0);
            if (!key) continue;
            char keyBuf[512];
            if (!chjs_is_class(key, "NSString") || !r_read_nsstring(key, keyBuf, sizeof(keyBuf))) {
                keyBuf[0] = '\0';
            }
            if (!keyBuf[0]) continue;
            if (i) chjs_buf_str(out, ",");
            chjs_buf_json_string(out, keyBuf);
            chjs_buf_str(out, ":");
            uint64_t value = r_msg(dict, objectForKey, key, 0, 0, 0);
            chjs_append_object_json(out, value, depth + 1);
        }
    }
    chjs_buf_str(out, "}");
}

static void chjs_append_object_json(CHJSBuf *out, uint64_t obj, int depth)
{
    if (!obj) {
        chjs_buf_str(out, "null");
        return;
    }
    if (depth <= CHJS_MAX_NEST && chjs_is_class(obj, "NSString")) {
        char buf[8192];
        if (!r_read_nsstring(obj, buf, sizeof(buf))) buf[0] = '\0';
        chjs_buf_json_string(out, buf);
        return;
    }
    if (depth <= CHJS_MAX_NEST && chjs_is_class(obj, "NSNumber")) {
        uint64_t typePtr = r_msg(obj, r_sel("objCType"), 0, 0, 0, 0);
        char typeChar = 0;
        if (typePtr) {
            char tmp[8];
            if (chjs_read_cstring(typePtr, tmp, sizeof(tmp))) typeChar = tmp[0];
        }
        if (typeChar == 'B') {
            chjs_buf_str(out, chjs_call_bool_value(obj) ? "true" : "false");
        } else if (typeChar == 'c') {
            double d = chjs_call_double_value(obj);
            if (d == 0 || d == 1) {
                // BOOL is encoded as 'c' on some runtimes; treat 0/1 as boolean only
                // when the number's description is 0 or 1 is still ambiguous, so
                // keep numeric values numeric for scripts that expect numbers.
            }
            chjs_buf_json_number(out, d);
        } else {
            chjs_buf_json_number(out, chjs_call_double_value(obj));
        }
        return;
    }
    if (depth <= CHJS_MAX_NEST && chjs_is_class(obj, "NSArray")) {
        chjs_append_array_json(out, obj, depth + 1);
        return;
    }
    if (depth <= CHJS_MAX_NEST && chjs_is_class(obj, "NSDictionary")) {
        chjs_append_dictionary_json(out, obj, depth + 1);
        return;
    }
    uint64_t kept = ch_js_keep(obj);
    if (!kept) kept = obj;
    chjs_buf_printf(out, "{\"__obj\":\"0x%llx\"}", (unsigned long long)kept);
}

static void chjs_append_return_json(CHJSBuf *out, const char *rawType,
                                    const uint8_t *buf, size_t bufLen)
{
    const char *type = chjs_skip_qualifiers(rawType);
    if (!type || !*type) { chjs_buf_str(out, "null"); return; }
    switch (*type) {
        case 'v':
            chjs_buf_str(out, "{\"__undefined\":true}");
            return;
        case '@': {
            uint64_t obj = 0;
            if (bufLen >= sizeof(uint64_t)) memcpy(&obj, buf, sizeof(uint64_t));
            chjs_append_object_json(out, obj, 0);
            return;
        }
        case '#': {
            uint64_t cls = 0;
            if (bufLen >= sizeof(uint64_t)) memcpy(&cls, buf, sizeof(uint64_t));
            if (!cls) { chjs_buf_str(out, "null"); return; }
            chjs_buf_printf(out, "{\"__obj\":\"0x%llx\"}", (unsigned long long)cls);
            return;
        }
        case ':':
            chjs_buf_str(out, "null");
            return;
        case '*': {
            uint64_t ptr = 0;
            if (bufLen >= sizeof(uint64_t)) memcpy(&ptr, buf, sizeof(uint64_t));
            if (!ptr) { chjs_buf_str(out, "null"); return; }
            char str[4096];
            if (chjs_read_cstring(ptr, str, sizeof(str))) chjs_buf_json_string(out, str);
            else chjs_buf_str(out, "null");
            return;
        }
        case '^':
        case '?': {
            uint64_t ptr = 0;
            if (bufLen >= sizeof(uint64_t)) memcpy(&ptr, buf, sizeof(uint64_t));
            if (!ptr) { chjs_buf_str(out, "null"); return; }
            chjs_buf_printf(out, "{\"__obj\":\"0x%llx\"}", (unsigned long long)ptr);
            return;
        }
        case 'B': {
            bool v = bufLen > 0 && buf[0] != 0;
            chjs_buf_str(out, v ? "true" : "false");
            return;
        }
        case '{': {
            CHJSField fields[32];
            int count = 0;
            if (!chjs_flatten(type, 0, fields, &count, 32, NULL, NULL)) {
                chjs_buf_str(out, "null");
                return;
            }
            chjs_buf_str(out, "[");
            for (int i = 0; i < count; i++) {
                if (i) chjs_buf_str(out, ",");
                if (fields[i].offset < bufLen) {
                    chjs_buf_json_number(out, chjs_num_get(fields[i].type, buf + fields[i].offset));
                } else {
                    chjs_buf_str(out, "0");
                }
            }
            chjs_buf_str(out, "]");
            return;
        }
        default:
            if (strchr("cislqCISLQfd", *type) && bufLen > 0) {
                chjs_buf_json_number(out, chjs_num_get(*type, buf));
            } else {
                chjs_buf_str(out, "null");
            }
            return;
    }
}

char *ch_js_call_finish(char *errBuf, size_t errCap)
{
    if (errBuf && errCap) errBuf[0] = '\0';
    if (!t_chjs_call.active) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "no pending call");
        return NULL;
    }
    uint64_t obj = t_chjs_call.obj;
    char *result = NULL;
    uint64_t sig = 0;
    uint64_t inv = 0;
    uint64_t retBufRemote = 0;
    CHJSKeepList keep = {0};

    if (!r_is_objc_ptr(obj)) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "invalid receiver");
        goto out;
    }
    char resolved[256];
    chjs_resolve_selector(obj, t_chjs_call.name, t_chjs_call.argc, resolved, sizeof(resolved));
    uint64_t sel = r_sel(resolved);
    if (!sel) {
        // A selector lookup can fail because the RemoteCall session dropped,
        // not because the method is missing. Keep the error actionable.
        const char *why = r_is_objc_ptr(obj) ? "remote call failed" : "invalid receiver";
        if (errBuf && errCap) snprintf(errBuf, errCap, "%s resolving %s", why, resolved);
        goto out;
    }
    sig = r_method_signature(obj, sel);
    if (!r_is_objc_ptr(sig)) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "no method %s", resolved);
        goto out;
    }
    uint64_t numArgs = r_msg2(sig, "numberOfArguments", 0, 0, 0, 0);
    if (!r_last_call_ok() || numArgs < 2) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "invalid method signature for %s", resolved);
        goto out;
    }
    int expected = (int)numArgs - 2;
    if (expected != t_chjs_call.argc) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "%s takes %d argument(s), %d given",
                                       resolved, expected, t_chjs_call.argc);
        goto out;
    }

    uint64_t NSInvocation = r_class("NSInvocation");
    if (!r_is_objc_ptr(NSInvocation)) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "NSInvocation unavailable");
        goto out;
    }
    inv = r_msg_retained_return(NSInvocation, r_sel("invocationWithMethodSignature:"), sig, 0, 0, 0);
    if (!r_is_objc_ptr(inv)) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "cannot create invocation");
        goto out;
    }
    r_msg2(inv, "setTarget:", obj, 0, 0, 0);
    if (!r_last_call_ok()) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "setTarget failed");
        goto out;
    }
    r_msg2(inv, "setSelector:", sel, 0, 0, 0);
    if (!r_last_call_ok()) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "setSelector failed");
        goto out;
    }

    uint64_t setArgSel = r_sel("setArgument:atIndex:");
    for (int i = 0; i < expected; i++) {
        uint64_t typePtr = r_msg2(sig, "getArgumentTypeAtIndex:", (uint64_t)(i + 2), 0, 0, 0);
        if (!r_last_call_ok() || !typePtr) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "cannot read argument type");
            goto out;
        }
        char typeBuf[256];
        if (!chjs_read_cstring(typePtr, typeBuf, sizeof(typeBuf))) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "cannot read argument type string");
            goto out;
        }
        size_t valueSize = 0, align = 0;
        @try { NSGetSizeAndAlignment(typeBuf, &valueSize, &align); } @catch (id e) { valueSize = 0; }
        if (valueSize == 0) valueSize = 8;
        if (valueSize > 1024) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "argument type too large: %s", typeBuf);
            goto out;
        }
        uint8_t local[1024];
        memset(local, 0, sizeof(local));
        if (!chjs_marshal_arg(&t_chjs_call.args[i], typeBuf, local, sizeof(local), &keep, 0)) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "argument %d (type %s) cannot be converted",
                                           i + 1, typeBuf);
            goto out;
        }
        size_t argLen = valueSize > 8 ? valueSize : 8;
        uint64_t argBufRemote = r_call_stable(R_TIMEOUT, "malloc", argLen, 0, 0, 0, 0, 0, 0, 0);
        if (!argBufRemote) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "cannot allocate argument buffer");
            goto out;
        }
        bool wrote = ch_remote_write(argBufRemote, local, valueSize);
        if (wrote) {
            r_msg(inv, setArgSel, argBufRemote, (uint64_t)(i + 2), 0, 0);
            wrote = r_last_call_ok();
        }
        r_free(argBufRemote);
        if (!wrote) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "cannot set argument %d", i + 1);
            goto out;
        }
    }

    r_msg2(inv, "retainArguments", 0, 0, 0, 0);
    if (!r_last_call_ok()) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "retainArguments failed");
        goto out;
    }
    uint64_t performSel = r_sel("performSelectorOnMainThread:withObject:waitUntilDone:");
    uint64_t invokeSel = r_sel("invoke");
    if (!performSel || !invokeSel) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "invoke helpers unavailable");
        goto out;
    }
    r_invoke_on_main_wait(inv, performSel, invokeSel);
    if (!r_last_call_ok()) {
        if (errBuf && errCap) snprintf(errBuf, errCap, "%s dispatch failed", resolved);
        goto out;
    }

    char retType[256];
    uint64_t retTypePtr = r_msg2(sig, "methodReturnType", 0, 0, 0, 0);
    if (!r_last_call_ok() || !retTypePtr || !chjs_read_cstring(retTypePtr, retType, sizeof(retType))) {
        strcpy(retType, "v");
    }
    uint64_t retLen = r_msg2(sig, "methodReturnLength", 0, 0, 0, 0);
    if (!r_last_call_ok()) retLen = 0;

    CHJSBuf out = {0};
    if (*chjs_skip_qualifiers(retType) == 'v' || retLen == 0) {
        chjs_buf_str(&out, "{\"__undefined\":true}");
    } else {
        if (retLen > 2048) retLen = 2048;
        size_t allocLen = retLen > 8 ? retLen : 8;
        retBufRemote = r_call_stable(R_TIMEOUT, "calloc", 1, allocLen, 0, 0, 0, 0, 0, 0);
        if (!retBufRemote) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "cannot allocate return buffer");
            free(out.p);
            goto out;
        }
        r_msg2(inv, "getReturnValue:", retBufRemote, 0, 0, 0);
        if (!r_last_call_ok()) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "getReturnValue failed");
            free(out.p);
            goto out;
        }
        uint8_t localRet[2048];
        memset(localRet, 0, sizeof(localRet));
        if (!ch_remote_read(retBufRemote, localRet, retLen)) {
            if (errBuf && errCap) snprintf(errBuf, errCap, "cannot read return value");
            free(out.p);
            goto out;
        }
        chjs_append_return_json(&out, retType, localRet, retLen);
    }
    if (out.p) result = out.p;

out:
    if (retBufRemote) r_free(retBufRemote);
    if (inv) r_msg2(inv, "release", 0, 0, 0, 0);
    if (sig) r_msg(sig, r_sel("release"), 0, 0, 0, 0);
    chjs_keep_release(&keep);
    chjs_call_clear();
    return result;
}
