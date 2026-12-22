#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "SGRAccent.h"
#import "SGRCustom.h"
#import "SGRLight.h"
#import "Redesigned/Home/Home.h"
#import "Redesigned/Navbar/Navbar.h"

void SGRPickBackground(void);   // SGRAmoled.x

static void chooseAccent(void) {
    if (!SGRAccentColor()) {
        SGRPickAccent();
        return;
    }
    UIViewController *top = SGTopController();
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Accent colour" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Pick a colour" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { SGRPickAccent(); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Spotify's green" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { SGSetInt(SGRKeyAccent, -1); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = top.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 0, 0);
    sheet.popoverPresentationController.permittedArrowDirections = 0;
    [top presentViewController:sheet animated:YES completion:nil];
}

// The redesign's rows of the Appearance card (App/Pages.m). AMOLED has no row: the redesign is always black.
NSArray<SGModRow *> *SGRAppearanceRows(void) {
    SGModRow *profile = SGSwitchRow(@"Show profile photo", @"Show the profile photo at the top right",
                                    SGRKeyNavbarProfilePhoto);
    profile.changed = ^(BOOL on) { SGRHomeProfilePhotoPreferenceChanged(); };
    SGModRow *gradient = SGSwitchRow(@"Bottom navbar gradient", @"Show the black fade behind the bottom of the glass tab bar",
                                     SGRKeyNavbarBottomGradient);
    gradient.changed = ^(BOOL on) { SGRSetTabBarGradientVisible(on); };
    SGModRow *custom = SGPageRow(@"Customize", ^UIViewController *{
        return [[SGModPage alloc] initWithTitle:@"Customize" intro:SGRestartNote sections:@[SGSection(nil, @[
            SGSwitchRow(@"Hide Transition pills", nil, SGRKeyTransition),
            SGSwitchRow(@"Hide track numbers on artists", nil, SGRKeyNumbers),
            SGSwitchRow(@"Hide saved checkmarks on artists", nil, SGRKeySaved),
            SGSwitchRow(@"Hide “You liked” on artists", nil, SGRKeyLiked),
            SGSwitchRow(@"Concerts card", nil, SGRKeyConcerts),
            SGSwitchRow(@"Round Play on artists", nil, SGRKeyRoundPlay),
            SGSwitchRow(@"Mini player as wide as the tab bar", nil, SGRKeyMiniWidth),
            SGSwitchRow(@"Lines between songs", nil, SGRKeyLines),
            SGOptionRow(@"Circular song artwork", nil, SGRKeyCircleArt),
            SGOptionRow(@"Square song artwork", nil, SGRKeySharpArt),
            SGOptionRow(@"Hide “Add songs”", nil, SGRKeyAddSongs),
            SGOptionRow(@"Hide monthly listeners", nil, SGRKeyListeners),
            SGOptionRow(@"Squarer mini player", nil, SGRKeySquareMini),
        ])] footer:nil];
    });
    // Every tab but the first, which is the left button's.
    NSArray<NSString *> *tabs = [NSUserDefaults.standardUserDefaults stringArrayForKey:SGRKeyNavbarLabels];
    tabs = tabs.count > 1 ? [tabs subarrayWithRange:NSMakeRange(1, tabs.count - 1)] : @[@"Search", @"Your Library", @"Create"];
    NSArray<NSString *> *choices = [@[@"El último"] arrayByAddingObjectsFromArray:tabs];
    SGModRow *right = SGMenuRow(@"Botón derecho del menú", choices, ^NSString *{
        return [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyNavbarRightTab] ?: @"El último";
    }, ^(NSInteger index) {
        if (index == 0) [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyNavbarRightTab];
        else [NSUserDefaults.standardUserDefaults setObject:choices[(NSUInteger)index] forKey:SGRKeyNavbarRightTab];
        SGRRefreshTabBar();
    });
    return @[
        SGWithSymbol(SGOptionRow(@"Menú compacto", @"Dos botones y el mini player. Mantén uno para ver las demás. Reinicia la app", SGRKeyNavbarCompact), @"circle.grid.2x1"),
        SGWithSymbol(right, @"plus.circle"),
        SGWithSymbol(SGSwitchRow(@"Diseño nuevo", @"Home y mini player propios. Reinicia la app", SGRKeyOwnDesign), @"sparkles"),
        SGWithSymbol(custom, @"slider.horizontal.3"),
        profile,
        gradient,
        SGWithSymbol(SGStatActionRow(@"Accent colour", nil, ^NSString *{ return SGRAccentLabel(); }, ^{ chooseAccent(); }), @"paintpalette"),
        SGWithSymbol(SGStatActionRow(@"Background colour", @"Restart the app to apply", ^NSString *{
            NSInteger rgb = SGInt(@"spotifyglass.redesign.background", -1);
            return rgb < 0 ? @"Black" : [NSString stringWithFormat:@"#%06lX", (long)rgb];
        }, ^{ SGRPickBackground(); }), @"paintbrush"),
    ];
}
