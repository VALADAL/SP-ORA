// The light background of the redesign (SGRAmoled.x).
#import <UIKit/UIKit.h>

// YES when the chosen background colour is light.
BOOL SGRLightBackground(void);
// YES when a colour is the chosen background colour.
BOOL SGRIsChosenBackground(CGColorRef color);
// The style for glass and blur over the app's pages.
UIUserInterfaceStyle SGRChromeStyle(void);
// Keeps a view's tree dark on a light background (the player), putting back any colour already flipped.
void SGRKeepDark(UIView *view);
// "Diseño nuevo": the owner's changes on top of the redesign, read at launch (SGRAmoled.x).
#define SGRKeyOwnDesign @"spotifyglass.redesign.own"
BOOL SGROwnDesign(void);
