// "Diseño nuevo": the mod's own Home, laid over Spotify's page. Its contents are read off Spotify's cards, so
// Spotify's list stays underneath and a tap is handed back to the card it came from.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRLight.h"
#import "Redesigned/Navbar/Navbar.h"
#import <objc/runtime.h>

@interface SGRHomeItem : NSObject
@property (nonatomic, copy) NSString *title, *subtitle, *kind;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, weak) UIView *card;
@property (nonatomic) BOOL shortcut;
@property (nonatomic) CGFloat offset;   // where Spotify's list showed it
@end
@implementation SGRHomeItem
@end

@interface SGRHomeTile : UIControl
@property (nonatomic, strong) SGRHomeItem *item;
@end
@implementation SGRHomeTile
- (void)setHighlighted:(BOOL)on { [super setHighlighted:on]; self.alpha = on ? 0.6 : 1; }
@end

// The card's texts, top to bottom, and its picture.
static SGRHomeItem *readCard(UIView *card) {
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    __block UIImage *image = nil;
    __block CGFloat area = 0;
    SGForEachView(card, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) [labels addObject:(UILabel *)v];
        if ([v isKindOfClass:UIImageView.class]) {
            UIImage *found = ((UIImageView *)v).image;
            CGFloat size = v.bounds.size.width * v.bounds.size.height;
            if (found && size > area) { image = found; area = size; }
        }
    });
    if (!labels.count) return nil;
    [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        CGFloat ay = [a convertPoint:CGPointZero toView:card].y, by = [b convertPoint:CGPointZero toView:card].y;
        return ay < by ? NSOrderedAscending : ay > by ? NSOrderedDescending : NSOrderedSame;
    }];
    SGRHomeItem *item = [SGRHomeItem new];
    item.shortcut = [card.accessibilityIdentifier isEqualToString:@"Shortcut.Card.Home"];
    NSUInteger first = !item.shortcut && labels.count > 1 ? 1 : 0;   // a shelf card's first line is its kind
    item.kind = first ? labels[0].text : nil;
    item.title = labels[first].text;
    item.subtitle = labels.count > first + 1 ? labels[first + 1].text : @"";
    item.image = image;
    item.card = card;
    return item;
}

static BOOL tapCard(UIView *card) {
    for (UIView *v = card; v && ![v isKindOfClass:UICollectionViewCell.class]; v = v.superview) {
        if ([v isKindOfClass:UIControl.class]) {
            [(UIControl *)v sendActionsForControlEvents:UIControlEventTouchUpInside];
            return YES;
        }
    }
    __block BOOL sent = NO;
    SGForEachView(card, ^(UIView *v) {
        if (!sent) sent = SGRFireTapRecognizers(v);
    });
    return sent;
}

static UILabel *text(NSString *string, CGFloat size, UIFontWeight weight, CGFloat alpha, CGRect frame) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = [UIColor colorWithWhite:1 alpha:alpha];
    label.text = string;
    return label;
}

@interface SGRHomeView : UIView
@property (nonatomic, weak) UIScrollView *source;
- (void)tick;
@end

@implementation SGRHomeView {
    UIScrollView *_scroll;
    CAGradientLayer *_glow;
    NSMutableArray<SGRHomeItem *> *_items;
    NSString *_filter, *_drawn;
    NSUInteger _step;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.blackColor;   // the chosen background colour replaces it
    _glow = [CAGradientLayer layer];
    _glow.colors = @[(id)[UIColor.systemIndigoColor colorWithAlphaComponent:0.45].CGColor,
                     (id)[UIColor.systemIndigoColor colorWithAlphaComponent:0].CGColor];
    [self.layer addSublayer:_glow];
    _scroll = [UIScrollView new];
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self addSubview:_scroll];
    _items = [NSMutableArray array];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _glow.frame = CGRectMake(0, 0, self.bounds.size.width, 320);
    CGFloat top = self.safeAreaInsets.top + 64;   // under the title and the avatar
    CGRect frame = CGRectMake(0, top, self.bounds.size.width, MAX(0, self.bounds.size.height - top));
    if (!CGRectEqualToRect(_scroll.frame, frame)) { _scroll.frame = frame; _drawn = nil; }
}

- (void)harvest {
    SGForEachView(self.source, ^(UIView *v) {
        NSString *name = v.accessibilityIdentifier;
        if (![name isEqualToString:@"Components.UI.HomeCard"] && ![name isEqualToString:@"Shortcut.Card.Home"]) return;
        SGRHomeItem *seen = readCard(v);
        if (!seen) return;
        seen.offset = self.source.contentOffset.y;
        for (SGRHomeItem *old in self->_items) {
            if (![old.title isEqualToString:seen.title] || ![old.subtitle isEqualToString:seen.subtitle]) continue;
            old.card = v;
            old.offset = seen.offset;
            if (seen.image) old.image = seen.image;
            return;
        }
        [self->_items addObject:seen];
    });
}

// Spotify only builds the cards on screen, so its hidden list is walked down a screen at a time, once.
- (void)tick {
    UIScrollView *list = self.source;
    if (!list || !self.window) return;
    [self harvest];
    if (_step <= 6) {
        CGFloat top = -list.adjustedContentInset.top;
        CGFloat end = MAX(top, list.contentSize.height - list.bounds.size.height);
        CGFloat y = _step < 6 ? MIN(end, top + _step * list.bounds.size.height * 0.8) : top;
        [list setContentOffset:CGPointMake(0, y) animated:NO];
        _step++;
    }
    if (!_scroll.isDragging && !_scroll.isDecelerating) [self draw];
}

- (void)tapped:(SGRHomeTile *)tile {
    SGRHomeItem *item = tile.item;
    SGRHomeItem *now = item.card.window ? readCard(item.card) : nil;
    if (![now.title isEqualToString:item.title]) {
        // The card was reused for something else: bring Spotify's list back to it.
        item.card = nil;
        [self.source setContentOffset:CGPointMake(0, item.offset) animated:NO];
        [self.source layoutIfNeeded];
        [self harvest];
    }
    if (!item.card || !tapCard(item.card)) SGLog(@"own home: nothing to tap for %@", item.title);
}

- (void)filtered:(UIButton *)pill {
    NSString *kind = pill.currentTitle;
    _filter = [kind isEqualToString:@"Todo"] ? nil : kind;
    _drawn = nil;
    [self draw];
}

- (SGRHomeTile *)tile:(SGRHomeItem *)item frame:(CGRect)frame picture:(CGRect)picture {
    SGRHomeTile *tile = [[SGRHomeTile alloc] initWithFrame:frame];
    tile.item = item;
    tile.isAccessibilityElement = YES;
    tile.accessibilityLabel = item.title;
    UIImageView *image = [[UIImageView alloc] initWithFrame:picture];
    image.image = item.image;
    image.contentMode = UIViewContentModeScaleAspectFill;
    image.clipsToBounds = YES;
    image.layer.cornerRadius = picture.size.width > 100 ? 18 : 10;
    image.layer.cornerCurve = kCACornerCurveContinuous;
    [tile addSubview:image];
    [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    return tile;
}

// Rows of four to a column (width 0), or covers of the given size, swiped sideways.
- (CGFloat)shelf:(NSString *)name items:(NSArray<SGRHomeItem *> *)items size:(CGSize)size at:(CGFloat)y {
    if (!items.count) return y;
    CGFloat width = _scroll.bounds.size.width;
    [_scroll addSubview:text(name, 26, UIFontWeightBold, 1, CGRectMake(20, y, width - 40, 32))];
    BOOL rows = size.width == 0;
    CGFloat height = rows ? 4 * 64 : size.height + 44, column = width - 60;
    UIScrollView *shelf = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y + 44, width, height)];
    shelf.showsHorizontalScrollIndicator = NO;
    CGFloat x = 20;
    for (NSUInteger i = 0; i < items.count; i++) {
        SGRHomeItem *item = items[i];
        if (rows) {
            SGRHomeTile *tile = [self tile:item frame:CGRectMake(20 + (i / 4) * (column + 12), (i % 4) * 64, column, 64)
                                   picture:CGRectMake(0, 6, 52, 52)];
            [tile addSubview:text(item.title, 16, UIFontWeightSemibold, 1, CGRectMake(64, 12, column - 64, 20))];
            [tile addSubview:text(item.subtitle, 14, UIFontWeightRegular, 0.65, CGRectMake(64, 33, column - 64, 18))];
            [shelf addSubview:tile];
            x = CGRectGetMaxX(tile.frame);
        } else {
            SGRHomeTile *tile = [self tile:item frame:CGRectMake(x, 0, size.width, height)
                                   picture:CGRectMake(0, 0, size.width, size.height)];
            [tile addSubview:text(item.title, 15, UIFontWeightSemibold, 1, CGRectMake(0, size.height + 8, size.width, 19))];
            [tile addSubview:text(item.subtitle, 13, UIFontWeightRegular, 0.65, CGRectMake(0, size.height + 28, size.width, 16))];
            [shelf addSubview:tile];
            x += size.width + 14;
        }
    }
    shelf.contentSize = CGSizeMake(x + 20, height);
    [_scroll addSubview:shelf];
    return y + 44 + height + 26;
}

- (void)draw {
    NSUInteger pictures = 0;
    for (SGRHomeItem *item in _items) pictures += item.image != nil;
    NSString *state = [NSString stringWithFormat:@"%lu/%lu/%@", (unsigned long)_items.count, (unsigned long)pictures, _filter];
    if ([state isEqualToString:_drawn]) return;
    _drawn = state;
    for (UIView *v in _scroll.subviews) [v removeFromSuperview];

    NSMutableArray *feed = [NSMutableArray array], *mine = [NSMutableArray array];
    NSMutableOrderedSet<NSString *> *kinds = [NSMutableOrderedSet orderedSetWithObject:@"Todo"];
    for (SGRHomeItem *item in _items) {
        if (item.kind.length && item.kind.length < 14) [kinds addObject:item.kind];
        if (_filter && ![item.kind isEqualToString:_filter]) continue;
        [(item.shortcut ? mine : feed) addObject:item];
    }
    UIScrollView *pills = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 4, _scroll.bounds.size.width, 36)];
    pills.showsHorizontalScrollIndicator = NO;
    CGFloat x = 20;
    for (NSString *kind in kinds) {
        UIButton *pill = [UIButton buttonWithType:UIButtonTypeCustom];
        [pill setTitle:kind forState:UIControlStateNormal];
        [pill setTitleColor:SGRLightBackground() ? UIColor.blackColor : UIColor.whiteColor forState:UIControlStateNormal];
        pill.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        pill.backgroundColor = [UIColor colorWithWhite:SGRLightBackground() ? 0 : 1 alpha:[kind isEqualToString:_filter ?: @"Todo"] ? 0.28 : 0.11];
        CGFloat wide = ceil(pill.intrinsicContentSize.width) + 30;
        pill.frame = CGRectMake(x, 0, wide, 36);
        pill.layer.cornerRadius = 18;
        [pill addTarget:self action:@selector(filtered:) forControlEvents:UIControlEventTouchUpInside];
        [pills addSubview:pill];
        x += wide + 8;
    }
    pills.contentSize = CGSizeMake(x + 12, 36);
    [_scroll addSubview:pills];

    NSUInteger quick = MIN((NSUInteger)12, feed.count), mixes = MIN((NSUInteger)8, feed.count - quick);
    CGFloat y = 62;
    y = [self shelf:@"Selección rápida" items:[feed subarrayWithRange:NSMakeRange(0, quick)] size:CGSizeZero at:y];
    y = [self shelf:@"Tus mezclas" items:[feed subarrayWithRange:NSMakeRange(quick, mixes)] size:CGSizeMake(220, 220) at:y];
    y = [self shelf:@"Destacados" items:[feed subarrayWithRange:NSMakeRange(quick + mixes, feed.count - quick - mixes)]
               size:CGSizeMake(162, 288) at:y];
    y = [self shelf:@"Tus accesos" items:mine size:CGSizeMake(116, 116) at:y];
    _scroll.contentSize = CGSizeMake(_scroll.bounds.size.width, y + 180);   // clear of the mini player and tab bar
}
@end

static char kHomeKey;

static void layOver(UIViewController *page) {
    UIView *view = page.viewIfLoaded;
    __block UIScrollView *list = nil;
    __block UIView *header = nil;
    SGForEachView(view, ^(UIView *v) {
        NSString *name = NSStringFromClass(v.class);
        if (!header && [name containsString:@"HomeHeaderView"]) header = v;
        if (!list && [name containsString:@"TouchCancellingCollectionView"] && v.bounds.size.height >= 300) list = (UIScrollView *)v;
    });
    if (!list || !header) return;
    UIView *node = header;
    while (node.superview && ![list isDescendantOfView:node.superview]) node = node.superview;
    UIView *parent = node.superview, *branch = list;
    while (branch.superview && branch.superview != parent) branch = branch.superview;
    if (!parent || branch == node) return;

    SGRHomeView *home = objc_getAssociatedObject(page, &kHomeKey);
    if (!home) {
        home = [SGRHomeView new];
        objc_setAssociatedObject(page, &kHomeKey, home, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak SGRHomeView *weak = home;
        [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
            if (weak) [weak tick];
            else [timer invalidate];
        }];
    }
    home.source = list;
    list.accessibilityElementsHidden = YES;
    if (home.superview != parent) {
        [parent insertSubview:home aboveSubview:branch];
        [parent bringSubviewToFront:node];
    }
    CGRect frame = [parent convertRect:view.bounds fromView:view];
    if (!CGRectEqualToRect(home.frame, frame)) home.frame = frame;
}

%hook _TtC19Home_FunkisPageImpl20FunkisViewController
- (void)viewDidLayoutSubviews {
    %orig;
    layOver((UIViewController *)self);
}
%end

%ctor {
    if (!SGRedesignedUI() || !SGROwnDesign()) return;
    %init;
}
