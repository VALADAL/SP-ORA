#import "Core/SGCore.h"
#import <objc/runtime.h>
#import "Settings/SGPageStyle.h"
#import "SGRLight.h"

#define SGRKeyBackground @"spotifyglass.redesign.background"

static NSInteger sg_bg = -1;   // 0xRRGGBB, or -1 for black; read at launch
static BOOL sg_light;

static CGFloat channel(int shift) { return ((sg_bg >> shift) & 0xFF) / 255.0; }

// What a view or layer had before it was flipped, so the player can have it back.
static char kKeepKey, kBackgroundKey, kColorsKey, kTextKey, kAttributedKey, kTintKey;

BOOL SGRLightBackground(void) { return sg_light; }

BOOL SGROwnDesign(void) {
    static BOOL on;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ on = SGFlag(SGRKeyOwnDesign, YES); });
    return on;
}

// The window's root decides the status bar: on a light background its text is dark.
static void darkStatusBar(UIViewController *root) {
    static BOOL done;
    if (done || !root || !SGROwnDesign()) return;
    done = YES;
    class_replaceMethod(root.class, @selector(preferredStatusBarStyle),
        imp_implementationWithBlock(^UIStatusBarStyle(id me) { return UIStatusBarStyleDarkContent; }), "q@:");
    class_replaceMethod(root.class, @selector(childViewControllerForStatusBarStyle),
        imp_implementationWithBlock(^UIViewController *(id me) { return nil; }), "@@:");
    [root setNeedsStatusBarAppearanceUpdate];
}

UIUserInterfaceStyle SGRChromeStyle(void) { return sg_light ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark; }

BOOL SGRIsChosenBackground(CGColorRef color) {
    if (sg_bg < 0 || !color || CGColorGetNumberOfComponents(color) < 4) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    return CGColorGetAlpha(color) > 0.98 && fabs(c[0] - channel(16)) < 0.02
        && fabs(c[1] - channel(8)) < 0.02 && fabs(c[2] - channel(0)) < 0.02;
}

// A see-through dark fill (round buttons, pills, search field): over a light page it shows as heavy grey.
static BOOL isDarkFilm(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    CGFloat a = CGColorGetAlpha(color);
    if (a < 0.05 || a >= 0.98) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    if (n >= 4 && (fabs(c[0] - c[1]) > 0.04 || fabs(c[1] - c[2]) > 0.04)) return NO;
    return (n == 2 || n >= 4) && c[0] <= 0.3;
}

// The full player sits on artwork and stays dark; the mini player (NowPlaying_Bar) does not.
static BOOL inPlayer(UIResponder *responder) {
    for (; responder; responder = responder.nextResponder) {
        if (objc_getAssociatedObject(responder, &kKeepKey)) return YES;
        NSString *name = NSStringFromClass(responder.class);
        if ([name containsString:@"NowPlaying_Scroll"] || [name containsString:@"NowPlaying_View"]
            || [name containsString:@"NowPlaying_Modes"]) return YES;
    }
    return NO;
}

static BOOL keptDark(CALayer *layer) {
    for (; layer; layer = layer.superlayer) {
        if (objc_getAssociatedObject(layer, &kKeepKey)) return YES;
    }
    return NO;
}

// An opaque neutral dark grey above the base: cards, sheets and the side drawer.
static BOOL isRaisedGrey(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID() || CGColorGetAlpha(color) < 0.98) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    if (n != 2 && n < 4) return NO;
    if (n >= 4 && (fabs(c[0] - c[1]) > 0.03 || fabs(c[1] - c[2]) > 0.03)) return NO;
    return c[0] > 0.10 && c[0] <= 0.25;
}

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
    CALayer *layer = (CALayer *)self;
    BOOL flips = sg_light && (isBaseGrey(color) || isRaisedGrey(color) || isDarkFilm(color));
    if (sg_light) objc_setAssociatedObject(layer, &kBackgroundKey, flips ? (__bridge id)color : nil, OBJC_ASSOCIATION_RETAIN);
    if (sg_light && keptDark(layer)) {
        %orig;
        return;
    }
    if (flips && isDarkFilm(color)) {
        // A faint shade instead: enough to keep the shape, also for dimming behind sheets.
        CGColorRef faint = CGColorCreateGenericGray(0, CGColorGetAlpha(color) * 0.15);
        %orig(faint);
        CGColorRelease(faint);
        return;
    }
    if (flips && isRaisedGrey(color)) {
        CGColorRef raised = CGColorCreateGenericGray(0.94, CGColorGetAlpha(color));
        %orig(raised);
        CGColorRelease(raised);
        return;
    }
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
    if (sg_light) {
        objc_setAssociatedObject(self, &kColorsKey, colors, OBJC_ASSOCIATION_COPY);
        if (keptDark((CALayer *)self)) {
            %orig;
            return;
        }
    }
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

static NSAttributedString *readableText(NSAttributedString *text) {
    NSMutableAttributedString *mapped = [text mutableCopy];
    [text enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, text.length) options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        if ([value isKindOfClass:UIColor.class]) [mapped addAttribute:NSForegroundColorAttributeName value:readable(value) range:range];
    }];
    return mapped;
}

// A light keyboard and dark typing. The keyboard takes its look from the field's traits as well.
static void lightField(UITextField *field) {
    if (field.overrideUserInterfaceStyle != UIUserInterfaceStyleLight) field.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    if (field.keyboardAppearance != UIKeyboardAppearanceLight) field.keyboardAppearance = UIKeyboardAppearanceLight;
    UIColor *color = readable(field.textColor);
    if (color != field.textColor) field.textColor = color;
}

// Typing on a light background. Whatever holds the keyboard, and the windows it takes its look from, are
// light while it is up: a field told so on its own still got a dark keyboard.
static char kWindowStyleKey;

static __weak UIResponder *sg_typing;

static void lightWindows(BOOL light) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            NSNumber *before = objc_getAssociatedObject(window, &kWindowStyleKey);
            if (light) {
                if (!before) objc_setAssociatedObject(window, &kWindowStyleKey, @(window.overrideUserInterfaceStyle), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
            } else if (before) {
                window.overrideUserInterfaceStyle = (UIUserInterfaceStyle)before.integerValue;
                objc_setAssociatedObject(window, &kWindowStyleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
    }
}

static void lightTyping(void) {
    sg_typing = nil;
    [UIApplication.sharedApplication sendAction:NSSelectorFromString(@"sgr_noteTyping:") to:nil from:nil forEvent:nil];
    UIResponder *typing = sg_typing;
    if (!typing || inPlayer(typing)) return;
    lightWindows(YES);

    BOOL reload = NO;
    if ([typing respondsToSelector:@selector(setKeyboardAppearance:)] && [typing respondsToSelector:@selector(keyboardAppearance)]) {
        id<UITextInputTraits> traits = (id<UITextInputTraits>)typing;
        if (traits.keyboardAppearance != UIKeyboardAppearanceLight) {
            traits.keyboardAppearance = UIKeyboardAppearanceLight;
            reload = YES;
        }
    }
    if ([typing isKindOfClass:UITextField.class]) {
        UITextField *field = (UITextField *)typing;
        if (readable(field.textColor) != field.textColor) {
            field.textColor = UIColor.blackColor;
            NSMutableDictionary *attributes = [field.defaultTextAttributes mutableCopy];
            attributes[NSForegroundColorAttributeName] = UIColor.blackColor;
            field.defaultTextAttributes = attributes;
        }
    } else if ([typing isKindOfClass:UITextView.class]) {
        UITextView *text = (UITextView *)typing;
        if (readable(text.textColor) != text.textColor) text.textColor = UIColor.blackColor;
    }
    if (reload) [typing reloadInputViews];
    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"redesign light: typing in %@", NSStringFromClass(typing.class)); });
}

%group Light
%hook UIResponder
%new
- (void)sgr_noteTyping:(id)sender {
    sg_typing = (UIResponder *)self;
}
%end
%hook UIButton
- (void)setTintColor:(UIColor *)color {
    %orig(inPlayer((UIResponder *)self) ? color : readable(color));
}
%end
%hook UITextField
- (void)setAttributedPlaceholder:(NSAttributedString *)text {
    %orig(text.length && !inPlayer((UIResponder *)self) ? readableText(text) : text);
}
- (BOOL)becomeFirstResponder {
    if (!inPlayer((UIResponder *)self)) lightField((UITextField *)self);
    return %orig;
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(text.length && !inPlayer((UIResponder *)self) ? readableText(text) : text);
}
- (void)setKeyboardAppearance:(UIKeyboardAppearance)appearance {
    %orig(inPlayer((UIResponder *)self) ? appearance : UIKeyboardAppearanceLight);
}
- (void)setTextColor:(UIColor *)color {
    %orig(inPlayer((UIResponder *)self) ? color : readable(color));
}
%end
%hook UIVisualEffectView
- (void)didMoveToWindow {
    %orig;
    UIView *view = (UIView *)self;
    if (view.window && !inPlayer(view)) view.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
}
%end
%hook UILabel
- (void)setTextColor:(UIColor *)color {
    objc_setAssociatedObject(self, &kTextKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(inPlayer((UIResponder *)self) ? color : readable(color));
}
- (void)setAttributedText:(NSAttributedString *)text {
    objc_setAssociatedObject(self, &kAttributedKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (!text.length || inPlayer((UIResponder *)self)) {
        %orig;
        return;
    }
    %orig(readableText(text));
}
// Set again once in a window, when it is known whether this is the player.
- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;
    NSAttributedString *text = objc_getAssociatedObject(self, &kAttributedKey);
    if (text && [text.string isEqualToString:self.attributedText.string]) {
        self.attributedText = text;
        return;
    }
    self.textColor = objc_getAssociatedObject(self, &kTextKey) ?: self.textColor;
}
%end
%hook UIImageView
- (void)setTintColor:(UIColor *)color {
    objc_setAssociatedObject(self, &kTintKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(inPlayer((UIResponder *)self) ? color : readable(color));
}
// Icons that only inherit a white tint never call the setter.
- (void)didMoveToWindow {
    %orig;
    if (self.window && self.image.renderingMode == UIImageRenderingModeAlwaysTemplate)
        self.tintColor = objc_getAssociatedObject(self, &kTintKey) ?: self.tintColor;
}
%end
// Keyboard, system materials and dynamic colours follow the background.
%hook UIWindow
- (void)becomeKeyWindow {
    %orig;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    darkStatusBar(self.rootViewController);
}
%end
%end

static void restoreLayer(CALayer *layer) {
    id background = objc_getAssociatedObject(layer, &kBackgroundKey);
    if (background) layer.backgroundColor = (__bridge CGColorRef)background;
    if ([layer isKindOfClass:CAGradientLayer.class]) {
        NSArray *colors = objc_getAssociatedObject(layer, &kColorsKey);
        if (colors) ((CAGradientLayer *)layer).colors = colors;
    }
    for (CALayer *sub in layer.sublayers) restoreLayer(sub);
}

static void restoreViews(UIView *view) {
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        NSAttributedString *text = objc_getAssociatedObject(label, &kAttributedKey);
        UIColor *color = objc_getAssociatedObject(label, &kTextKey);
        if (text && [text.string isEqualToString:label.attributedText.string]) label.attributedText = text;
        else if (color) label.textColor = color;
    } else if ([view isKindOfClass:UIImageView.class]) {
        UIColor *tint = objc_getAssociatedObject(view, &kTintKey);
        if (tint) view.tintColor = tint;
    }
    for (UIView *sub in view.subviews) restoreViews(sub);
}

void SGRKeepDark(UIView *view) {
    if (!sg_light || !view) return;
    objc_setAssociatedObject(view, &kKeepKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(view.layer, &kKeepKey, @YES, OBJC_ASSOCIATION_RETAIN);
    view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    restoreLayer(view.layer);
    restoreViews(view);
}

%hook _TtC19NowPlaying_ViewImpl24NowPlayingViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SGRKeepDark(((UIViewController *)self).view);
}
%end

%hook _TtC21NowPlaying_ScrollImpl23NPVScrollViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SGRKeepDark(((UIViewController *)self).view);
}
%end

@interface SGRBackgroundPicker : NSObject <UIColorPickerViewControllerDelegate>
@end

@implementation SGRBackgroundPicker {
    BOOL _changed;
}
- (void)save:(UIColor *)color {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return;
    NSInteger rgb = (lround(MIN(1, MAX(0, r)) * 255) << 16) | (lround(MIN(1, MAX(0, g)) * 255) << 8) | lround(MIN(1, MAX(0, b)) * 255);
    SGSetInt(SGRKeyBackground, rgb);
    _changed = YES;
}
// Saved on every tap in the grid, spectrum or sliders, not only when the picker closes.
- (void)colorPickerViewController:(UIColorPickerViewController *)picker didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    if (!continuously) [self save:color];
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    [self save:picker.selectedColor];
    if (!_changed) return;
    _changed = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Color guardado"
            message:@"Cierra Spotify por completo y ábrelo otra vez para aplicarlo." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
}
@end

void SGRPickBackground(void) {
    static SGRBackgroundPicker *delegate;
    if (!delegate) delegate = [SGRBackgroundPicker new];
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.supportsAlpha = NO;
    NSInteger stored = SGInt(SGRKeyBackground, 0);
    picker.selectedColor = [UIColor colorWithRed:((stored >> 16) & 0xFF) / 255.0 green:((stored >> 8) & 0xFF) / 255.0
                                            blue:(stored & 0xFF) / 255.0 alpha:1];
    picker.delegate = delegate;
    [SGTopController() presentViewController:picker animated:YES completion:nil];
}

%ctor {
    if (!SGRedesignedUI()) return;
    sg_bg = SGInt(SGRKeyBackground, -1);
    sg_light = sg_bg >= 0 && 0.299 * channel(16) + 0.587 * channel(8) + 0.114 * channel(0) > 0.6;
    %init;
    if (sg_light) {
        %init(Light);
        // Spotify's field may set its own colours after it takes focus or with each change of the text, so
        // this runs a turn later.
        for (NSNotificationName name in @[UIKeyboardWillShowNotification, UITextFieldTextDidBeginEditingNotification,
                 UITextFieldTextDidChangeNotification, UITextViewTextDidBeginEditingNotification, UITextViewTextDidChangeNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
                lightTyping();
                dispatch_async(dispatch_get_main_queue(), ^{ lightTyping(); });
            }];
        }
        [NSNotificationCenter.defaultCenter addObserverForName:UIKeyboardWillHideNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
            lightWindows(NO);
        }];
    }
}
