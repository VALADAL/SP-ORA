// Home redesign: Top picks, the first shelf of cards drawn large the way the Music app draws its top shelf.
//
// A shelf is a Home_CarouselKit.TouchCancellingCollectionView in a cell of the page's list (HomeSections.x), a
// compositional layout of its own with cards 149 by 195 under a 40pt heading (trees: the 393x235 shelf, cards at
// {149, 195}: a square picture over 46pt of text). Its sizes are Spotify's, made by the layout's section provider each
// time the layout is asked for one. So every compositional layout's provider is wrapped, and while the large shelf's
// provider runs, a size kSmallest or more wide is made kScale as wide and taller by as much as it widened: the
// picture grows, the text under it does not. The page's cell is made taller by the same amount.
//
// The shelf drawn large is the one nearest the top of the page: the lowest index any shelf has been measured at.
// Cells are reused across shelves, so each measuring sets or clears the mark on the layout it holds.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Kit/SGRBridges.h"
#import "Home.h"
#import "HomeShelf.h"
#import "Redesigned/Kit/SGRLight.h"

static const CGFloat kScale = 1.25, kSmallest = 120, kHeading = 40;
static const NSInteger kGradientDefault = 0, kGradientCustom = 1, kGradientSong = 2;
// Spotify's card is its square picture over this much text.
static const CGFloat kTextHeight = 46;
static NSNotificationName const kGradientSettingsDidChange = @"spotifyglass.redesign.home.gradientSettingsDidChange";
static char kAuraKey, kAuraShownKey, kAuraImageKey, kAuraTriesKey;
static char kLargeKey, kNaturalKey, kWrappedKey, kWidthKey, kAskedKey;
static __weak UICollectionView *sg_homeList;
static UIColor *sg_topPickColor;
static NSString *sg_songAuraIdentity;
static NSUInteger sg_songAuraRequest;
static _Thread_local BOOL sg_enlarging;
// The narrowest size kSmallest or more wide the running provider made, at Spotify's width: its cards.
static _Thread_local CGFloat sg_cardWidth;
static NSInteger sg_topIndex = NSIntegerMax;
// The hybrid Home: how each of the first three shelves is drawn (Home.h), by its place among the shelves.
static _Thread_local NSInteger sg_style;
static NSMutableIndexSet *sg_shelves;
static char kStyleKey, kListHeightKey;
static const CGFloat kRowHeight = 60, kRows = 4;
// Where the shortcuts and the top shelf are in the page, to put the shelf first.
static NSIndexPath *sg_shortcutsPath, *sg_topPath;
static NSIndexPath *sg_headingPath;
static __weak UICollectionViewLayout *sg_pageLayout;
static _Thread_local BOOL sg_reordering;
static void stripBase(UIView *cell, NSUInteger depth);

// The layout a wrapped provider belongs to, set once the layout is made.
@interface SGRLayoutBox : NSObject
@property (nonatomic, weak) UICollectionViewCompositionalLayout *layout;
@end
@implementation SGRLayoutBox
@end

// Quick picks: the same cells, four to a column, the next column peeking in from the side.
static NSCollectionLayoutSection *rows(NSCollectionLayoutSection *made, id<NSCollectionLayoutEnvironment> environment,
                                       UICollectionViewCompositionalLayout *layout) {
    if (!made) return made;
    CGFloat width = MAX(240, environment.container.contentSize.width - 70);
    NSCollectionLayoutSize *row = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:width]
                                                                 heightDimension:[NSCollectionLayoutDimension absoluteDimension:kRowHeight]];
    NSCollectionLayoutSize *column = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:width]
                                                                    heightDimension:[NSCollectionLayoutDimension absoluteDimension:kRowHeight * kRows]];
    NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup verticalGroupWithLayoutSize:column
        repeatingSubitem:[NSCollectionLayoutItem itemWithLayoutSize:row] count:(NSInteger)kRows];
    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
    section.interGroupSpacing = 16;
    section.contentInsets = made.contentInsets;
    section.boundarySupplementaryItems = made.boundarySupplementaryItems;
    section.orthogonalScrollingBehavior = made.orthogonalScrollingBehavior;
    if (layout.configuration.scrollDirection != UICollectionViewScrollDirectionHorizontal
        && section.orthogonalScrollingBehavior == UICollectionLayoutSectionOrthogonalScrollingBehaviorNone)
        section.orthogonalScrollingBehavior = UICollectionLayoutSectionOrthogonalScrollingBehaviorContinuous;
    CGFloat height = kRowHeight * kRows + made.contentInsets.top + made.contentInsets.bottom;
    for (NSCollectionLayoutBoundarySupplementaryItem *item in made.boundarySupplementaryItems)
        height += item.layoutSize.heightDimension.dimension;
    objc_setAssociatedObject(layout, &kListHeightKey, @(height), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return section;
}

static UICollectionViewCompositionalLayoutSectionProvider wrapped(UICollectionViewCompositionalLayoutSectionProvider provider, SGRLayoutBox *box) {
    return ^NSCollectionLayoutSection *(NSInteger section, id<NSCollectionLayoutEnvironment> environment) {
        UICollectionViewCompositionalLayout *layout = box.layout;
        if (!layout || !objc_getAssociatedObject(layout, &kLargeKey)) return provider(section, environment);
        NSInteger style = [objc_getAssociatedObject(layout, &kStyleKey) integerValue];
        if (style == SGRShelfRows) return rows(provider(section, environment), environment, layout);
        BOOL was = sg_enlarging;
        CGFloat wasWidth = sg_cardWidth;
        NSInteger wasStyle = sg_style;
        sg_enlarging = YES;
        sg_cardWidth = 0;
        sg_style = style;
        NSCollectionLayoutSection *made = provider(section, environment);
        if (sg_cardWidth > 0) objc_setAssociatedObject(layout, &kWidthKey, @(sg_cardWidth), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        sg_enlarging = was;
        sg_cardWidth = wasWidth;
        sg_style = wasStyle;
        return made;
    };
}

static UICollectionViewCompositionalLayout *boxed(UICollectionViewCompositionalLayout *made, SGRLayoutBox *box) {
    box.layout = made;
    if (made) objc_setAssociatedObject(made, &kWrappedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return made;
}

%hook UICollectionViewCompositionalLayout
- (instancetype)initWithSectionProvider:(UICollectionViewCompositionalLayoutSectionProvider)provider
                          configuration:(UICollectionViewCompositionalLayoutConfiguration *)configuration {
    if (!provider || !SGFlag(SGRKeyHomeTopPicks, YES)) return %orig;
    SGRLayoutBox *box = [SGRLayoutBox new];
    return boxed(%orig(wrapped(provider, box), configuration), box);
}
- (instancetype)initWithSectionProvider:(UICollectionViewCompositionalLayoutSectionProvider)provider {
    if (!provider || !SGFlag(SGRKeyHomeTopPicks, YES)) return %orig;
    SGRLayoutBox *box = [SGRLayoutBox new];
    return boxed(%orig(wrapped(provider, box)), box);
}
%end

// A card's drawn width and height, from Spotify's: a 9:16 poster, or a large square mix.
static CGSize drawnCard(CGFloat width, NSInteger style) {
    if (style == SGRShelfPosters) {
        CGFloat wide = round(width * kScale);
        return CGSizeMake(wide, round(wide * 16.0 / 9.0));
    }
    CGFloat wide = round(width * 1.4);
    return CGSizeMake(wide, wide + kTextHeight + 12);
}

static CGFloat growth(CGFloat width, NSInteger style) {
    return drawnCard(width, style).height - width - kTextHeight;
}

%hook NSCollectionLayoutSize
+ (instancetype)sizeWithWidthDimension:(NSCollectionLayoutDimension *)width heightDimension:(NSCollectionLayoutDimension *)height {
    if (!sg_enlarging || sg_style == SGRShelfPlain || !width.isAbsolute || width.dimension < kSmallest) return %orig;
    // The cards come first, then the row that holds them all (1634 by 195 on the phone): the row is as many cards
    // wide, so it widens by kScale too, but grows in height only as much as a card does.
    sg_cardWidth = sg_cardWidth > 0 ? MIN(sg_cardWidth, width.dimension) : width.dimension;
    if (!sg_enlarging || !(height.isAbsolute || height.isEstimated)) return %orig;
    CGSize drawn = drawnCard(sg_cardWidth, sg_style);
    CGFloat tall = drawn.height;
    NSCollectionLayoutDimension *wider = [NSCollectionLayoutDimension absoluteDimension:round(width.dimension * drawn.width / sg_cardWidth)];
    NSCollectionLayoutDimension *taller = height.isAbsolute ? [NSCollectionLayoutDimension absoluteDimension:tall]
                                                            : [NSCollectionLayoutDimension estimatedDimension:tall];
    return %orig(wider, taller);
}
%end


// Quick picks first, then the mixes and the posters, and the shortcuts under those.
static const BOOL kShelfFirst = YES;

// The page's layout, with the top shelf (and the heading just above it) laid out before the shortcuts: the two
// blocks trade places, so the page is as tall as it was. Only frames change; the cells are Spotify's.
static NSArray<NSIndexPath *> *pathsBetween(UICollectionView *list, NSIndexPath *from, NSIndexPath *to) {
    NSMutableArray *paths = [NSMutableArray array];
    for (NSInteger sec = from.section; sec <= to.section; sec++) {
        NSInteger count = [list numberOfItemsInSection:sec];
        for (NSInteger item = (sec == from.section ? from.item : 0); item < count; item++) {
            NSIndexPath *path = [NSIndexPath indexPathForItem:item inSection:sec];
            if ([path compare:to] == NSOrderedDescending) return paths;
            [paths addObject:path];
        }
    }
    return paths;
}

static NSDictionary<NSIndexPath *, NSValue *> *swappedFrames(UICollectionViewLayout *layout) {
    if (!kShelfFirst || !SGRHomeGlassStyle() || !SGFlag(SGRKeyHomeTopPicks, YES)) return nil;
    UICollectionView *list = layout.collectionView;
    if (!list || !sg_shortcutsPath || !sg_topPath || [sg_shortcutsPath compare:sg_topPath] != NSOrderedAscending) return nil;
    if (sg_pageLayout != layout) return nil;
    NSArray<NSIndexPath *> *upToTop = pathsBetween(list, sg_shortcutsPath, sg_topPath);
    if (upToTop.count < 2) return nil;
    sg_reordering = YES;
    // A short cell right before the top shelf is its heading; the two shelves after it then have one each too.
    BOOL headed = upToTop.count > 2
        && [layout layoutAttributesForItemAtIndexPath:upToTop[upToTop.count - 2]].frame.size.height < 80;
    NSUInteger wanted = upToTop.count + (headed ? 4 : 2);
    NSMutableArray<UICollectionViewLayoutAttributes *> *items = [NSMutableArray array];
    for (NSInteger sec = sg_shortcutsPath.section; sec < list.numberOfSections && items.count < wanted; sec++) {
        for (NSInteger item = sec == sg_shortcutsPath.section ? sg_shortcutsPath.item : 0;
             item < [list numberOfItemsInSection:sec] && items.count < wanted; item++) {
            UICollectionViewLayoutAttributes *a = [layout layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:item inSection:sec]];
            if (!a) { sg_reordering = NO; return nil; }
            [items addObject:a];
        }
    }
    sg_reordering = NO;
    NSUInteger first = upToTop.count - (headed ? 2 : 1);
    if (items.count < upToTop.count || first == 0) return nil;
    NSMutableArray<UICollectionViewLayoutAttributes *> *order = [NSMutableArray array];
    [order addObjectsFromArray:[items subarrayWithRange:NSMakeRange(first, items.count - first)]];
    [order addObjectsFromArray:[items subarrayWithRange:NSMakeRange(1, first - 1)]];
    [order addObject:items.firstObject];
    sg_headingPath = nil;
    CGFloat gap = MAX(0, CGRectGetMinY(items[1].frame) - CGRectGetMaxY(items.firstObject.frame));
    CGFloat y = CGRectGetMinY(items.firstObject.frame);
    NSMutableDictionary *frames = [NSMutableDictionary dictionary];
    for (UICollectionViewLayoutAttributes *a in order) {
        CGRect frame = a.frame;
        frame.origin.y = y;
        frames[a.indexPath] = [NSValue valueWithCGRect:frame];
        y += frame.size.height + gap;
    }
    return frames;
}

%hook UICollectionViewCompositionalLayout
- (NSArray<UICollectionViewLayoutAttributes *> *)layoutAttributesForElementsInRect:(CGRect)rect {
    if (sg_reordering || !SGFlag(SGRKeyHomeTopPicks, YES) || sg_pageLayout != (UICollectionViewLayout *)self) return %orig;
    NSDictionary *frames = swappedFrames((UICollectionViewLayout *)self);
    if (!frames) return %orig;

    sg_reordering = YES;
    NSArray *visible = %orig(rect);
    sg_reordering = NO;
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:visible.count + frames.count];
    NSMutableSet<NSIndexPath *> *included = [NSMutableSet setWithCapacity:visible.count];
    for (UICollectionViewLayoutAttributes *item in visible) {
        UICollectionViewLayoutAttributes *a = item;
        NSValue *moved = a.representedElementCategory == UICollectionElementCategoryCell ? frames[a.indexPath] : nil;
        if (moved) {
            [included addObject:a.indexPath];
            a = [item copy];
            a.frame = moved.CGRectValue;
            if ([a.indexPath isEqual:sg_headingPath]) { a.hidden = YES; a.alpha = 0; }
            if (CGRectIntersectsRect(a.frame, rect)) [out addObject:a];
        } else {
            [out addObject:a];
        }
    }

    // Add only moved cells that entered the requested rect; avoid enumerating the entire Home feed.
    for (NSIndexPath *path in frames) {
        NSValue *frameValue = [frames objectForKey:path];
        if ([included containsObject:path] || !CGRectIntersectsRect(frameValue.CGRectValue, rect)) continue;
        sg_reordering = YES;
        UICollectionViewLayoutAttributes *item = [self layoutAttributesForItemAtIndexPath:path];
        sg_reordering = NO;
        if (!item) continue;
        [included addObject:path];
        UICollectionViewLayoutAttributes *a = [item copy];
        a.frame = frameValue.CGRectValue;
        if ([path isEqual:sg_headingPath]) { a.hidden = YES; a.alpha = 0; }
        [out addObject:a];
    }
    return out;
}

- (UICollectionViewLayoutAttributes *)layoutAttributesForItemAtIndexPath:(NSIndexPath *)path {
    UICollectionViewLayoutAttributes *a = %orig;
    if (sg_reordering || !SGFlag(SGRKeyHomeTopPicks, YES) || sg_pageLayout != (UICollectionViewLayout *)self || !a) return a;
    NSValue *moved = swappedFrames((UICollectionViewLayout *)self)[path];
    if (!moved) return a;
    a = [a copy];
    a.frame = moved.CGRectValue;
    if ([path isEqual:sg_headingPath]) { a.hidden = YES; a.alpha = 0; }
    return a;
}
%end

%hook _TtC12Element_List18CollectionViewCell
- (void)layoutSubviews {
    %orig;
    UICollectionViewCell *cell = (UICollectionViewCell *)self;
    UICollectionView *page = sg_pageLayout.collectionView;
    if (page && cell.superview == page && objc_getAssociatedObject(page, &kAuraKey)) stripBase(cell, 8);
}

- (UICollectionViewLayoutAttributes *)preferredLayoutAttributesFittingAttributes:(UICollectionViewLayoutAttributes *)attributes {
    UICollectionViewLayoutAttributes *result = %orig;
    static Class shelf;
    if (!shelf) shelf = NSClassFromString(@"_TtC16Home_CarouselKit29TouchCancellingCollectionView");
    UIView *content = ((UICollectionViewCell *)self).contentView.subviews.firstObject;
    // Home's sections only, as HomeSections.x tells them: a shelf on another page is not Home's top.
    if (![NSStringFromClass(object_getClass(content)) containsString:@"Home_EvoPageImpl13HomeStructure"]) return result;
    UIView *root = content.subviews.firstObject;
    UICollectionView *pageList = nil;
    for (UIView *v = ((UIView *)self).superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class]) { pageList = (UICollectionView *)v; break; }
    }
    if (pageList && pageList.collectionViewLayout != sg_pageLayout) {
        sg_pageLayout = pageList.collectionViewLayout;
        sg_shortcutsPath = sg_topPath = nil;
        sg_headingPath = nil;
        sg_topIndex = NSIntegerMax;
        [sg_shelves removeAllIndexes];
    }
    if (!SGFlag(SGRKeyHomeTopPicks, YES) || SGROwnDesign()) return result;
    if (root && ![root isKindOfClass:shelf ?: NSObject.class] && [root isKindOfClass:UICollectionView.class]) {
        UIView *first = ((UICollectionView *)root).visibleCells.firstObject;
        if ([NSStringFromClass(object_getClass(first.subviews.firstObject)) containsString:@"Home_AnchorsAndShortcutsKit"]
            && ![attributes.indexPath isEqual:sg_shortcutsPath]) {
            sg_shortcutsPath = attributes.indexPath;
            [sg_pageLayout invalidateLayout];
        }
    }
    NSInteger index = attributes.indexPath.section * 10000 + attributes.indexPath.item;
    if (!shelf || ![root isKindOfClass:shelf] || result.size.height <= kHeading) {
        // The top's place holds something else now (the feed came again): the next shelf measured takes it.
        if (index == sg_topIndex) sg_topIndex = NSIntegerMax;
        [sg_shelves removeIndex:(NSUInteger)index];
        return result;
    }
    UICollectionViewLayout *layout = ((UICollectionView *)root).collectionViewLayout;
    if (index < sg_topIndex) sg_topIndex = index;
    if (index == sg_topIndex && ![attributes.indexPath isEqual:sg_topPath]) {
        sg_topPath = attributes.indexPath;
        [sg_pageLayout invalidateLayout];
    }
    if (!sg_shelves) sg_shelves = [NSMutableIndexSet new];
    [sg_shelves addIndex:(NSUInteger)index];
    NSUInteger rank = [sg_shelves countOfIndexesInRange:NSMakeRange(0, (NSUInteger)index)];
    NSInteger style = rank == 0 ? SGRShelfRows : rank == 1 ? SGRShelfMixes : rank == 2 ? SGRShelfPosters : SGRShelfPlain;
    BOOL large = style != SGRShelfPlain;
    BOOL was = objc_getAssociatedObject(layout, &kLargeKey) != nil;
    // The shelf's height as Spotify sizes it, from a measuring before it was restyled.
    if (!was) objc_setAssociatedObject(layout, &kNaturalKey, @(result.size.height), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (style != [objc_getAssociatedObject(layout, &kStyleKey) integerValue]) {
        objc_setAssociatedObject(layout, &kStyleKey, @(style), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(layout, &kLargeKey, large ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [layout invalidateLayout];
        for (UICollectionViewCell *cell in ((UICollectionView *)root).visibleCells)
            SGForEachView(cell, ^(UIView *v) { [v setNeedsLayout]; });
    }
    NSNumber *natural = objc_getAssociatedObject(layout, &kNaturalKey);
    // Spotify's height for the shelf: its first measuring can be an estimate (244 for 235), so a lower one replaces
    // it. Measured with its cards drawn large it comes out taller, and is not taken: grown again, it would grow on
    // every pass.
    if (large && natural && result.size.height < natural.doubleValue) {
        natural = @(result.size.height);
        objc_setAssociatedObject(layout, &kNaturalKey, natural, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSNumber *card = objc_getAssociatedObject(layout, &kWidthKey);
    // Never shorter than what the shelf lays out: Spotify's height can be taken before its tallest card sized
    // itself (a title on 4 lines), and the shelf then scrolls inside its cell. The shelf's height comes from its
    // cards, not from the cell, so taking it does not feed back.
    NSNumber *listed = objc_getAssociatedObject(layout, &kListHeightKey);
    if (style == SGRShelfRows) result.size = CGSizeMake(result.size.width, listed ? listed.doubleValue : kRowHeight * kRows + kHeading);
    else if (natural && large && card) result.size = CGSizeMake(result.size.width, MAX(natural.doubleValue + growth(card.doubleValue, style),
                                                                                  ceil(layout.collectionViewContentSize.height)));
    else if (natural && was) result.size = CGSizeMake(result.size.width, natural.doubleValue);
    return result;
}
%end


NSInteger SGRHomeShelfStyle(UIView *view) {
    static Class shelf;
    if (!shelf) shelf = NSClassFromString(@"_TtC16Home_CarouselKit29TouchCancellingCollectionView");
    for (UIView *v = view.superview; v; v = v.superview) {
        if (shelf && [v isKindOfClass:shelf]) return [objc_getAssociatedObject(((UICollectionView *)v).collectionViewLayout, &kStyleKey) integerValue];
    }
    return SGRShelfPlain;
}

SGModRow *SGRHomeTopPicksRow(void) {
    return SGWithSymbol(SGSwitchRow(@"Top picks", @"Quick picks, large mixes and posters", SGRKeyHomeTopPicks), @"rectangle.stack");
}

static NSInteger gradientMode(void) {
    NSInteger mode = SGInt(SGRKeyHomeGradientMode, kGradientDefault);
    return mode >= kGradientDefault && mode <= kGradientSong ? mode : kGradientDefault;
}

static UIColor *gradientColorFromRGB(NSInteger rgb) {
    if (rgb < 0 || rgb > 0xFFFFFF) return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1];
}

static NSInteger rgbFromColor(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return -1;
    return ((NSInteger)lround(MIN(1, MAX(0, r)) * 255) << 16)
         | ((NSInteger)lround(MIN(1, MAX(0, g)) * 255) << 8)
         | (NSInteger)lround(MIN(1, MAX(0, b)) * 255);
}

static UIColor *liftAuraColor(UIColor *color) {
    CGFloat h, saturation, brightness, alpha;
    if (![color getHue:&h saturation:&saturation brightness:&brightness alpha:&alpha]) return color;
    // On a light background a soft pastel, which black text reads over.
    if (SGRLightBackground()) return [UIColor colorWithHue:h saturation:MIN(0.22, saturation * 0.3) brightness:0.97 alpha:1];
    return [UIColor colorWithHue:h saturation:MIN(1, saturation * 1.1)
                      brightness:MIN(0.6, MAX(brightness, 0.1) * 1.9) alpha:1];
}

static void paintAura(UICollectionView *list, UIColor *color);

static void refreshSongAura(void) {
    if (gradientMode() != kGradientSong) return;
    NSString *trackURI = nil, *identity = nil;
    UIImage *image = SGRNowPlayingArtwork(&trackURI, &identity);
    if (!image) {
        sg_songAuraIdentity = nil;
        if (sg_homeList && sg_topPickColor) paintAura(sg_homeList, sg_topPickColor);
        return;
    }
    NSString *key = identity.length ? identity : [NSString stringWithFormat:@"%@:%p", trackURI, image];
    if ([key isEqualToString:sg_songAuraIdentity]) return;
    sg_songAuraIdentity = [key copy];
    NSUInteger request = ++sg_songAuraRequest;
    __weak UICollectionView *weakList = sg_homeList;
    [SGRPalette paletteForImage:image request:(SGRPaletteRequest){0} completion:^(SGRPalette *palette) {
        UICollectionView *list = weakList;
        if (!list || request != sg_songAuraRequest || gradientMode() != kGradientSong || !palette) return;
        paintAura(list, liftAuraColor(palette.fieldColor));
    }];
}

void SGRHomeGradientRefresh(void) {
    sg_songAuraIdentity = nil;
    sg_songAuraRequest++;
    NSInteger mode = gradientMode();
    if (!sg_homeList) return;
    if (mode == kGradientCustom) {
        UIColor *custom = gradientColorFromRGB(SGInt(SGRKeyHomeGradientColor, -1));
        if (custom) paintAura(sg_homeList, custom);
        else if (sg_topPickColor) paintAura(sg_homeList, sg_topPickColor);
    } else if (mode == kGradientSong) {
        refreshSongAura();
    } else if (sg_topPickColor) {
        paintAura(sg_homeList, sg_topPickColor);
    }
}

@interface SGRHomeGradientPicker : NSObject <UIColorPickerViewControllerDelegate>
@end

@implementation SGRHomeGradientPicker
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    NSInteger rgb = rgbFromColor(picker.selectedColor);
    if (rgb < 0) return;
    SGSetInt(SGRKeyHomeGradientColor, rgb);
    SGSetInt(SGRKeyHomeGradientMode, kGradientCustom);
    SGRHomeGradientRefresh();
    [NSNotificationCenter.defaultCenter postNotificationName:kGradientSettingsDidChange object:nil];
}
@end

static void pickGradientColor(void) {
    static SGRHomeGradientPicker *delegate;
    if (!delegate) delegate = [SGRHomeGradientPicker new];
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.supportsAlpha = NO;
    UIColor *stored = gradientColorFromRGB(SGInt(SGRKeyHomeGradientColor, -1));
    picker.selectedColor = stored ?: SGRAccent();
    picker.delegate = delegate;
    [SGTopController() presentViewController:picker animated:YES completion:nil];
}

NSArray<SGModRow *> *SGRHomeGradientRows(void) {
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"Top pick", @"Custom colour", @"Follow song"];
    });
    SGModRow *mode = SGMenuRow(@"Top gradient", names, ^NSString *{
        NSInteger value = gradientMode();
        return names[(NSUInteger)value];
    }, ^(NSInteger index) {
        SGSetInt(SGRKeyHomeGradientMode, index);
        SGRHomeGradientRefresh();
        [NSNotificationCenter.defaultCenter postNotificationName:kGradientSettingsDidChange object:nil];
    });
    mode.visible = ^BOOL { return SGRHomeGlassStyle(); };
    mode.refreshOn = kGradientSettingsDidChange;
    SGModRow *color = SGStatActionRow(@"Custom gradient colour", nil, ^NSString *{
        UIColor *stored = gradientColorFromRGB(SGInt(SGRKeyHomeGradientColor, -1));
        if (!stored) return @"Choose colour";
        NSInteger rgb = rgbFromColor(stored);
        return [NSString stringWithFormat:@"#%06lX", (long)rgb];
    }, ^{ pickGradientColor(); });
    color.visible = ^BOOL { return SGRHomeGlassStyle() && gradientMode() == kGradientCustom; };
    color.refreshOn = kGradientSettingsDidChange;
    return @[mode, color];
}

// The cards style themselves as they lay out, which can be before the shelf is large: ask each once more.
static void pokeCards(UICollectionView *shelf) {
    static char kPokedKey;
    NSHashTable *poked = objc_getAssociatedObject(shelf, &kPokedKey);
    if (!poked) {
        poked = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(shelf, &kPokedKey, poked, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UICollectionViewCell *cell in shelf.visibleCells) {
        if ([poked containsObject:cell]) continue;
        [poked addObject:cell];
        void (^poke)(void) = ^{
            SGForEachView(cell, ^(UIView *v) {
                if ([v.accessibilityIdentifier isEqualToString:@"Components.UI.HomeCard"]) [v setNeedsLayout];
            });
        };
        poke();
        __weak UICollectionViewCell *weak = cell;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (weak) poke(); });
    }
}

// The page's gradient: behind the list, in the colour of the cover at the shelf's leading edge, so it changes as the
// large shelf is scrolled. Cells lose their base-surface backgrounds so it shows through.
static UICollectionView *pageListOf(UIView *shelf) {
    for (UIView *v = shelf.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class] && v != shelf) return (UICollectionView *)v;
    }
    return nil;
}

static BOOL isHomeShelf(UICollectionView *shelf) {
    for (UIView *view = shelf; view; view = view.superview) {
        if ([NSStringFromClass(object_getClass(view)) containsString:@"Home_EvoPageImpl13HomeStructure"]) return YES;
    }
    return NO;
}

static UIImage *coverOf(UIView *card) {
    UIView *holder = SGRFindByIdentifier(card, @"Encore.ImageView", &kAuraImageKey);
    for (UIView *sub in holder.subviews) {
        if ([sub isKindOfClass:UIImageView.class] && ((UIImageView *)sub).image) return ((UIImageView *)sub).image;
    }
    return nil;
}

// Cells made or reused after the gradient came carry Spotify's black again: cleared as they lay out.
static void stripBase(UIView *cell, NSUInteger depth) {
    // On a light background the cells' black has become white, which would hide the gradient just the same.
    CGColorRef fill = cell.layer.backgroundColor;
    BOOL white = NO;
    if (SGRLightBackground() && fill && CGColorGetAlpha(fill) > 0.98) {
        const CGFloat *c = CGColorGetComponents(fill);
        size_t n = CGColorGetNumberOfComponents(fill);
        white = n == 2 ? c[0] > 0.93 : n >= 4 && c[0] > 0.93 && c[1] > 0.93 && c[2] > 0.93;
    }
    // Only wide plates: a small white button or pill keeps its fill.
    BOOL plate = cell.bounds.size.width > 300 && (white || SGRIsChosenBackground(fill));
    if (plate || SGIsBaseSurface(fill)) cell.layer.backgroundColor = NULL;
    if (depth == 0) return;
    for (UIView *sub in cell.subviews) stripBase(sub, depth - 1);
}

static void paintAura(UICollectionView *list, UIColor *color) {
    CAGradientLayer *gradient = objc_getAssociatedObject(list, &kAuraKey);
    if (!gradient) {
        gradient = [CAGradientLayer layer];
        gradient.zPosition = -1;
        gradient.locations = @[@0, @0.35, @1];
        objc_setAssociatedObject(list, &kAuraKey, gradient, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [list.layer insertSublayer:gradient atIndex:0];
        for (UIView *cell in list.subviews) {
            SGForEachView(cell, ^(UIView *v) {
                if (SGIsBaseSurface(v.layer.backgroundColor)) v.layer.backgroundColor = NULL;
            });
        }
    }
    CGFloat over = 600, span = 620;
    CGRect frame = CGRectMake(0, -over - list.adjustedContentInset.top, list.bounds.size.width, over + span);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!CGRectEqualToRect(gradient.frame, frame)) gradient.frame = frame;
    [CATransaction commit];
    NSArray *to = @[(id)color.CGColor, (id)color.CGColor, (id)[color colorWithAlphaComponent:0].CGColor];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"colors"];
    fade.fromValue = gradient.presentationLayer.colors ?: gradient.colors;
    fade.toValue = to;
    fade.duration = SGRCrossfade;
    [gradient addAnimation:fade forKey:@"colors"];
    gradient.colors = to;
}

static void followAlbum(UICollectionView *shelf) {
    if (!isHomeShelf(shelf)) return;
    if (SGFlag(SGRKeyHomeTopPicks, YES)) pokeCards(shelf);
    if (!SGRHomeGlassStyle()) return;
    UICollectionView *list = pageListOf(shelf);
    if (!list) return;
    sg_homeList = list;
    if (gradientMode() == kGradientCustom) {
        SGRHomeGradientRefresh();
        return;
    }
    UIView *lead = nil;
    CGFloat best = CGFLOAT_MAX, edge = shelf.contentOffset.x + SGRSideMargin;
    for (UICollectionViewCell *cell in shelf.visibleCells) {
        CGFloat d = fabs(CGRectGetMinX(cell.frame) - edge);
        if (d < best) { best = d; lead = cell; }
    }
    UIImage *image = lead ? coverOf(lead) : nil;
    if (!image) {
        // The covers arrive after the first layout: look again until one has.
        NSNumber *tries = objc_getAssociatedObject(shelf, &kAuraTriesKey);
        if (tries.integerValue < 20) {
            objc_setAssociatedObject(shelf, &kAuraTriesKey, @(tries.integerValue + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UICollectionView *again = shelf;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [again setNeedsLayout];
            });
        }
        return;
    }
    if (objc_getAssociatedObject(shelf, &kAuraShownKey) == image) return;
    objc_setAssociatedObject(shelf, &kAuraShownKey, image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UICollectionView *weakShelf = shelf;
    SGRPaletteRequest request = {0};
    [SGRPalette paletteForImage:image request:request completion:^(SGRPalette *palette) {
        UICollectionView *s = weakShelf;
        if (!s || !palette || objc_getAssociatedObject(s, &kAuraShownKey) != image) return;
        UICollectionView *page = pageListOf(s);
        sg_topPickColor = liftAuraColor(palette.fieldColor);
        NSInteger mode = gradientMode();
        if (page && mode == kGradientDefault) paintAura(page, sg_topPickColor);
        else if (mode == kGradientSong) refreshSongAura();
    }];
}

// The large shelf's cards sized themselves after its cell was measured and no longer fit: measure the cell again.
%hook _TtC16Home_CarouselKit29TouchCancellingCollectionView
- (void)layoutSubviews {
    %orig;
    if (SGRHomeGlassStyle() || objc_getAssociatedObject(((UICollectionView *)self).collectionViewLayout, &kLargeKey))
        followAlbum((UICollectionView *)self);
}

- (void)setContentSize:(CGSize)size {
    %orig;
    UICollectionView *shelf = (UICollectionView *)self;
    UICollectionViewLayout *layout = shelf.collectionViewLayout;
    if (!objc_getAssociatedObject(layout, &kLargeKey) || size.height <= shelf.bounds.size.height + 0.5) return;
    NSNumber *asked = objc_getAssociatedObject(layout, &kAskedKey);
    if (asked && asked.doubleValue == size.height) return;
    objc_setAssociatedObject(layout, &kAskedKey, @(size.height), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *cell = shelf.superview;
    while (cell && ![cell isKindOfClass:UICollectionViewCell.class]) cell = cell.superview;
    dispatch_async(dispatch_get_main_queue(), ^{ [cell invalidateIntrinsicContentSize]; });
}
%end

%ctor {
    if (!SGRedesignedUI() || (!SGRHomeGlassStyle() && !SGFlag(SGRKeyHomeTopPicks, YES))) return;
    [NSNotificationCenter.defaultCenter addObserverForName:SGRNowPlayingArtworkDidChangeNotification object:nil
                                                      queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        if (gradientMode() == kGradientSong) refreshSongAura();
    }];
    %init;
}

BOOL SGRHomeShelfIsLarge(UIView *view) {
    return SGRHomeShelfStyle(view) != SGRShelfPlain;
}
