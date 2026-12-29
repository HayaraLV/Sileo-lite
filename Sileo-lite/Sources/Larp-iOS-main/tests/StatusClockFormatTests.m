#import <Foundation/Foundation.h>
#include "../lara/Customization/StatusClockFormat.h"

int main(void) {
    @autoreleasepool {
        NSDictionary<NSString *, NSNumber *> *cases = @{
            @"HH:mm": @NO, @"HH:mm:ss": @YES, @"h:mm:ss a": @YES,
            @"HH:mm 'seconds'": @NO, @"HH:mm 'ss'": @NO,
            @"HH:mm ''ss": @YES, @"HH:mm 'it''s time'": @NO,
            @"HH:mm:ss.SSS": @YES, @"HH:mm 'S'": @NO,
            @"ss 'seconds'": @YES, @"": @NO
        };
        for (NSString *format in cases) {
            NSCAssert(sc_uses_seconds(format) == cases[format].boolValue, @"Wrong cadence for %@", format);
        }
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        NSDate *before = [NSDate dateWithTimeIntervalSince1970:59];
        NSDate *after = [NSDate dateWithTimeIntervalSince1970:60];
        formatter.dateFormat = @"HH:mm:ss";
        NSCAssert([[formatter stringFromDate:before] isEqualToString:@"00:00:59"], @"Seconds before rollover");
        NSCAssert([[formatter stringFromDate:after] isEqualToString:@"00:01:00"], @"Seconds after rollover");
        formatter.dateFormat = @"HH:mm";
        NSCAssert([[formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:1]] isEqualToString:[formatter stringFromDate:before]], @"Minute-only output changed within minute");
        puts("Status clock passed: seconds and quoted fields, fractional seconds, minute rollover and minute-only output.");
    }
    return 0;
}
