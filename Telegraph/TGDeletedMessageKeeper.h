#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

/*
 * "Keep deleted messages".
 *
 * When enabled, message deletions that arrive from the server are not applied
 * to the local database, so messages another party removed stay visible in the
 * chat. Deletions the user performs locally are unaffected: those go through
 * the interactive delete paths, which this option deliberately does not touch.
 *
 * The switch lives in Settings > Chat Settings and is stored in NSUserDefaults
 * under TGKeepDeletedMessages.
 */

#define TGKeepDeletedMessagesKey @"TGKeepDeletedMessages"

/* Posted on the main thread when messages have been marked as deleted. */
extern NSString *const TGDeletedMessagesUpdatedNotification;

@interface TGDeletedMessageKeeper : NSObject

/* Enabled state; defaults to false, matching stock Telegram behaviour. */
+ (bool)enabled;
+ (void)setEnabled:(bool)enabled;

/*
 * Returns the message ids that should actually be removed. With the option on
 * this is always an empty collection, so callers can keep their existing flow
 * (pts bookkeeping, unread counters, dispatches) unchanged.
 *
 * The suppressed ids are remembered, so the messages that survived a remote
 * deletion can be told apart from ordinary ones - see -isMessageDeleted:.
 */
+ (NSArray *)filterRemoteDeletedMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId;
+ (NSDictionary *)filterRemoteDeletedMessageIdsByPeerId:(NSDictionary *)messageIdsByPeerId;

/* Kept for call sites that have no peer id at hand. */
+ (NSArray *)filterRemoteDeletedMessageIds:(NSArray *)messageIds;

/*
 * True when the message was deleted remotely but kept locally by this option.
 * The conversation renders those semi-transparent, so a message that no longer
 * exists for the other party is visibly marked as such.
 *
 * Reads an in-memory index, so it is cheap enough to call while laying out
 * cells. `peerId` may be 0 when the caller does not know it.
 */
+ (bool)isMessageDeleted:(int32_t)messageId peerId:(int64_t)peerId;

/* Alpha applied to a kept-deleted message. */
+ (CGFloat)deletedMessageAlpha;

@end
