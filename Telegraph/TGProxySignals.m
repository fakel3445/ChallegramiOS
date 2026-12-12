#import "TGProxySignals.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTProtoKit.h"

#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TGSynchronizationStateSignal.h"

#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>

#import "TGProxyItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetButtonItemView.h"
#import "TGLegacyComponentsContext.h"

static bool _2xProxyEnabled = false;
static NSArray *_2xBuiltInServers = nil;
static void (^_2xServerSelectionCompletion)(NSString *) = nil;

@implementation TGProxyCachedAvailability

- (instancetype)initWithAvailability:(TGProxyAvailability)availability rtt:(NSTimeInterval)rtt timestamp:(NSTimeInterval)timestamp {
    self = [super init];
    if (self != nil) {
        _availability = availability;
        _rtt = rtt;
        _timestamp = timestamp;
    }
    return self;
}

@end

@implementation TGProxySignals

static SPipe *currentPipe;
static SPipe *listPipe;

static bool TGProxySecretIsHexString(NSString *string)
{
    if (![string isKindOfClass:[NSString class]] || string.length == 0 || string.length % 2 != 0)
        return false;
    
    NSCharacterSet *hexSet = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    return [string rangeOfCharacterFromSet:[hexSet invertedSet]].location == NSNotFound;
}

static NSData *TGProxySecretData(NSString *secret)
{
    if (!TGProxySecretIsHexString(secret))
    {
        if ([secret isKindOfClass:[NSString class]] && secret.length != 0)
            TGLog(@"IOS6AUTH ignoring non-hex proxy secret length=%d", (int)secret.length);
        return nil;
    }
    
    return [NSData dataWithHexString:secret];
}

+ (void)load
{
    currentPipe = [[SPipe alloc] init];
    listPipe = [[SPipe alloc] init];
    
    _2xProxyEnabled = [[NSUserDefaults standardUserDefaults] boolForKey:@"2xProxyEnabled"];
    _2xBuiltInServers = [[NSArray alloc] initWithObjects:
        [[TGProxyItem alloc] initWithServer:@"proxy1.example.com" port:443 username:@"" password:@"" secret:@"dd00000000000000000000000000000000"],
        [[TGProxyItem alloc] initWithServer:@"proxy2.example.com" port:443 username:@"" password:@"" secret:@"dd00000000000000000000000000000000"],
        nil];
}

+ (SSignal *)currentSignal
{
    SSignal *initialSignal = [[TGDatabaseInstance() modify:^id{ return nil; }] mapToSignal:^SSignal *(__unused id value)
    {
        bool inactive = false;
        TGProxyItem *current = [self currentProxy:&inactive];
        return [SSignal single:inactive ? nil : current];
    }];
    return [initialSignal then:currentPipe.signalProducer()];
}
   
+ (SSignal *)listSignal
{
    SSignal *initialSignal = [[TGDatabaseInstance() modify:^id{ return nil; }] mapToSignal:^SSignal *(__unused id value)
    {
        return [SSignal single:[self loadStoredProxies]];
    }];
    
    return [initialSignal then:listPipe.signalProducer()];
}

+ (SSignal *)stateSignal
{
    return [[self currentSignal] mapToSignal:^SSignal *(TGProxyItem *proxy)
    {
        if (proxy == nil)
            return [SSignal single:@(TGConnectionStateNotConnected)];
        else
            return [self connectionStatus];
    }];
}

+ (SAtomic *)availabilityCache
{
    static SAtomic *result = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        result = [[SAtomic alloc] initWithValue:[[NSMutableDictionary alloc] init]];
    });
    return result;
}

+ (NSString *)keyForProxy:(TGProxyItem *)proxy
{
    return [NSString stringWithFormat:@"%@\%d\%@\%@", proxy.server, proxy.port, proxy.username, proxy.password];
}

+ (TGProxyCachedAvailability *)cachedAvailabilityForProxy:(TGProxyItem *)proxy {
    NSString *key = [self keyForProxy:proxy];
    
    TGProxyCachedAvailability *result = [[self availabilityCache] with:^id (NSMutableDictionary *dict) {
        TGProxyCachedAvailability *result = dict[key];
        if (result != nil && result.timestamp > CFAbsoluteTimeGetCurrent() - 2.0 * 60.0) {
            return result;
        }
        return nil;
    }];
    
    return result;
}

+ (void)cacheAvailabilty:(TGProxyCachedAvailability *)availability forProxy:(TGProxyItem *)proxy
{
    NSString *key = [self keyForProxy:proxy];
    [[self availabilityCache] with:^id (NSMutableDictionary *dict) {
        dict[key] = availability;
        return nil;
    }];
}

+ (SSignal *)availabiltyForProxy:(TGProxyItem *)proxy withContext:(MTContext *)context datacenterId:(NSInteger)datacenterId
{
    TGProxyCachedAvailability *availability = [self cachedAvailabilityForProxy:proxy];
    if (availability != nil)
        return [SSignal single:availability];
    
    MTSocksProxySettings *settings = [[MTSocksProxySettings alloc] initWithIp:proxy.server port:proxy.port username:proxy.username password:proxy.password secret:TGProxySecretData(proxy.secret)];
    
    return [[[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        id<MTDisposable> disposable = [[[MTProxyConnectivity pingProxyWithContext:context datacenterId:datacenterId settings:settings] map:^id(MTProxyConnectivityStatus *next)
        {
            return [[TGProxyCachedAvailability alloc] initWithAvailability:next.reachable ? TGProxyAvailable : TGProxyUnavailable rtt:next.roundTripTime timestamp:CFAbsoluteTimeGetCurrent()];
        }] startWithNext:^(id next) {
            [subscriber putNext:next];
            [subscriber putCompletion];
        } error:^(id error) {
            [subscriber putError:error];
        } completed:^{
            [subscriber putCompletion];
        }];
        
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            [disposable dispose];
        }];
    }] onNext:^(TGProxyCachedAvailability *next) {
        [self cacheAvailabilty:next forProxy:proxy];
    }];
}

+ (SSignal *)connectionStatus
{
    return [[[TGSynchronizationStateSignal synchronizationState] ignoreRepeated] mapToSignal:^SSignal *(NSNumber *value)
    {
        TGSynchronizationStateValue state = (TGSynchronizationStateValue)value.integerValue;
        switch (state) {
            case TGSynchronizationStateSynchronized:
                return [SSignal single:@(TGConnectionStateNormal)];
                
            case TGSynchronizationStateUpdating:
                return [SSignal single:@(TGConnectionStateUpdating)];
                
            case TGSynchronizationStateConnectingToProxy:
            case TGSynchronizationStateConnecting:
                return [SSignal single:@(TGConnectionStateConnecting)];
                
            case TGSynchronizationStateProxyIssues:
                return [SSignal single:@(TGConnectionStateTimedOut)];
                
            default:
                return [SSignal single:@(TGConnectionStateWaitingForNetwork)];
        }
    }];
}

+ (TGProxyItem *)currentProxy:(bool *)inactive
{
    TGProxyItem *proxy = nil;
    NSData *socksProxyData = [TGDatabaseInstance() customProperty:@"socksProxyData"];
    if (socksProxyData != nil) {
        NSDictionary *socksProxyDict = [NSKeyedUnarchiver unarchiveObjectWithData:socksProxyData];
        if (socksProxyDict[@"ip"] != nil && socksProxyDict[@"port"] != nil) {
            if (inactive != NULL)
                *inactive = [socksProxyDict[@"inactive"] boolValue];
            
            proxy = [[TGProxyItem alloc] initWithServer:socksProxyDict[@"ip"] port:(uint16_t)[socksProxyDict[@"port"] intValue] username:socksProxyDict[@"username"] password:socksProxyDict[@"password"] secret:socksProxyDict[@"secret"]];
        }
    }
    
    return proxy;
}

+ (MTSocksProxySettings *)applyProxy:(TGProxyItem *)proxy inactive:(bool)inactive
{
    NSData *data = nil;
    if (proxy != nil) {
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
        if (proxy.server != nil && proxy.port != 0) {
            dict[@"ip"] = proxy.server;
            dict[@"port"] = @(proxy.port);
        }
        if (proxy.username.length != 0) {
            dict[@"username"] = proxy.username;
        }
        if (proxy.password.length != 0) {
            dict[@"password"] = proxy.password;
        }
        if (proxy.secret.length != 0) {
            dict[@"secret"] = proxy.secret;
        }
        dict[@"inactive"] = @(inactive);
        data = [NSKeyedArchiver archivedDataWithRootObject:dict];
    } else {
        data = [NSData data];
    }
    [TGDatabaseInstance() setCustomProperty:@"socksProxyData" value:data];
    
    MTSocksProxySettings *settings = [[MTSocksProxySettings alloc] initWithIp:proxy.server port:(uint16_t)proxy.port username:proxy.username password:proxy.password secret:TGProxySecretData(proxy.secret)];
    [[[TGTelegramNetworking instance] context] updateApiEnvironment:^MTApiEnvironment *(MTApiEnvironment *apiEnvironment) {
        return [apiEnvironment withUpdatedSocksProxySettings:inactive ? nil : settings];
    }];
    
    currentPipe.sink(inactive ? nil : proxy);
    
    return inactive ? nil : settings;
}

+ (void)saveProxy:(TGProxyItem *)proxy
{
    NSArray *proxies = [[self loadStoredProxies] mutableCopy];
    
    NSUInteger existingIndex = [proxies indexOfObject:proxy];
    if (existingIndex != NSNotFound)
        [(NSMutableArray *)proxies removeObject:proxy];
    
    proxies = [@[proxy] arrayByAddingObjectsFromArray:proxies];
    
    [self storeProxies:proxies];
}

+ (void)storeProxies:(NSArray *)proxies
{
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:proxies];
    [data writeToFile:[self filePath] atomically:true];
    
    listPipe.sink(proxies);
}

+ (NSArray *)loadStoredProxies
{
    NSArray *proxies = @[];
    NSData *data = [NSData dataWithContentsOfFile:[self filePath]];
    if (data.length > 0)
    {
        @try
        {
            proxies = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        }
        @catch (NSException *e)
        {  
        }
    }
    
    TGProxyItem *currentProxy = [self currentProxy:NULL];
    if (currentProxy != nil)
    {
        bool found = false;
        for (TGProxyItem *proxy in proxies)
        {
            if ([proxy isEqual:currentProxy])
            {
                found = true;
                break;
            }
        }
        
        if (!found)
            proxies = [@[currentProxy] arrayByAddingObjectsFromArray:proxies];
    }
    
    return proxies;
}

+ (NSString *)filePath
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"proxies.data"];
}

#pragma mark - 2xProxy Bypass

+ (void)set2xProxyEnabled:(bool)enabled
{
    _2xProxyEnabled = enabled;
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"2xProxyEnabled"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    
    if (enabled)
        [self applyBest2xProxy];
    else
        [self applyProxy:nil inactive:true];
}

+ (bool)is2xProxyEnabled
{
    return _2xProxyEnabled;
}

+ (void)applyBest2xProxy
{
    if (!_2xProxyEnabled)
        return;
    
    NSArray *servers = [self available2xProxyServers];
    if (servers.count == 0)
        return;
    
    MTContext *context = [[TGTelegramNetworking instance] context];
    NSInteger datacenterId = [[TGTelegramNetworking instance] masterDatacenterId];
    
    __block TGProxyItem *bestServer = nil;
    __block NSTimeInterval bestRtt = DBL_MAX;
    __block NSUInteger pendingCount = servers.count;
    
    static NSMutableArray *activePingDisposables = nil;
    if (activePingDisposables == nil)
        activePingDisposables = [[NSMutableArray alloc] init];
    
    for (TGProxyItem *server in servers)
    {
        __block id<SDisposable> pingDisposable = nil;
        void (^finishPing)(void) = ^
        {
            pendingCount--;
            [activePingDisposables removeObject:pingDisposable];
            if (pendingCount == 0 && bestServer == nil && servers.count > 0)
            {
                [TGProxySignals applyProxy:[servers objectAtIndex:0] inactive:false];
            }
        };
        
        pingDisposable = [[[TGProxySignals availabiltyForProxy:server withContext:context datacenterId:datacenterId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGProxyCachedAvailability *availability)
        {
            if (availability != nil && availability.availability == TGProxyAvailable && availability.rtt < bestRtt)
            {
                bestRtt = availability.rtt;
                bestServer = server;
                [TGProxySignals applyProxy:bestServer inactive:false];
                TGLog(@"2xProxy: applied %@ rtt=%.0fms", bestServer.server, bestRtt * 1000.0);
            }
            finishPing();
        } error:^(__unused id error)
        {
            finishPing();
        } completed:^
        {
        }];
        if (pingDisposable != nil)
            [activePingDisposables addObject:pingDisposable];
    }
}

+ (NSArray *)available2xProxyServers
{
    NSMutableArray *servers = [[NSMutableArray alloc] initWithArray:_2xBuiltInServers];
    
    NSArray *userProxies = [TGProxySignals loadStoredProxies];
    for (TGProxyItem *proxy in userProxies)
    {
        if (proxy.secret.length > 0)
            [servers addObject:proxy];
    }
    
    return servers;
}

+ (void)showServerSelectionFromController:(TGViewController *)parentController completion:(void (^)(NSString *))completion
{
    if (_2xServerSelectionCompletion != nil)
    {
        void (^oldCompletion)(NSString *) = _2xServerSelectionCompletion;
        _2xServerSelectionCompletion = nil;
        oldCompletion(nil);
    }
    _2xServerSelectionCompletion = [completion copy];
    
    NSArray *servers = [self available2xProxyServers];
    
    TGMenuSheetController *sheet = [[TGMenuSheetController alloc] initWithContext:[TGLegacyComponentsContext shared] dark:false];
    sheet.dismissesByOutsideTap = true;
    sheet.hasSwipeGesture = true;
    sheet.narrowInLandscape = true;
    
    __weak TGMenuSheetController *weakSheet = sheet;
    
    NSMutableArray *itemViews = [[NSMutableArray alloc] init];
    
    for (TGProxyItem *server in servers)
    {
        NSString *serverName = server.server;
        TGMenuSheetButtonItemView *button = [[TGMenuSheetButtonItemView alloc] initWithTitle:serverName type:TGMenuSheetButtonTypeDefault action:^
        {
            [weakSheet dismissAnimated:true manual:false];
            if (_2xServerSelectionCompletion != nil)
            {
                void (^done)(NSString *) = _2xServerSelectionCompletion;
                _2xServerSelectionCompletion = nil;
                [TGProxySignals applyProxy:server inactive:false];
                done(serverName);
            }
        }];
        [itemViews addObject:button];
    }
    
    TGMenuSheetButtonItemView *cancelButton = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Cancel") type:TGMenuSheetButtonTypeCancel action:^
    {
        [weakSheet dismissAnimated:true manual:true];
        if (_2xServerSelectionCompletion != nil)
        {
            void (^done)(NSString *) = _2xServerSelectionCompletion;
            _2xServerSelectionCompletion = nil;
            done(nil);
        }
    }];
    [itemViews addObject:cancelButton];
    
    [sheet setItemViews:itemViews];
    [sheet presentInViewController:parentController sourceView:parentController.view animated:true];
}

@end
