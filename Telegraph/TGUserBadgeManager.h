#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

/*
 * Custom user badges.
 *
 * A badge is a small image shown next to a user's name in the contact list, in
 * the conversation title and on the user info screen. Badges are granted by the
 * FlowGram badge server (see flowgram-badges-server), so they can be handed out
 * without shipping a new build:
 *
 *   GET <base URL>/badges
 *   { "badges": { "<user id or @username>": { "image": "<absolute URL>",
 *                                            "name": "<label shown on tap>" } } }
 *
 * Both keys are accepted, so a badge can be granted by @username without knowing
 * the numeric id. Usernames are matched case-insensitively and the leading "@"
 * is optional.
 *
 * The index and the images are cached on disk, so badges stay visible offline and
 * lookups never block the UI: they only read the in-memory cache.
 *
 * Deliberately built on NSURLConnection instead of NSURLSession because this
 * client still runs on iOS 6.
 */

/* Posted on the main thread after the badge index or an image has changed. */
extern NSString *const TGUserBadgesUpdatedNotification;

@interface TGUserBadgeManager : NSObject

+ (instancetype)instance;

/*
 * Badge server root, without a trailing slash.
 *
 * Baked into the build rather than stored in NSUserDefaults: badges are part of
 * the client, so the endpoint is not user-configurable and cannot be pointed at
 * an arbitrary host.
 */
+ (NSString *)serverURL;

/*
 * Master switch for showing badges at all, from FlowGram settings. Defaults to
 * true; the built-in owner badge is hidden as well when it is off.
 */
@property (nonatomic) bool badgesEnabled;

/*
 * Cached badge for a user, or nil when the user has none.
 *
 * `username` is optional and may carry a leading "@"; pass it when available so
 * badges granted by username are found too.
 */
- (UIImage *)badgeImageForUserId:(int64_t)userId username:(NSString *)username;

/* Label to show when the badge is tapped; nil when there is none. */
- (NSString *)badgeNameForUserId:(int64_t)userId username:(NSString *)username;

/* Convenience for call sites that only know the numeric id. */
- (UIImage *)badgeImageForUserId:(int64_t)userId;
- (NSString *)badgeNameForUserId:(int64_t)userId;

/*
 * Refreshes the index from the server at most once per refresh interval.
 * Safe to call from the main thread: the network work happens in background.
 */
- (void)refresh;

/* Ignores the throttling interval. */
- (void)refreshForced;

@end
