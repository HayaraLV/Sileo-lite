#import "../SileoUIKit/UI/WhiteBlur/WhiteBlur.h"
#import <UIKit/UIKit.h>

@interface UITabBar (SileoLitePrivate)
@property (assign, setter=_setBlurEnabled:, nonatomic) BOOL _blurEnabled;
@end
@interface UITabBarItem (SileoLitePrivate)
- (UIView *)view;
- (void)_setInternalTitle:(id)arg1;
@end
@interface UINavigationBar (SileoLitePrivate)
@property (assign, setter=_setBackgroundOpacity:, nonatomic) CGFloat _backgroundOpacity API_AVAILABLE(ios(11.0));
@end
@interface UIPickerView (SileoLitePrivate)
@property (setter=_setTextColor:,getter=_textColor,nonatomic,retain) UIColor* textColor;
@end
