// How the hybrid Home draws each shelf (HomeTopPicks.x sizes it, HomeCards.x draws its cards).
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SGRShelf) { SGRShelfPlain, SGRShelfRows, SGRShelfMixes, SGRShelfPosters };

NSInteger SGRHomeShelfStyle(UIView *view);
