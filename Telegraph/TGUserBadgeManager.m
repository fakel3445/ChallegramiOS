#import "TGUserBadgeManager.h"

#import "TGDatabase.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGUser.h"

NSString *const TGUserBadgesUpdatedNotification = @"TGUserBadgesUpdatedNotification";

/*
 * Badge service endpoint.
 *
 * Fixed at build time on purpose: this is first-party infrastructure, so there is
 * no setting to repoint it and a stale address cannot be left behind in
 * NSUserDefaults by an older build.
 *
 * Free InfinityFree hosting (FTP account if0_42657283), which is plain HTTP only,
 * so the HTTPS host used before is replaced rather than kept as a fallback:
 * serving both would leave stale cached images keyed by their old absolute URLs.
 */
static NSString *const TGUserBadgeServerURL = @"http://flowgrambadge1337.web1337.net";

/*
 * Index resource, relative to the endpoint.
 *
 * A ".js" file rather than "/badges" or "/badges.json": this hosting answers
 * extensionless and unknown-extension paths with an anti-bot JavaScript
 * challenge page (HTTP 200 carrying aes.js), which a native client cannot solve.
 * Requests for a known static extension bypass it, and the body is plain JSON
 * regardless of the Content-Type the server reports.
 */
static NSString *const TGUserBadgeIndexPath = @"/badges.js";

/* Legacy key, read once so a value written by earlier builds can be removed. */
static NSString *const TGUserBadgeLegacyServerURLKey = @"TGUserBadgeServerURL";
static NSString *const TGUserBadgesEnabledKey = @"TGUserBadgesEnabled";

/* Do not hammer the server: at most one index refresh per interval. */
/*
 * Throttle between index fetches. Short enough that a badge granted in the panel
 * shows up on the next screen the user opens, and the payload is a few hundred
 * bytes of JSON.
 */
static const NSTimeInterval TGUserBadgeRefreshInterval = 60.0;

/* Badges are tiny; anything larger is treated as a broken response. */
static const long long TGUserBadgeMaximumImageSize = 512 * 1024;

/*
 * Built-in owner badge.
 *
 * Shipped with the app rather than served, so the author's badge is present on a
 * fresh install with no badge server configured.
 */
static NSString *const TGUserBadgeOwnerUsername = @"svcayon4ik";
static NSString *const TGUserBadgeOwnerImageName = @"ownerbadge.png";

/* Normalises a username for lookup: lowercase, no leading "@". */
static NSString *TGUserBadgeNormalizedUsername(NSString *username)
{
    if (username.length == 0)
        return nil;

    NSString *value = [username hasPrefix:@"@"] ? [username substringFromIndex:1] : username;
    value = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    return value.length == 0 ? nil : [value lowercaseString];
}

@interface TGUserBadgeManager ()
{
    /* Serialises all mutable state below. */
    NSLock *_lock;

    /* userId(NSNumber) -> @{ @"image": NSString, @"name": NSString } */
    NSMutableDictionary *_indexById;
    /* normalised username(NSString) -> same entry dictionary */
    NSMutableDictionary *_indexByUsername;
    /* low 32 bits of the id -> same entry, for this client's 32-bit uids */
    NSMutableDictionary *_indexByTruncatedId;
    /* cache key(NSString) -> UIImage */
    NSMutableDictionary *_images;
    /* Image URLs currently being downloaded, to avoid duplicate requests. */
    NSMutableSet *_pendingImageURLs;

    bool _refreshing;
    NSTimeInterval _lastRefreshTime;
}
@end

@implementation TGUserBadgeManager

+ (instancetype)instance
{
    static TGUserBadgeManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        instance = [[TGUserBadgeManager alloc] init];
    });
    return instance;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _lock = [[NSLock alloc] init];
        _indexById = [[NSMutableDictionary alloc] init];
        _indexByUsername = [[NSMutableDictionary alloc] init];
        _indexByTruncatedId = [[NSMutableDictionary alloc] init];
        _images = [[NSMutableDictionary alloc] init];
        _pendingImageURLs = [[NSMutableSet alloc] init];

        // Discard a custom endpoint written by an earlier build so its cached
        // index cannot outlive the setting that produced it.
        if ([[NSUserDefaults standardUserDefaults] objectForKey:TGUserBadgeLegacyServerURLKey] != nil)
        {
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:TGUserBadgeLegacyServerURLKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }

        [self loadCachedIndex];

        // The cached index is only a starting point; ask the server once at
        // launch so badges granted since the last run appear without a restart.
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [self refreshForced];
        });
    }
    return self;
}

#pragma mark - Paths

- (NSString *)cacheDirectory
{
    static NSString *path = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, true)[0];
        path = [caches stringByAppendingPathComponent:@"userBadges"];
        [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:true attributes:nil error:NULL];
    });
    return path;
}

- (NSString *)indexPath
{
    return [[self cacheDirectory] stringByAppendingPathComponent:@"index.plist"];
}

/* Stable file name for an image URL without exposing it to the file system. */
- (NSString *)imagePathForURL:(NSString *)urlString
{
    if (urlString.length == 0)
        return nil;

    unsigned long hash = 5381;
    for (const char *p = [urlString UTF8String]; *p != 0; p++)
        hash = ((hash << 5) + hash) + (unsigned char)(*p);

    NSString *name = [[NSString alloc] initWithFormat:@"%lu-%lu.img", hash, (unsigned long)urlString.length];
    return [[self cacheDirectory] stringByAppendingPathComponent:name];
}

#pragma mark - Configuration

+ (NSString *)serverURL
{
    return TGUserBadgeServerURL;
}

- (bool)badgesEnabled
{
    // Defaults to on, so the owner badge shows without visiting settings first.
    NSNumber *value = [[NSUserDefaults standardUserDefaults] objectForKey:TGUserBadgesEnabledKey];
    return [value isKindOfClass:[NSNumber class]] ? value.boolValue : true;
}

- (void)setBadgesEnabled:(bool)badgesEnabled
{
    [[NSUserDefaults standardUserDefaults] setObject:@(badgesEnabled) forKey:TGUserBadgesEnabledKey];
    [[NSUserDefaults standardUserDefaults] synchronize];

    [self notifyUpdated];
}

#pragma mark - Lookup

/* The bundled owner badge, loaded once. */
- (UIImage *)ownerBadgeImage
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        NSString *path = [[NSBundle mainBundle] pathForResource:[TGUserBadgeOwnerImageName stringByDeletingPathExtension] ofType:[TGUserBadgeOwnerImageName pathExtension]];
        if (path.length != 0)
            image = [UIImage imageWithContentsOfFile:path];
    });
    return image;
}

/*
 * Username for a user id, from the local user cache.
 *
 * Call sites usually have only the id, but badges are granted by @username, so
 * the lookup happens here rather than being threaded through every view.
 */
- (NSString *)resolvedUsernameForUserId:(int64_t)userId
{
    if (userId <= 0 || userId > INT32_MAX)
        return nil;

    TGUser *user = [TGDatabaseInstance() loadUser:(int32_t)userId];
    return user.userName;
}

- (NSDictionary *)entryForUserId:(int64_t)userId username:(NSString *)username
{
    NSString *normalized = TGUserBadgeNormalizedUsername(username);
    if (normalized == nil)
        normalized = TGUserBadgeNormalizedUsername([self resolvedUsernameForUserId:userId]);

    [_lock lock];
    NSDictionary *entry = userId != 0 ? _indexById[@(userId)] : nil;

    // A badge granted against a modern 64-bit id cannot match exactly here: this
    // client stores uids in a 32-bit int, so compare the low word too.
    if (entry == nil && userId != 0)
        entry = _indexByTruncatedId[@((int32_t)(userId & 0xffffffff))];

    if (entry == nil && normalized != nil)
        entry = _indexByUsername[normalized];
    [_lock unlock];

    return entry;
}

- (UIImage *)badgeImageForUserId:(int64_t)userId
{
    return [self badgeImageForUserId:userId username:nil];
}

- (NSString *)badgeNameForUserId:(int64_t)userId
{
    return [self badgeNameForUserId:userId username:nil];
}

- (UIImage *)badgeImageForUserId:(int64_t)userId username:(NSString *)username
{
    if (!self.badgesEnabled)
        return nil;

    NSString *normalized = TGUserBadgeNormalizedUsername(username);
    if (normalized == nil)
        normalized = TGUserBadgeNormalizedUsername([self resolvedUsernameForUserId:userId]);

    // The bundled owner badge wins, so it works with no server configured.
    if (normalized != nil && [normalized isEqualToString:TGUserBadgeOwnerUsername])
    {
        UIImage *ownerImage = [self ownerBadgeImage];
        if (ownerImage != nil)
            return ownerImage;
    }

    NSDictionary *entry = [self entryForUserId:userId username:username];
    if (entry == nil)
        return nil;

    NSString *urlString = entry[@"image"];
    NSString *cacheKey = urlString;
    if (cacheKey.length == 0)
        return nil;

    [_lock lock];
    UIImage *image = _images[cacheKey];
    [_lock unlock];

    if (image != nil)
        return image;

    NSString *path = [self imagePathForURL:urlString];
    if (path != nil && [[NSFileManager defaultManager] fileExistsAtPath:path])
    {
        image = [UIImage imageWithContentsOfFile:path];
        if (image != nil)
        {
            image = [self scaledBadgeImage:image];

            [_lock lock];
            _images[cacheKey] = image;
            [_lock unlock];
            return image;
        }
    }

    [self downloadImageForURL:urlString];
    return nil;
}

- (NSString *)badgeNameForUserId:(int64_t)userId username:(NSString *)username
{
    if (!self.badgesEnabled)
        return nil;

    NSString *normalized = TGUserBadgeNormalizedUsername(username);
    if (normalized == nil)
        normalized = TGUserBadgeNormalizedUsername([self resolvedUsernameForUserId:userId]);
    if (normalized != nil && [normalized isEqualToString:TGUserBadgeOwnerUsername] && [self ownerBadgeImage] != nil)
        return TGLocalized(@"FlowGram.OwnerBadgeTitle");

    NSString *name = [self entryForUserId:userId username:username][@"name"];
    return name.length == 0 ? nil : name;
}

/* Badge artwork is authored large; keep the decoded copy at display scale. */
- (UIImage *)scaledBadgeImage:(UIImage *)image
{
    if (image.CGImage != NULL && image.scale < 1.5f && image.size.height > 64.0f)
        return [UIImage imageWithCGImage:image.CGImage scale:MIN(3.0f, image.size.height / 32.0f) orientation:UIImageOrientationUp];

    return image;
}

#pragma mark - Index

- (void)loadCachedIndex
{
    NSDictionary *stored = [NSDictionary dictionaryWithContentsOfFile:[self indexPath]];
    if (![stored isKindOfClass:[NSDictionary class]])
        return;

    [self applyIndexDictionary:stored persist:false];
}

/*
 * Rebuilds both lookup tables from a raw key -> entry dictionary. Keys are either
 * a numeric user id or a username (with or without "@").
 */
- (bool)applyIndexDictionary:(NSDictionary *)raw persist:(bool)persist
{
    NSMutableDictionary *byId = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *byUsername = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *byTruncatedId = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *sanitised = [[NSMutableDictionary alloc] init];

    for (id key in raw)
    {
        if (![key isKindOfClass:[NSString class]])
            continue;

        NSDictionary *entry = raw[key];
        if (![entry isKindOfClass:[NSDictionary class]])
            continue;

        NSString *image = entry[@"image"];
        if (![image isKindOfClass:[NSString class]] || image.length == 0)
            continue;

        NSURL *imageURL = [NSURL URLWithString:image];
        if (imageURL == nil || ![self isSupportedScheme:imageURL.scheme])
            continue;

        NSString *name = [entry[@"name"] isKindOfClass:[NSString class]] ? entry[@"name"] : @"";
        NSDictionary *value = @{@"image": image, @"name": name};
        sanitised[key] = value;

        int64_t userId = [key longLongValue];
        if (userId != 0)
        {
            byId[@(userId)] = value;
            byTruncatedId[@((int32_t)(userId & 0xffffffff))] = value;
            continue;
        }

        NSString *normalized = TGUserBadgeNormalizedUsername(key);
        if (normalized != nil)
            byUsername[normalized] = value;
    }

    [_lock lock];
    bool changed = ![byId isEqualToDictionary:_indexById] || ![byUsername isEqualToDictionary:_indexByUsername];
    if (changed)
    {
        _indexById = byId;
        _indexByUsername = byUsername;
        _indexByTruncatedId = byTruncatedId;
    }
    [_lock unlock];

    if (changed && persist)
        [sanitised writeToFile:[self indexPath] atomically:true];

    return changed;
}

- (void)refresh
{
    [self refreshWithForce:false];
}

- (void)refreshForced
{
    [self refreshWithForce:true];
}

- (void)refreshWithForce:(bool)force
{
    if (!self.badgesEnabled)
        return;

    NSString *serverURL = [TGUserBadgeManager serverURL];
    if (serverURL.length == 0)
        return;

    NSURL *url = [NSURL URLWithString:[serverURL stringByAppendingString:TGUserBadgeIndexPath]];
    if (url == nil || ![self isSupportedScheme:url.scheme])
        return;

    NSTimeInterval now = CFAbsoluteTimeGetCurrent();

    [_lock lock];
    if (_refreshing || (!force && now - _lastRefreshTime < TGUserBadgeRefreshInterval))
    {
        [_lock unlock];
        return;
    }
    _refreshing = true;
    _lastRefreshTime = now;
    [_lock unlock];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:url];
        request.timeoutInterval = 15.0;
        request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;

        NSHTTPURLResponse *response = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:(NSURLResponse **)&response error:NULL];

        bool changed = false;
        if (data.length != 0 && (response == nil || response.statusCode == 200))
            changed = [self applyIndexData:data];

        [_lock lock];
        _refreshing = false;
        [_lock unlock];

        if (changed)
            [self notifyUpdated];
    });
}

- (bool)applyIndexData:(NSData *)data
{
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![parsed isKindOfClass:[NSDictionary class]])
        return false;

    NSDictionary *badges = parsed[@"badges"];
    if (![badges isKindOfClass:[NSDictionary class]])
        return false;

    return [self applyIndexDictionary:badges persist:true];
}

#pragma mark - Images

- (bool)isSupportedScheme:(NSString *)scheme
{
    NSString *lower = [scheme lowercaseString];
    return [lower isEqualToString:@"http"] || [lower isEqualToString:@"https"];
}

- (void)downloadImageForURL:(NSString *)urlString
{
    NSURL *url = [NSURL URLWithString:urlString];
    if (url == nil || ![self isSupportedScheme:url.scheme])
        return;

    [_lock lock];
    if ([_pendingImageURLs containsObject:urlString])
    {
        [_lock unlock];
        return;
    }
    [_pendingImageURLs addObject:urlString];
    [_lock unlock];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:url];
        request.timeoutInterval = 15.0;

        NSHTTPURLResponse *response = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:(NSURLResponse **)&response error:NULL];

        UIImage *image = nil;
        if (data.length != 0 && data.length <= TGUserBadgeMaximumImageSize && (response == nil || response.statusCode == 200))
            image = [UIImage imageWithData:data];

        if (image != nil)
        {
            NSString *path = [self imagePathForURL:urlString];
            if (path != nil)
                [data writeToFile:path atomically:true];

            image = [self scaledBadgeImage:image];
        }

        [_lock lock];
        [_pendingImageURLs removeObject:urlString];
        if (image != nil)
            _images[urlString] = image;
        [_lock unlock];

        if (image != nil)
            [self notifyUpdated];
    });
}

- (void)notifyUpdated
{
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [[NSNotificationCenter defaultCenter] postNotificationName:TGUserBadgesUpdatedNotification object:nil];
    });
}

@end
