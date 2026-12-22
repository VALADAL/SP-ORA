#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Home.h"
#import "HomeShelf.h"
#import "Redesigned/Kit/SGRLight.h"
#import <objc/runtime.h>

// Below this a card's picture is a glyph or a placeholder, not a cover.
static const CGFloat kCoverMinWidth = 80;

static char kImageKey, kRetryKey, kPosterKey;

BOOL SGRHomeGlassStyle(void) {
    static BOOL glass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ glass = SGRedesignedUI() && SGFlag(SGRKeyHomeGlass, YES); });
    return glass;
}

SGModRow *SGRHomeStyleRow(void) {
    return SGWithSymbol(SGSwitchRow(@"Home page", @"Glass playlists and a gradient. Set the first shelf size separately.", SGRKeyHomeGlass), @"house");
}

static void roundCorners(UIView *view, CGFloat radius) {
    CALayer *layer = view.layer;
    if (layer.cornerRadius != radius) layer.cornerRadius = radius;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
}

// A large card drawn as a 9:16 poster of our own over Spotify's square picture and text. Touches pass through.
@interface SGRPoster : UIImageView
@property (nonatomic, readonly) UILabel *caption;
@end

@implementation SGRPoster {
    CAGradientLayer *_shade;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.contentMode = UIViewContentModeScaleAspectFill;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    self.layer.cornerRadius = 22;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    UIColor *base = SGRLightBackground() ? UIColor.whiteColor : UIColor.blackColor;
    _shade = [CAGradientLayer layer];
    _shade.colors = @[(id)[base colorWithAlphaComponent:0].CGColor, (id)[base colorWithAlphaComponent:0.92].CGColor];
    _shade.locations = @[@0.55, @0.92];
    [self.layer addSublayer:_shade];
    _caption = [UILabel new];
    _caption.numberOfLines = 3;
    _caption.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _caption.textColor = SGRLightBackground() ? UIColor.blackColor : UIColor.whiteColor;
    [self addSubview:_caption];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _shade.frame = self.bounds;
    CGFloat width = self.bounds.size.width - 24;
    CGFloat height = [_caption sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height;
    _caption.frame = CGRectMake(12, self.bounds.size.height - height - 12, width, height);
}
@end

// Quick picks: a row of our own, cover at the leading edge and two lines beside it.
@interface SGRRow : UIView
@property (nonatomic, readonly) UIImageView *cover;
@property (nonatomic, readonly) UILabel *title;
@property (nonatomic, readonly) UILabel *detail;
@end

@implementation SGRRow
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 8;
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _title.textColor = SGRLightBackground() ? UIColor.blackColor : UIColor.whiteColor;
    _detail = [UILabel new];
    _detail.font = [UIFont systemFontOfSize:13];
    _detail.textColor = [_title.textColor colorWithAlphaComponent:0.65];
    for (UIView *view in @[_cover, _title, _detail]) [self addSubview:view];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = self.bounds.size.height, width = MAX(0, self.bounds.size.width - 60);
    _cover.frame = CGRectMake(0, (height - 48) / 2, 48, 48);
    BOOL two = _detail.text.length > 0;
    _title.frame = CGRectMake(60, two ? height / 2 - 19 : height / 2 - 10, width, 20);
    _detail.frame = CGRectMake(60, height / 2 + 2, width, 18);
}
@end

static char kRowKey;

static void poster(UIView *card, UIView *holder) {
    SGRPoster *view = objc_getAssociatedObject(card, &kPosterKey);
    UIImageView *cover = nil;
    for (UIView *sub in holder.subviews) {
        if ([sub isKindOfClass:UIImageView.class]) cover = (UIImageView *)sub;
    }
    SGRRow *row = objc_getAssociatedObject(card, &kRowKey);
    NSInteger style = cover.image ? SGRHomeShelfStyle(card) : SGRShelfPlain;
    BOOL listed = style == SGRShelfRows, tall = style == SGRShelfPosters;
    // Spotify's own layout hides behind ours, and comes back when the cell is reused elsewhere.
    for (UIView *sub in card.subviews) {
        if (sub != view && sub != row) sub.alpha = listed ? 0 : 1;
    }
    view.hidden = !tall;
    row.hidden = !listed;
    if (!listed && !tall) return;
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    SGForEachView(card, ^(UIView *v) {
        if (v == view.caption || v == row.title || v == row.detail || ![v isKindOfClass:UILabel.class]) return;
        NSString *text = ((UILabel *)v).text;
        if (text.length && ![lines containsObject:text]) [lines addObject:text];
    });
    if (listed) {
        if (!row) {
            row = [[SGRRow alloc] initWithFrame:card.bounds];
            objc_setAssociatedObject(card, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (row.superview != card) [card addSubview:row];
        [card bringSubviewToFront:row];
        row.hidden = NO;
        row.frame = card.bounds;
        row.cover.image = cover.image;
        row.title.text = lines.firstObject;
        row.detail.text = lines.count > 1 ? [[lines subarrayWithRange:NSMakeRange(1, lines.count - 1)] componentsJoinedByString:@" · "] : nil;
        [row setNeedsLayout];
        return;
    }
    if (!view) {
        view = [[SGRPoster alloc] initWithFrame:card.bounds];
        objc_setAssociatedObject(card, &kPosterKey, view, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (view.superview != card) [card addSubview:view];
    [card bringSubviewToFront:view];
    view.hidden = NO;
    view.frame = card.bounds;
    view.image = cover.image;
    view.caption.text = [lines componentsJoinedByString:@"\n"];
    [view setNeedsLayout];
}

static void roundCover(UIView *card) {
    UIView *holder = SGRFindByIdentifier(card, @"Encore.ImageView", &kImageKey);
    if (holder.bounds.size.width < kCoverMinWidth) return;
    // Large cards are the cover and its text, with no plate behind them.
    CGFloat radius = SGRHomeGlassStyle() && SGRHomeShelfStyle(card) != SGRShelfPlain ? 18 : SGRRadiusCover;
    for (UIView *sub in holder.subviews) {
        if (![sub isKindOfClass:UIImageView.class]) continue;
        roundCorners(sub, radius);
        if (!sub.layer.masksToBounds) sub.layer.masksToBounds = YES;
        __weak UIView *weakCard = card;
        SGRObserveImage((UIImageView *)sub, ^(UIImageView *image) {
            UIView *strong = weakCard;
            if (strong && [image isDescendantOfView:strong]) [strong setNeedsLayout];
        });
    }
    poster(card, holder);
}

static void calmDJ(UIView *card) {
    for (UIView *sub in card.subviews) {
        NSString *name = NSStringFromClass(sub.class);
        if (![name containsString:@"TranscriptView"] && ![name containsString:@"BetaBadge"]) continue;
        if (sub.alpha != 0) sub.alpha = 0;
        sub.accessibilityElementsHidden = YES;
        SGForEachView(sub, ^(UIView *v) {
            if ([v isKindOfClass:UILabel.class]) SGRSuppress(v);
        });
    }
}

static void style(UIView *button) {
    NSString *identifier = button.accessibilityIdentifier;
    if ([identifier isEqualToString:@"Shortcut.Card.Home"]) {
        CGFloat pill = SGRHomeGlassStyle() ? MIN(18, button.bounds.size.height / 2) : SGRRadiusCover;
        roundCorners(button, pill);
        if (button.superview.layer.cornerRadius > 0) roundCorners(button.superview, pill);
        SGRHomeStyleTile(button);
        // The first pass can come before the tile has its size: lay it out once more a moment later.
        if (SGRHomeGlassStyle() && !objc_getAssociatedObject(button, &kRetryKey)) {
            objc_setAssociatedObject(button, &kRetryKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UIView *weak = button;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weak setNeedsLayout]; });
        }
        return;
    }
    if ([identifier isEqualToString:@"Components.UI.HomeCard"]) {
        roundCover(button);
        return;
    }
    static Class dj;
    if (!dj) dj = NSClassFromString(@"_TtC30Discovery_MediumDensityCardKit9DJMDCView");
    if (dj && [button.superview isKindOfClass:dj]) {
        roundCorners(button, SGRRadiusCard);
        calmDJ(button);
        static dispatch_once_t once;
        dispatch_once(&once, ^{ SGLog(@"redesign home: DJ card at the card radius, transcript gone"); });
    }
}

%hook _TtC19LegacyUI_ECMCoreKit31InteractableLayoutBackingButton
- (void)layoutSubviews {
    %orig;
    CFTimeInterval began = SGRHomeProbeBegin();
    style((UIView *)self);
    SGRHomeProbeEnd(SGRHomeProbeCards, began);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[
        @"_TtC19LegacyUI_ECMCoreKit31InteractableLayoutBackingButton",
        @"_TtC30Discovery_MediumDensityCardKit9DJMDCView",
    ]);
}
