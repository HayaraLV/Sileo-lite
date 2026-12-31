#import "../lara/Customization/ClockLayout.h"
#import <Foundation/Foundation.h>
#import <assert.h>
#import <math.h>

int main(void) {
    @autoreleasepool {
        for (unsigned seconds = 0; seconds <= 1; seconds++) {
            for (double width = 288; width <= 398; width += 22) {
                for (double height = 55.2; height <= 148; height += 4.6) {
                    LarpClockLayout row = LarpClockMakeLayout(height, width, .45, .23, seconds);
                    assert(row.glyphCount == (seconds ? 8 : 5));
                    assert(row.width <= width + 1e-8 && row.height <= height + 1e-8);
                    assert(row.height > 0 && row.spacing > 0);
                    double expected = row.height * ((seconds ? 6 : 4) * .45 + (seconds ? 2 : 1) * .23)
                                    + (row.glyphCount - 1) * row.spacing;
                    assert(fabs(row.width - expected) < 1e-8);
                }
            }
        }
        assert(!LarpClockMakeLayout(NAN, 300, .45, .23, true).height);
        assert(!LarpClockMakeLayout(92, 0, .45, .23, false).height);
        NSDateFormatter *format = [NSDateFormatter new];
        format.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
        format.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        format.dateFormat = @"HHmmss";
        assert([[format stringFromDate:[NSDate dateWithTimeIntervalSince1970:86399]] isEqual:@"235959"]);
        assert([[format stringFromDate:[NSDate dateWithTimeIntervalSince1970:86400]] isEqual:@"000000"]);
        puts("Clock layout passed: 4/6 digits, 1/2 colons, size limits, screen fit, midnight seconds rollover.");
    }
}
