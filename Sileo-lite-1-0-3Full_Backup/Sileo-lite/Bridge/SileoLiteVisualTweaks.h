#import <Foundation/Foundation.h>
#import "RemoteCall.h"

// Larp-iOS native visual core. The C implementations come from the checked-in
// Larp-iOS-main sources; Sileo-lite only adds a JavaScript bridge around them.
NSString *lara_gravity(RemoteCall *proc, bool enabled, double strength, double bounce);
NSString *lara_gravity_toggle(RemoteCall *proc);
NSString *lara_gravity_motion(RemoteCall *proc);
NSString *lara_home_snow(RemoteCall *proc, bool enabled, double density,
                         double size, double speed, bool fillScreen);
NSString *lara_icon_shapes(RemoteCall *proc, bool enabled, int shape);

bool lara_snow(bool enabled, double flakes, double speed, uint32_t rgb);
bool lara_icon_bounce(bool enabled, double lift);
bool lara_cylinder(bool enabled, double rotation, bool reverse);
NSString *lara_icon_shapes_mask(RemoteCall *proc, bool enabled, NSData *customMask);

// Sileo-lite's original floating app icon. Defined in
// Sources/Larp-iOS-main/lara/Customization/SileoLiteOrbit.h.
NSString *lara_sileo_orbit(RemoteCall *proc, bool enabled, double speed,
                           double size, double range);
NSString *lara_sileo_orbit_image(RemoteCall *proc, bool enabled, double speed,
                                 double size, double range, NSData *customPNG);

// AniTime: Larp's AnimeClock/FlexClock lock-screen character clock.
NSString *lara_flexclock(RemoteCall *proc, bool enabled, bool animated,
                         double height, double offset, NSString *tintHex, bool seconds);

// Status bar and Dynamic Island cosmetic bridges from the same Larp core.
NSString *lara_status_clock(RemoteCall *proc, bool enabled, NSString *format);
NSString *status_bar_apply_colors(RemoteCall *proc, bool enabled, NSString *paletteJSON);
NSString *dynamic_island_apply_native(RemoteCall *proc, bool enabled,
                                      double red, double green, double blue,
                                      double radius, double opacity, bool keepVisible);
