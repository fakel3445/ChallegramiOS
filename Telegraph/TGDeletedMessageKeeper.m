#import "TGDeletedMessageKeeper.h"

#import <libkern/OSAtomic.h>

/* PRId32 / PRId64, used to build the lookup keys. */
#import <inttypes.h>

NSString *const TGDeletedMessagesUpdatedNotification = @"TGDeletedMessagesUpdatedNotification";

/*
 * Ids of the messages that survived a remote deletion, so the conversation can
 * render them differently from ordinary ones.
 *
 * Stored as a flat set of "<peerId>_<messageId>" strings plus a peer-less
 * "<messageId>" entry: the legacy update path (TGUpdateStateRequestBuilder)
 * groups ids by peer, while the channel path only knows the ids, and the view
 * models look them up by message id with the peer id when it is available.
 *
 * Kept in memory behind a spin lock and mirrored to NSUserDefaults, so the
 * marking survives a relaunch without touching the message database schema. The
 * set is bounded: past the cap the oldest entries are dropped, which loses the
 * marking on very old messages rather than growing without limit.
 */
static NSString *const TGDeletedMessageIdsKey = @"TGKeptDeletedMessageIds";
static const NSUInteger TGDeletedMessageIdsLimit = 4096;

static OSSpinLock deletedIdsLock = 0;
/* Ordered oldest-first, so trimming is a prefix removal. */
static NSMutableArray *deletedIdsOrder = nil;
static NSMutableSet *deletedIds = nil;

static NSString *TGDeletedMessageKey(int32_t messageId, int64_t peerId)
{
    if (peerId == 0)
        return [[NSString alloc] initWithFormat:@"%" PRId32 "", messageId];

    return [[NSString alloc] initWithFormat:@"%" PRId64 "_%" PRId32 "", peerId, messageId];
}

static void TGDeletedMessageKeeperEnsureLoaded(void)
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSArray *stored = [[NSUserDefaults standardUserDefaults] objectForKey:TGDeletedMessageIdsKey];
        if (![stored isKindOfClass:[NSArray class]])
            stored = @[];

        NSMutableArray *order = [[NSMutableArray alloc] init];
        NSMutableSet *set = [[NSMutableSet alloc] init];
        for (id key in stored)
        {
            if (![key isKindOfClass:[NSString class]] || [set containsObject:key])
                continue;

            [order addObject:key];
            [set addObject:key];
        }

        OSSpinLockLock(&deletedIdsLock);
        deletedIdsOrder = order;
        deletedIds = set;
        OSSpinLockUnlock(&deletedIdsLock);
    });
}

/* Called with no lock held; persisting is done off the caller's critical path. */
static void TGDeletedMessageKeeperPersist(NSArray *order)
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0), ^
    {
        [[NSUserDefaults standardUserDefaults] setObject:order forKey:TGDeletedMessageIdsKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
    });
}

/*
 * Records `messageIds` as kept-deleted. Returns true when anything was added, so
 * the caller can avoid a redundant notification.
 */
static bool TGDeletedMessageKeeperRemember(NSArray *messageIds, int64_t peerId)
{
    if (messageIds.count == 0)
        return false;

    TGDeletedMessageKeeperEnsureLoaded();

    NSMutableArray *added = [[NSMutableArray alloc] init];
    for (id messageId in messageIds)
    {
        if (![messageId respondsToSelector:@selector(intValue)])
            continue;

        int32_t mid = (int32_t)[messageId intValue];
        // Both forms, so a lookup succeeds with and without a known peer.
        [added addObject:TGDeletedMessageKey(mid, 0)];
        if (peerId != 0)
            [added addObject:TGDeletedMessageKey(mid, peerId)];
    }

    if (added.count == 0)
        return false;

    NSArray *orderCopy = nil;
    bool changed = false;

    OSSpinLockLock(&deletedIdsLock);
    for (NSString *key in added)
    {
        if ([deletedIds containsObject:key])
            continue;

        [deletedIds addObject:key];
        [deletedIdsOrder addObject:key];
        changed = true;
    }

    if (changed)
    {
        if (deletedIdsOrder.count > TGDeletedMessageIdsLimit)
        {
            NSUInteger excess = deletedIdsOrder.count - TGDeletedMessageIdsLimit;
            NSArray *dropped = [deletedIdsOrder subarrayWithRange:NSMakeRange(0, excess)];
            [deletedIds minusSet:[NSSet setWithArray:dropped]];
            [deletedIdsOrder removeObjectsInRange:NSMakeRange(0, excess)];
        }

        orderCopy = [deletedIdsOrder copy];
    }
    OSSpinLockUnlock(&deletedIdsLock);

    if (orderCopy != nil)
        TGDeletedMessageKeeperPersist(orderCopy);

    return changed;
}

static void TGDeletedMessageKeeperNotify(void)
{
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGDeletedMessagesUpdatedNotification object:nil];
    });
}

@implementation TGDeletedMessageKeeper

+ (bool)enabled
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:TGKeepDeletedMessagesKey];
}

+ (void)setEnabled:(bool)enabled
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if ([userDefaults boolForKey:TGKeepDeletedMessagesKey] == enabled)
        return;

    [userDefaults setBool:enabled forKey:TGKeepDeletedMessagesKey];
    [userDefaults synchronize];
}

+ (NSArray *)filterRemoteDeletedMessageIds:(NSArray *)messageIds
{
    return [self filterRemoteDeletedMessageIds:messageIds peerId:0];
}

+ (NSArray *)filterRemoteDeletedMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId
{
    if (messageIds.count == 0 || ![self enabled])
        return messageIds;

    if (TGDeletedMessageKeeperRemember(messageIds, peerId))
        TGDeletedMessageKeeperNotify();

    return @[];
}

+ (NSDictionary *)filterRemoteDeletedMessageIdsByPeerId:(NSDictionary *)messageIdsByPeerId
{
    if (messageIdsByPeerId.count == 0 || ![self enabled])
        return messageIdsByPeerId;

    bool changed = false;
    for (NSNumber *nPeerId in messageIdsByPeerId)
    {
        if (TGDeletedMessageKeeperRemember(messageIdsByPeerId[nPeerId], [nPeerId longLongValue]))
            changed = true;
    }

    if (changed)
        TGDeletedMessageKeeperNotify();

    return @{};
}

+ (bool)isMessageDeleted:(int32_t)messageId peerId:(int64_t)peerId
{
    if (messageId == 0)
        return false;

    TGDeletedMessageKeeperEnsureLoaded();

    NSString *peerKey = peerId != 0 ? TGDeletedMessageKey(messageId, peerId) : nil;
    NSString *plainKey = TGDeletedMessageKey(messageId, 0);

    OSSpinLockLock(&deletedIdsLock);
    bool result = (peerKey != nil && [deletedIds containsObject:peerKey]) || [deletedIds containsObject:plainKey];
    OSSpinLockUnlock(&deletedIdsLock);

    return result;
}

+ (CGFloat)deletedMessageAlpha
{
    return 0.5f;
}

@end
