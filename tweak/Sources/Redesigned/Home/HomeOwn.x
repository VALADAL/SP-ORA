// "Diseño nuevo": the mod's own Home, laid over Spotify's page. Its contents are read off Spotify's cards, so
// Spotify's list stays underneath and a tap is handed back to the card it came from.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRLight.h"
#import "Redesigned/Navbar/Navbar.h"
#import "Settings/SGPageStyle.h"
#import <objc/runtime.h>

@interface SGRHomeItem : NSObject
@property (nonatomic, copy) NSString *title, *subtitle, *kind;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, weak) UIView *card;
@property (nonatomic) BOOL shortcut;
@property (nonatomic) CGFloat pixels;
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
            CGFloat width = found.size.width * found.scale, size = width * found.size.height * found.scale;
            if (width >= 100 && size > area) { image = found; area = size; }
        }
    });
    if (!labels.count) return nil;
    [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        CGFloat ay = [a convertPoint:CGPointZero toView:card].y, by = [b convertPoint:CGPointZero toView:card].y;
        return ay < by ? NSOrderedAscending : ay > by ? NSOrderedDescending : NSOrderedSame;
    }];
    SGRHomeItem *item = [SGRHomeItem new];
    item.shortcut = [card.accessibilityIdentifier isEqualToString:@"Shortcut.Card.Home"];
    static NSSet<NSString *> *kinds;
    if (!kinds) kinds = [NSSet setWithArray:@[@"Playlist", @"Single", @"Album", @"EP", @"Artist", @"Podcast", @"Episode", @"Compilation", @"Sencillo", @"Álbum", @"Artista"]];
    NSUInteger first = labels.count > 1 && [kinds containsObject:labels[0].text] ? 1 : 0;
    item.kind = first ? labels[0].text : nil;
    item.title = labels[first].text;
    item.subtitle = labels.count > first + 1 ? labels[first + 1].text : @"";
    item.image = image;
    item.pixels = area;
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

static void pressPlay(NSUInteger tries) {
    if (!tries) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __block UIView *play = nil;
        SGForEachView(SGTopController().view, ^(UIView *v) {
            if (!play && v.window && [v.accessibilityIdentifier isEqualToString:@"header-play-button"]) play = v;
        });
        if (!play) {
            pressPlay(tries - 1);
            return;
        }
        __block UIControl *control = nil;
        SGForEachView(play, ^(UIView *v) {
            if (!control && [v isKindOfClass:UIControl.class]) control = (UIControl *)v;
        });
        // Already playing this one: pressing would pause it.
        if (!control || [control.accessibilityLabel localizedCaseInsensitiveContainsString:@"paus"]) return;
        [control sendActionsForControlEvents:UIControlEventTouchUpInside];
        UINavigationController *navigation = nil;
        for (UIResponder *r = play; r && !navigation; r = r.nextResponder) {
            if ([r isKindOfClass:UIViewController.class]) navigation = ((UIViewController *)r).navigationController;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [navigation popViewControllerAnimated:YES];
        });
    });
}

static UILabel *text(NSString *string, CGFloat size, UIFontWeight weight, CGFloat alpha, CGRect frame) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = [UIColor colorWithWhite:1 alpha:alpha];
    label.text = string;
    return label;
}

BOOL SGRHomeOwnWalking;

#define kOrderKey @"spotifyglass.redesign.own.order"
#define kHiddenKey @"spotifyglass.redesign.own.hidden"

// The sections in the person's order, and the ones they have switched off.
static NSArray<NSString *> *sectionOrder(void) {
    NSArray *all = @[@"Selección rápida", @"Tus mezclas", @"Destacados", @"Tus accesos"];
    NSMutableArray *order = [NSMutableArray array];
    for (NSString *name in [NSUserDefaults.standardUserDefaults stringArrayForKey:kOrderKey] ?: @[]) {
        if ([all containsObject:name]) [order addObject:name];
    }
    for (NSString *name in all) if (![order containsObject:name]) [order addObject:name];
    return order;
}

// Spotify's own shortcuts follow the mod's sections, so a second copy of them starts off switched off.
static NSArray<NSString *> *sectionsHidden(void) {
    return [NSUserDefaults.standardUserDefaults stringArrayForKey:kHiddenKey] ?: @[@"Tus accesos"];
}

@interface SGRHomeEditor : UITableViewController
@property (nonatomic, copy) void (^changed)(void);
@end
@implementation SGRHomeEditor {
    NSMutableArray<NSString *> *_order;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    _order = [sectionOrder() mutableCopy];
    self.title = @"Toca para ocultar, arrastra para mover";
    self.tableView.editing = YES;
    self.tableView.allowsSelectionDuringEditing = YES;
    __weak SGRHomeEditor *weak = self;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithPrimaryAction:
        [UIAction actionWithTitle:@"Listo" image:nil identifier:nil handler:^(UIAction *a) {
            [weak dismissViewControllerAnimated:YES completion:weak.changed];
        }]];
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return (NSInteger)_order.count; }
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    NSString *name = _order[(NSUInteger)path.row];
    cell.textLabel.text = name;
    cell.editingAccessoryType = [sectionsHidden() containsObject:name] ? UITableViewCellAccessoryNone : UITableViewCellAccessoryCheckmark;
    return cell;
}
- (UITableViewCellEditingStyle)tableView:(UITableView *)table editingStyleForRowAtIndexPath:(NSIndexPath *)path { return UITableViewCellEditingStyleNone; }
- (BOOL)tableView:(UITableView *)table shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)path { return NO; }
- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)path { return YES; }
- (void)tableView:(UITableView *)table moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSString *name = _order[(NSUInteger)from.row];
    [_order removeObjectAtIndex:(NSUInteger)from.row];
    [_order insertObject:name atIndex:(NSUInteger)to.row];
    [NSUserDefaults.standardUserDefaults setObject:_order forKey:kOrderKey];
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    NSString *name = _order[(NSUInteger)path.row];
    NSMutableArray *hidden = [sectionsHidden() mutableCopy];
    if ([hidden containsObject:name]) [hidden removeObject:name];
    else [hidden addObject:name];
    [NSUserDefaults.standardUserDefaults setObject:hidden forKey:kHiddenKey];
    [table reloadData];
}
@end

@interface SGRHomeView : UIView
@property (nonatomic, weak) UIScrollView *source;
- (void)tick;
- (BOOL)embedded;
- (void)fit;
@end

@implementation SGRHomeView {
    UIScrollView *_scroll;
    CAGradientLayer *_glow;
    NSMutableArray<SGRHomeItem *> *_items;
    NSString *_filter, *_drawn;
    NSUInteger _step, _wait;
    UIView *_clip;
    CAGradientLayer *_fade;
    BOOL _embedded;
    CGFloat _base;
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
    _clip = [UIView new];
    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)[UIColor colorWithWhite:1 alpha:0].CGColor, (id)UIColor.whiteColor.CGColor];
    _clip.layer.mask = _fade;
    [_clip addSubview:_scroll];
    [self addSubview:_clip];
    _items = [NSMutableArray array];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_embedded) return;
    _glow.frame = CGRectMake(0, 0, self.bounds.size.width, 320);
    CGFloat top = self.safeAreaInsets.top + 56;   // under the title and the avatar
    CGRect frame = CGRectMake(0, top, self.bounds.size.width, MAX(0, self.bounds.size.height - top));
    if (!CGRectEqualToRect(_clip.frame, frame)) {
        _clip.frame = frame;
        _scroll.frame = _clip.bounds;
        _fade.frame = _clip.bounds;
        _fade.locations = @[@0, @(frame.size.height > 0 ? 20 / frame.size.height : 0)];
        _drawn = nil;
    }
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
            if (seen.pixels > old.pixels) {
                old.image = seen.image;
                old.pixels = seen.pixels;
            }
            return;
        }
        // Once inside the list the sections stay as they are: what comes later is below them already.
        if (!self->_embedded) [self->_items addObject:seen];
    });
}

// Spotify only builds the cards on screen, so its hidden list is walked down a screen at a time, once.
- (void)tick {
    UIScrollView *list = self.source;
    if (!list || !self.window) return;
    if (!_embedded) SGRHomeOwnWalking = YES;
    [self harvest];
    if (_step > 6 && !_embedded) [self embed];
    if (_step <= 6 && ++_wait % 3 == 0) {
        CGFloat top = -list.adjustedContentInset.top;
        CGFloat end = MAX(top, list.contentSize.height - list.bounds.size.height);
        CGFloat y = _step < 6 ? MIN(end, top + _step * list.bounds.size.height * 0.8) : top;
        [list setContentOffset:CGPointMake(0, y) animated:NO];
        _step++;
    }
    if (!list.isDragging && !_scroll.isDragging && !_scroll.isDecelerating) [self draw];
    if (_embedded) [self fit];
}

// The walk is over: the sections move into Spotify's list, above its first row, and Spotify's feed follows them.
- (void)embed {
    UIScrollView *list = self.source;
    _embedded = YES;
    SGRHomeOwnWalking = NO;
    _base = list.contentInset.top;
    _glow.hidden = YES;
    self.backgroundColor = UIColor.clearColor;
    _clip.layer.mask = nil;
    _scroll.scrollEnabled = NO;
    list.accessibilityElementsHidden = NO;
    [list addSubview:self];
    _drawn = nil;
    [self draw];
    [self fit];
    [list setContentOffset:CGPointMake(0, -list.adjustedContentInset.top) animated:NO];
}

- (void)fit {
    UIScrollView *list = self.source;
    CGFloat height = _scroll.contentSize.height;
    CGRect frame = CGRectMake(0, -height, list.bounds.size.width, height);
    if (!CGRectEqualToRect(self.frame, frame)) self.frame = frame;
    _clip.frame = self.bounds;
    _scroll.frame = self.bounds;
    UIEdgeInsets inset = list.contentInset;
    if (fabs(inset.top - (_base + height)) > 0.5) {
        inset.top = _base + height;
        list.contentInset = inset;
    }
}

- (BOOL)embedded { return _embedded; }

- (void)tapped:(SGRHomeTile *)tile {
    CGPoint was = self.source.contentOffset;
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
    else if (tile.tag) pressPlay(10);
    if (_embedded) [self.source setContentOffset:was animated:NO];
}

- (void)filtered:(UIButton *)pill {
    NSString *kind = pill.currentTitle;
    if (pill) _filter = [kind isEqualToString:@"Todo"] ? nil : kind;
    _drawn = nil;
    [self draw];
    if (_embedded) {
        [self fit];
        [self.source setContentOffset:CGPointMake(0, -self.source.adjustedContentInset.top) animated:NO];
    }
}

- (void)edit {
    SGRHomeEditor *editor = [[SGRHomeEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak SGRHomeView *weak = self;
    editor.changed = ^{ [weak filtered:nil]; };
    [SGTopController() presentViewController:[[UINavigationController alloc] initWithRootViewController:editor] animated:YES completion:nil];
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
    image.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.18];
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
    [_scroll addSubview:text(name, 22, UIFontWeightBold, 1, CGRectMake(20, y, width - 40, 28))];
    BOOL rows = size.width == 0;
    CGFloat height = rows ? 4 * 64 : size.height + 44, column = width - 60;
    UIScrollView *shelf = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y + 38, width, height)];
    shelf.showsHorizontalScrollIndicator = NO;
    CGFloat x = 20;
    for (NSUInteger i = 0; i < items.count; i++) {
        SGRHomeItem *item = items[i];
        if (rows) {
            SGRHomeTile *tile = [self tile:item frame:CGRectMake(20 + (i / 4) * (column + 12), (i % 4) * 64, column, 64)
                                   picture:CGRectMake(0, 6, 52, 52)];
            tile.tag = 1;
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
    return y + 38 + height + 22;
}

- (void)draw {
    double pictures = 0;
    for (SGRHomeItem *item in _items) pictures += item.pixels;
    NSString *state = [NSString stringWithFormat:@"%lu/%.0f/%@", (unsigned long)_items.count, pictures, _filter];
    if ([state isEqualToString:_drawn]) return;
    _drawn = state;
    for (UIView *v in _scroll.subviews) [v removeFromSuperview];

    NSMutableArray *feed = [NSMutableArray array], *mine = [NSMutableArray array];
    NSMutableOrderedSet<NSString *> *kinds = [NSMutableOrderedSet orderedSetWithObject:@"Todo"];
    for (SGRHomeItem *item in _items) {
        if (item.kind.length) [kinds addObject:item.kind];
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
    CGFloat y = 52;
    NSArray *hidden = sectionsHidden();
    for (NSString *name in sectionOrder()) {
        if ([hidden containsObject:name]) continue;
        if ([name isEqualToString:@"Selección rápida"]) {
            y = [self shelf:name items:[feed subarrayWithRange:NSMakeRange(0, quick)] size:CGSizeZero at:y];
        } else if ([name isEqualToString:@"Tus mezclas"]) {
            y = [self shelf:name items:[feed subarrayWithRange:NSMakeRange(quick, mixes)] size:CGSizeMake(220, 220) at:y];
        } else if ([name isEqualToString:@"Destacados"]) {
            y = [self shelf:name items:[feed subarrayWithRange:NSMakeRange(quick + mixes, feed.count - quick - mixes)]
                       size:CGSizeMake(162, 288) at:y];
        } else {
            y = [self shelf:name items:mine size:CGSizeMake(116, 116) at:y];
        }
    }
    UIButton *edit = [UIButton buttonWithType:UIButtonTypeSystem];
    [edit setTitle:@"Personalizar secciones" forState:UIControlStateNormal];
    edit.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    edit.frame = CGRectMake(20, y, _scroll.bounds.size.width - 40, 36);
    [edit addTarget:self action:@selector(edit) forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:edit];
    y += 36 + 22;
    _scroll.contentSize = CGSizeMake(_scroll.bounds.size.width, _embedded ? y : y + 180);   // clear of the mini player and tab bar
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
    if (home.embedded) {
        [home fit];
        return;
    }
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
