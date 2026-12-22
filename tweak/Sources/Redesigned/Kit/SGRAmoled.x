#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"

#define SGRKeyBackground @"spotifyglass.redesign.background"

static NSInteger sg_bg = -1;   // 0xRRGGBB, or -1 for black; read at launch
static BOOL sg_light;

static CGFloat channel(int shift) { return ((sg_bg >> shift) & 0xFF) / 255.0; }

// Neutral and darker than #1A1A1A, but not already black.
static BOOL isBaseGrey(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    CGFloat floor = sg_bg >= 0 && CGColorGetAlpha(color) > 0.99 ? -1 : 0.01;   // a chosen colour replaces black too
    if (n == 2) return c[0] > floor && c[0] <= 0.10;
    if (n < 3) return NO;
    return c[0] > floor && c[0] <= 0.10 && fabs(c[0] - c[1]) < 0.02 && fabs(c[1] - c[2]) < 0.02;
}

// Layers get set from background threads too, so no autoreleased UIColor here.
static CGColorRef copyBlack(CGColorRef color) {
    if (sg_bg < 0) return CGColorCreateGenericGray(0, CGColorGetAlpha(color));
    return CGColorCreateGenericRGB(channel(16), channel(8), channel(0), CGColorGetAlpha(color));
}

%hook CALayer
- (void)setBackgroundColor:(CGColorRef)color {
    if (!isBaseGrey(color)) {
        %orig;
        return;
    }
    CGColorRef black = copyBlack(color);
    %orig(black);
    CGColorRelease(black);
}
%end

%hook CAGradientLayer
- (void)setColors:(NSArray *)colors {
    NSMutableArray *mapped = [[NSMutableArray alloc] initWithCapacity:colors.count];
    for (id entry in colors) {
        CGColorRef color = (__bridge CGColorRef)entry;
        // On a light background the black fades take the background's colour, keeping their alpha.
        BOOL fade = NO;
        if (sg_light && color && CFGetTypeID(color) == CGColorGetTypeID()) {
            const CGFloat *c = CGColorGetComponents(color);
            size_t n = CGColorGetNumberOfComponents(color);
            fade = (n == 2 && c[0] <= 0.1) || (n >= 4 && c[0] <= 0.1 && c[1] <= 0.1 && c[2] <= 0.1);
        }
        if (!fade && !isBaseGrey(color)) {
            [mapped addObject:entry];
            continue;
        }
        CGColorRef black = copyBlack(color);
        [mapped addObject:(__bridge id)black];
        CGColorRelease(black);
    }
    %orig(colors ? mapped : nil);
}
%end

%hook _TtC21Settings_PlatformImpl26SettingsListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    for (UIView *sub in ((UIViewController *)self).view.subviews) {
        if ([sub isKindOfClass:UICollectionView.class]) sub.backgroundColor = sg_bg < 0 ? UIColor.blackColor
            : [UIColor colorWithRed:channel(16) green:channel(8) blue:channel(0) alpha:1];
    }
}
%end

// On a light background, near-white text and icons turn black.
static UIColor *readable(UIColor *color) {
    CGFloat r, g, b, a;
    if (!color || ![color getRed:&r green:&g blue:&b alpha:&a]) return color;
    if (r < 0.65 || g < 0.65 || b < 0.65) return color;
    return [UIColor colorWithWhite:0 alpha:a];
}

%group Light
%hook UILabel
- (void)setTextColor:(UIColor *)color {
    %orig(readable(color));
}
- (void)didMoveToWindow {
    %orig;
    self.textColor = self.textColor;
}
%end
%hook UIImageView
- (void)setTintColor:(UIColor *)color {
    %orig(readable(color));
}
// Icons that only inherit a white tint never call the setter.
- (void)didMoveToWindow {
    %orig;
    if (self.image.renderingMode == UIImageRenderingModeAlwaysTemplate) self.tintColor = readable(self.tintColor);
}
%end
%end

@interface SGRBackgroundPicker : NSObject <UIColorPickerViewControllerDelegate>
@end

@implementation SGRBackgroundPicker
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [picker.selectedColor getRed:&r green:&g blue:&b alpha:&a];
    NSInteger rgb = (lround(MIN(1, MAX(0, r)) * 255) << 16) | (lround(MIN(1, MAX(0, g)) * 255) << 8) | lround(MIN(1, MAX(0, b)) * 255);
    SGSetInt(SGRKeyBackground, rgb);
}
@end

void SGRPickBackground(void) {
    static SGRBackgroundPicker *delegate;
    if (!delegate) delegate = [SGRBackgroundPicker new];
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.supportsAlpha = NO;
    picker.selectedColor = UIColor.blackColor;
    picker.delegate = delegate;
    [SGTopController() presentViewController:picker animated:YES completion:nil];
}

%ctor {
    if (!SGRedesignedUI()) return;
    sg_bg = SGInt(SGRKeyBackground, -1);
    sg_light = sg_bg >= 0 && 0.299 * channel(16) + 0.587 * channel(8) + 0.114 * channel(0) > 0.6;
    %init;
    if (sg_light) %init(Light);
}
