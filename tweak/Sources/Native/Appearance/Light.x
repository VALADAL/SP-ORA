#import "Core/SGCore.h"
#import "Appearance.h"

// White theme: flips neutral (grey) colours and leaves real colours, such as the accent, alone.
static BOOL neutralWhite(CGColorRef color, CGFloat *white, CGFloat *alpha) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    if (n == 2) *white = c[0];
    else if (n == 4 && fabs(c[0] - c[1]) < 0.03 && fabs(c[1] - c[2]) < 0.03) *white = c[0];
    else return NO;
    *alpha = CGColorGetAlpha(color);
    return YES;
}

// Opaque dark greys only, so dimming scrims over artwork stay dark.
static CGColorRef copyLightBackground(CGColorRef color) {
    CGFloat w, a;
    if (!neutralWhite(color, &w, &a) || a < 0.98 || w > 0.25) return NULL;
    return CGColorCreateGenericGray(w <= 0.10 ? 1.0 : 0.93, a);
}

static UIColor *darkForeground(UIColor *color) {
    CGFloat w, a;
    if (!color || !neutralWhite(color.CGColor, &w, &a) || w < 0.6) return color;
    return [UIColor colorWithWhite:1 - w alpha:a];
}

%hook CALayer
- (void)setBackgroundColor:(CGColorRef)color {
    CGColorRef light = copyLightBackground(color);
    if (!light) {
        %orig;
        return;
    }
    %orig(light);
    CGColorRelease(light);
}
%end

%hook CAGradientLayer
- (void)setColors:(NSArray *)colors {
    NSMutableArray *mapped = [[NSMutableArray alloc] initWithCapacity:colors.count];
    for (id entry in colors) {
        CGColorRef color = (__bridge CGColorRef)entry;
        CGColorRef light = copyLightBackground(color);
        // The black fades behind the top and bottom bars are see-through, so they turn white at the same alpha.
        CGFloat w, a;
        if (!light && neutralWhite(color, &w, &a) && w <= 0.10) light = CGColorCreateGenericGray(1, a);
        [mapped addObject:light ? (__bridge id)light : entry];
        if (light) CGColorRelease(light);
    }
    %orig(colors ? mapped : nil);
}
%end

%hook UILabel
- (void)setTextColor:(UIColor *)color {
    %orig(darkForeground(color));
}
- (void)setAttributedText:(NSAttributedString *)text {
    if (!text.length) {
        %orig;
        return;
    }
    NSMutableAttributedString *mapped = [text mutableCopy];
    [text enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, text.length) options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        if ([value isKindOfClass:UIColor.class]) [mapped addAttribute:NSForegroundColorAttributeName value:darkForeground(value) range:range];
    }];
    %orig(mapped);
}
%end

%hook UIView
- (void)setTintColor:(UIColor *)color {
    %orig(darkForeground(color));
}
%end

%hook UIImageView
// Icons that only inherit a white tint never call the setter.
- (void)didMoveToWindow {
    %orig;
    if (self.image.renderingMode == UIImageRenderingModeAlwaysTemplate) self.tintColor = darkForeground(self.tintColor);
}
%end

%hook UIWindow
- (void)becomeKeyWindow {
    %orig;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
}
%end

%ctor {
    if (SGNativeUI() && SGFlag(SGKeyLight, NO)) {
        %init;
    }
}
