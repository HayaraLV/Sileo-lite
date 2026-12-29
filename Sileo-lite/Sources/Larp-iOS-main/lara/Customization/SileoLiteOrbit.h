//
//  SileoLiteOrbit.h
//  Sileo-lite
//
//  Original Sileo-lite visual: a floating Sileo app icon that drifts across
//  the SpringBoard screen. The icon is rendered from the app's own bundle,
//  transferred into SpringBoard, and animated with Core Animation. The
//  overlay window does not accept touches.
//

#ifndef SILEOLITE_ORBIT_H
#define SILEOLITE_ORBIT_H

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <ImageIO/ImageIO.h>

// Included after the shared Larp helpers in NativeTweaks.m. Keeping this
// implementation in the same translation unit lets it reuse the audited
// RemoteCall/NSInvocation bridge without duplicating that machinery.

static uint64_t slo_session_key(RemoteCall *proc) {
    return remote_sel(proc, "com.hayaralv.sileolite.sileoOrbit.v1");
}

static CGImageRef slo_icon_image(void) {
    // The app icon is a real PNG at the root of the built app bundle. It is
    // loaded locally and sent as PNG bytes, so SpringBoard never has to read
    // another process's sandbox.
    UIImage *image = [UIImage imageNamed:@"AppIcon60x60"];
    if (!image) {
        NSString *path = [[NSBundle mainBundle] pathForResource:@"AppIcon60x60@2x"
                                                         ofType:@"png"];
        if (path) image = [UIImage imageWithContentsOfFile:path];
    }
    if (!image) image = [UIImage imageNamed:@"AppIcon"];
    CGImageRef cg = image.CGImage;
    return cg ? CGImageRetain(cg) : NULL;
}

static CGImageRef slo_png_image(NSData *data) {
    if (!data.length) return NULL;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return NULL;
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CFRelease(source);
    return image;
}

static BOOL slo_remove(IGDiagnosticBridge *bridge, uint64_t app) {
    if (!app) return NO;
    uint64_t state = RemoteArbCall(bridge.proc, objc_getAssociatedObject,
                                   app, slo_session_key(bridge.proc));
    if (!state) return YES;
    uint64_t window = ig_diag_value(bridge, state, "window");
    BOOL ok = YES;
    if (window) {
        BOOL hidden = YES;
        // Clear the root controller as well: that releases the image view and
        // both CAAnimations, so a removed window cannot keep animating.
        ok = gr_call(bridge, window, "setHidden:", @[GR_ARG(hidden)], NULL, 0);
        uint64_t noController = 0;
        gr_call(bridge, window, "setRootViewController:", @[GR_ARG(noController)], NULL, 0);
    }
    // Always forget the session, even if a defensive setter failed. The
    // effect must never become impossible to uninstall.
    RemoteArbCall(bridge.proc, objc_setAssociatedObject, app,
                  slo_session_key(bridge.proc), 0,
                  OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return ok && !bridge.failed;
}

static uint64_t slo_number(IGDiagnosticBridge *bridge, double value) {
    uint64_t number = 0;
    if (!gr_call(bridge, remote_getClass(bridge.proc, "NSNumber"),
                 "numberWithDouble:", @[GR_ARG(value)], &number, 8)) return 0;
    return number;
}

static uint64_t slo_animation(IGDiagnosticBridge *bridge, const char *keyPath,
                              double from, double to, double duration,
                              uint64_t timing) {
    uint64_t key = ig_string(bridge.proc, keyPath);
    uint64_t animation = key ? [bridge readOnMain:remote_getClass(bridge.proc, "CABasicAnimation")
                                             selector:"animationWithKeyPath:" argument:key] : 0;
    if (key) ig_release(bridge.proc, key);
    if (!animation) return 0;
    uint64_t fromValue = slo_number(bridge, from);
    uint64_t toValue = slo_number(bridge, to);
    if (!fromValue || !toValue) return 0;
    [bridge readOnMain:animation selector:"setFromValue:" argument:fromValue];
    [bridge readOnMain:animation selector:"setToValue:" argument:toValue];
    double period = duration;
    double repeat = 1000000000.0;
    BOOL autoreverses = YES;
    if (!gr_call(bridge, animation, "setDuration:", @[GR_ARG(period)], NULL, 0) ||
        !gr_call(bridge, animation, "setRepeatDuration:", @[GR_ARG(repeat)], NULL, 0) ||
        !gr_call(bridge, animation, "setAutoreverses:", @[GR_ARG(autoreverses)], NULL, 0)) return 0;
    if (timing) [bridge readOnMain:animation selector:"setTimingFunction:" argument:timing];
    return animation;
}

/// enabled=false removes the overlay. speed is the horizontal period in
/// seconds, size is the icon edge in points, and range is the fraction of the
/// safe screen area the icon travels across (0.3...1.0).
static NSString *slo_apply_orbit(RemoteCall *proc, bool enabled, double speed,
                                 double size, double range, NSData *customPNG) {
    if (!proc) return @"Sileo Orbit failed: RemoteCall is not ready.";
    if (enabled && (!isfinite(speed) || !isfinite(size) || !isfinite(range) ||
                    speed < 2.0 || speed > 12.0 || size < 40.0 || size > 110.0 ||
                    range < 0.3 || range > 1.0)) {
        return @"Sileo Orbit failed: invalid speed, size or range.";
    }

    IGDiagnosticBridge *bridge = [IGDiagnosticBridge new];
    bridge.proc = proc;
    bridge.selectors = [NSMutableDictionary dictionary];
    uint64_t pool = ig_msg(proc, ig_msg(proc, remote_getClass(proc, "NSAutoreleasePool"), "alloc", 0, 0), "init", 0, 0);
    bridge.operations = ig_msg(proc, ig_msg(proc, remote_getClass(proc, "NSMutableArray"), "alloc", 0, 0), "init", 0, 0);
    uint64_t app = 0;
    BOOL installing = NO;
    @try {
        app = [bridge readOnMain:remote_getClass(proc, "UIApplication") selector:"sharedApplication" argument:0];
        if (!app) return @"Sileo Orbit failed: SpringBoard UIApplication is unavailable.";
        if (!slo_remove(bridge, app)) {
            return @"Sileo Orbit failed: could not remove the previous orbit overlay.";
        }
        if (!enabled) return @"Sileo Orbit removed.";

        BOOL usingCustom = customPNG.length > 0;
        CGImageRef localIcon = usingCustom ? slo_png_image(customPNG) : slo_icon_image();
        if (!localIcon) {
            return usingCustom
                ? @"Sileo Orbit failed: the custom PNG could not be decoded."
                : @"Sileo Orbit failed: the Sileo app icon could not be loaded.";
        }
        uint64_t image = fc_png_image(bridge, localIcon, nil);
        CGImageRelease(localIcon);
        if (!image) {
            return usingCustom
                ? @"Sileo Orbit failed: the custom PNG could not be transferred to SpringBoard."
                : @"Sileo Orbit failed: the Sileo icon could not be transferred to SpringBoard.";
        }

        uint64_t windows = [bridge readOnMain:app selector:"windows" argument:0];
        uint64_t windowCount = windows ? [bridge send:windows selector:"count" a:0 b:0 c:0] : 0;
        if (!windows || windowCount < 1 || windowCount > 64) {
            return @"Sileo Orbit failed: could not inspect SpringBoard windows.";
        }
        uint64_t scene = 0;
        for (uint64_t index = 0; index < windowCount && !scene; index++) {
            uint64_t candidate = [bridge send:windows selector:"objectAtIndex:" a:index b:0 c:0];
            scene = candidate ? [bridge readOnMain:candidate selector:"windowScene" argument:0] : 0;
        }
        if (!scene) return @"Sileo Orbit failed: SpringBoard has no active window scene.";

        uint64_t window = gr_new(bridge, "UIWindow", "initWithWindowScene:", @[GR_ARG(scene)]);
        if (!window) return @"Sileo Orbit failed: could not create the overlay window.";
        CGRect bounds = CGRectZero;
        if (!gr_call(bridge, window, "bounds", @[], &bounds, sizeof(bounds)) ||
            bounds.size.width < 100 || bounds.size.height < 100) {
            uint64_t screen = [bridge readOnMain:remote_getClass(proc, "UIScreen") selector:"mainScreen" argument:0];
            if (!screen || !gr_call(bridge, screen, "bounds", @[], &bounds, sizeof(bounds)) ||
                bounds.size.width < 100 || bounds.size.height < 100) {
                return @"Sileo Orbit failed: could not read the screen bounds.";
            }
        }
        if (!gr_call(bridge, window, "setFrame:", @[GR_ARG(bounds)], NULL, 0)) {
            return @"Sileo Orbit failed: could not size the overlay window.";
        }
        CGFloat level = 10.0;
        BOOL hidden = YES;
        BOOL interaction = NO;
        if (!gr_call(bridge, window, "setWindowLevel:", @[GR_ARG(level)], NULL, 0) ||
            !gr_call(bridge, window, "setHidden:", @[GR_ARG(hidden)], NULL, 0) ||
            !gr_call(bridge, window, "setUserInteractionEnabled:", @[GR_ARG(interaction)], NULL, 0)) {
            return @"Sileo Orbit failed: could not configure the overlay window.";
        }

        uint64_t controller = gr_new(bridge, "UIViewController", "init", @[]);
        if (!controller || ![bridge readOnMain:window selector:"setRootViewController:" argument:controller]) {
            return @"Sileo Orbit failed: could not create the overlay root view.";
        }
        uint64_t view = [bridge readOnMain:controller selector:"view" argument:0];
        if (!view) return @"Sileo Orbit failed: the overlay root view is unavailable.";
        uint64_t clear = [bridge readOnMain:remote_getClass(proc, "UIColor") selector:"clearColor" argument:0];
        if (!clear || ![bridge readOnMain:view selector:"setBackgroundColor:" argument:clear] ||
            !gr_call(bridge, view, "setFrame:", @[GR_ARG(bounds)], NULL, 0)) {
            return @"Sileo Orbit failed: could not configure the overlay root view.";
        }

        uint64_t iconView = gr_new(bridge, "UIImageView", "initWithImage:", @[GR_ARG(image)]);
        if (!iconView || !gr_values(bridge, iconView, @{
                @"contentMode": @1, @"userInteractionEnabled": @NO, @"clipsToBounds": @YES
            })) return @"Sileo Orbit failed: could not create the Sileo icon view.";

        CGFloat inset = 24.0;
        CGFloat xSpan = fmax(0.0, (bounds.size.width - size - inset * 2.0) * range);
        CGFloat ySpan = fmax(0.0, (bounds.size.height - size - inset * 2.0) * range);
        CGFloat centerX = bounds.size.width * 0.5;
        CGFloat centerY = bounds.size.height * 0.5;
        CGRect frame = CGRectMake(centerX - size * 0.5, centerY - size * 0.5, size, size);
        if (!gr_call(bridge, iconView, "setFrame:", @[GR_ARG(frame)], NULL, 0) ||
            ![bridge readOnMain:view selector:"addSubview:" argument:iconView]) {
            return @"Sileo Orbit failed: could not attach the Sileo icon.";
        }
        uint64_t layer = [bridge readOnMain:iconView selector:"layer" argument:0];
        if (!layer) return @"Sileo Orbit failed: the Sileo icon has no Core Animation layer.";

        uint64_t linearName = ig_string(proc, "linear");
        uint64_t timing = linearName ? [bridge readOnMain:remote_getClass(proc, "CAMediaTimingFunction")
                                                selector:"functionWithName:" argument:linearName] : 0;
        if (linearName) ig_release(proc, linearName);
        uint64_t animX = slo_animation(bridge, "position.x", centerX - xSpan * 0.5,
                                       centerX + xSpan * 0.5, speed, timing);
        uint64_t animY = slo_animation(bridge, "position.y", centerY - ySpan * 0.5,
                                       centerY + ySpan * 0.5, speed * 0.73, timing);
        uint64_t keyX = ig_string(proc, "sileoOrbit.x");
        uint64_t keyY = ig_string(proc, "sileoOrbit.y");
        if (!animX || !animY || !keyX || !keyY ||
            !gr_call(bridge, layer, "addAnimation:forKey:", @[GR_ARG(animX), GR_ARG(keyX)], NULL, 0) ||
            !gr_call(bridge, layer, "addAnimation:forKey:", @[GR_ARG(animY), GR_ARG(keyY)], NULL, 0)) {
            return @"Sileo Orbit failed: could not start the icon animation.";
        }
        if (keyX) ig_release(proc, keyX);
        if (keyY) ig_release(proc, keyY);

        uint64_t state = ig_msg(proc, remote_getClass(proc, "NSMutableDictionary"), "dictionary", 0, 0);
        if (!state || !ig_put(proc, state, "window", window)) {
            return @"Sileo Orbit failed: could not retain the overlay state.";
        }
        RemoteArbCall(proc, objc_setAssociatedObject, app, slo_session_key(proc), state,
                      OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        installing = YES;
        BOOL shown = NO;
        if (!gr_call(bridge, window, "setHidden:", @[GR_ARG(shown)], NULL, 0)) {
            return @"Sileo Orbit failed: the overlay window could not be shown.";
        }
        installing = NO;
        return @"Sileo Orbit applied. The Sileo icon is floating above SpringBoard; return to the Home Screen to see it.";
    } @finally {
        if (installing && app) {
            bridge.failed = NO;
            slo_remove(bridge, app);
        }
        ig_msg(proc, pool, "drain", 0, 0);
        if (bridge.operations) {
            [bridge send:bridge.operations
                selector:"performSelectorOnMainThread:withObject:waitUntilDone:"
                     a:remote_sel(proc, "release") b:0 c:1];
        }
    }
}

NSString *lara_sileo_orbit(RemoteCall *proc, bool enabled, double speed,
                           double size, double range) {
    return slo_apply_orbit(proc, enabled, speed, size, range, nil);
}

NSString *lara_sileo_orbit_image(RemoteCall *proc, bool enabled, double speed,
                                 double size, double range, NSData *customPNG) {
    return slo_apply_orbit(proc, enabled, speed, size, range, customPNG);
}

#endif /* SILEOLITE_ORBIT_H */
