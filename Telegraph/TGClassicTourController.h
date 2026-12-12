#import <UIKit/UIKit.h>

/*
 * iOS 6 styled intro tour.
 *
 * Reproduces the original Telegram 1.x/iOS 6 tour layout: a full screen
 * photographic background per page, a translucent rounded content panel with
 * the page artwork, headline and description, classic page dots and a glossy
 * "Start Messaging" button.
 *
 * All artwork is taken from Resources/Tour.bundle.
 */
@interface TGClassicTourController : UIViewController <UIScrollViewDelegate>

/*
 * Returns true when the classic tour should be used instead of the OpenGL
 * based modern intro (classic iOS 6 skin enabled, or running on iOS 6).
 */
+ (bool)isAvailable;

/*
 * Glossy iOS 6 button artwork used by the tour's "Start Messaging" button.
 * Exposed so the login screen can reuse the exact same look for its
 * "Continue with QR" button instead of duplicating the gradient code.
 */
+ (UIImage *)glossyButtonImageHighlighted:(bool)highlighted;

- (void)updateLocalization;

@end
