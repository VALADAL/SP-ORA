#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRCustom.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Playlist.h"

// Under the text rather than the whole row, as the Music app draws it; the trailing end clears the page margin.
static const CGFloat kHairline = 0.5, kHairlineGap = 12;

static char kRowKey, kArtKey, kSubtitleKey, kLineKey, kToolbarKey;

static UIView *identified(UIView *root, NSString *identifier, const void *cacheKey) {
    return SGRFindByIdentifier(root, identifier, cacheKey);
}

static void clearSurface(UIView *view) {
    UIColor *color = view.backgroundColor;
    if (color && SGIsBaseSurface(color.CGColor)) view.backgroundColor = UIColor.clearColor;
}

static void applyHairline(UIView *row, CGFloat leading) {
    CALayer *line = objc_getAssociatedObject(row, &kLineKey);
    if (!line) {
        line = [CALayer layer];
        line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        line.zPosition = 1;
        objc_setAssociatedObject(row, &kLineKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (line.superlayer != row.layer) [row.layer addSublayer:line];
    CGRect bounds = row.bounds;
    CGRect frame = CGRectMake(leading, bounds.size.height - kHairline,
                              MAX(0, bounds.size.width - leading - SGRSideMargin), kHairline);
    if (CGRectEqualToRect(line.frame, frame)) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    line.frame = frame;
    [CATransaction commit];
}

// The mix editor's "Transition" pill between tracks.
static UIView *transitionPill(UIView *cell) {
    __block UIView *pill = nil;
    if (!SGEnabled(SGRKeyTransition)) return nil;
    SGForEachView(cell, ^(UIView *v) {
        if (pill || ![v isKindOfClass:UILabel.class]) return;
        NSString *text = ((UILabel *)v).text;
        if (![@[@"Transition", @"Transición"] containsObject:text ?: @""]) return;
        pill = v;
        // Up to the capsule around the word, never as far as the row.
        while (pill.superview && pill.superview != cell && pill.superview.bounds.size.height <= 52 &&
               pill.superview.bounds.size.width < cell.bounds.size.width * 0.6) pill = pill.superview;
    });
    return pill;
}

static CGFloat thumbRadius(UIView *art) {
    if (SGHidden(SGRKeyCircleArt)) return art.bounds.size.width / 2;
    return SGHidden(SGRKeySharpArt) ? 0 : SGRRadiusThumb;
}

static BOOL isAddSongs(UIView *cell) {
    __block BOOL found = NO;
    if (!SGHidden(SGRKeyAddSongs)) return NO;
    SGForEachView(cell, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class] && [@[@"Add songs", @"Añadir canciones", @"Agregar canciones"] containsObject:((UILabel *)v).text ?: @""]) found = YES;
    });
    return found;
}

static void applyRow(UIView *cell) {
    transitionPill(cell).hidden = YES;
    clearSurface(cell);
    UIView *row = identified(cell, @"Encore.ListRow", &kRowKey);
    if (!row) return;
    clearSurface(row);

    UIView *page = SGRPlaylistPageOf(cell);
    if (SGRRevealWaitsFor(page, SGRRevealList) && SGRRevealShowsText(row)) SGRRevealMark(page, SGRRevealList);

    CGFloat leading = SGRSideMargin + 48 + kHairlineGap;
    UIView *art = identified(row, @"Encore.ImageView", &kArtKey);
    if (art) {
        if (art.layer.cornerRadius != thumbRadius(art)) {
            art.layer.cornerRadius = thumbRadius(art);
            art.layer.cornerCurve = kCACornerCurveContinuous;
            art.clipsToBounds = YES;
        }
        CGRect frame = [row convertRect:art.bounds fromView:art];
        if (frame.size.width > 0) leading = CGRectGetMaxX(frame) + kHairlineGap;
    }

    UIView *subtitle = identified(row, @"Track.Row.Content.Subtitle", &kSubtitleKey);
    SGForEachView(subtitle, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if (![label.textColor isEqual:SGRSecondary()]) label.textColor = SGRSecondary();
    });

    if (SGEnabled(SGRKeyLines)) applyHairline(row, leading);
}

%hook _TtC35ListUXPlatform_FreeTierPlaylistImpl25ElementCollectionViewCell
- (void)layoutSubviews {
    %orig;
    UIView *cell = (UIView *)self;
    if (!SGRPlaylistHeaderOf(cell)) return;
    SGRClearCellPaint(cell);
    SGRPlaylistTakeCuration(cell);
    applyRow(cell);
}

- (UICollectionViewLayoutAttributes *)preferredLayoutAttributesFittingAttributes:(UICollectionViewLayoutAttributes *)attributes {
    UICollectionViewLayoutAttributes *result = %orig;
    UIView *cell = (UIView *)self;
    BOOL adds = SGRPlaylistHeaderOf(cell) && isAddSongs(cell);
    ((UICollectionViewCell *)self).contentView.hidden = adds;
    if (adds) {
        result.size = CGSizeMake(result.size.width, 0);
        return result;
    }
    if (!SGRFindByIdentifier(cell, SGRPlaylistCurationIdentifier, &kToolbarKey)) {
        UIView *pill = SGRPlaylistHeaderOf(cell) ? transitionPill(cell) : nil;
        if (!pill) return result;
        pill.hidden = YES;
        UIView *row = identified(cell, @"Encore.ListRow", &kRowKey);
        CGRect rowFrame = row ? [cell convertRect:row.bounds fromView:row] : CGRectZero;
        CGRect pillFrame = [cell convertRect:pill.bounds fromView:pill];
        // A pill inside the row only goes invisible; below the row, or alone, its space goes too.
        if (!row) result.size = CGSizeMake(result.size.width, 0);
        else if (CGRectGetMinY(pillFrame) >= CGRectGetMaxY(rowFrame)) result.size = CGSizeMake(result.size.width, CGRectGetMaxY(rowFrame));
        cell.clipsToBounds = YES;
        return result;
    }
    result.size = CGSizeMake(result.size.width, 0);
    ((UIView *)self).clipsToBounds = YES;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"redesign playlist: curation pills asked for a height, answered 0"); });
    return result;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC35ListUXPlatform_FreeTierPlaylistImpl25ElementCollectionViewCell"]);
}
