#import "TGProxyBypassManager.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGProxySignals.h"
#import "TGProxyItem.h"
#import "TGAppDelegate.h"
#import "TGTelegramNetworking.h"
#import "TGLegacyComponentsContext.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetButtonItemView.h"

static bool _2xProxyEnabled = false;
static NSArray *_2xBuiltInServers = nil;
static void (^_2xServerSelectionCompletion)(NSString *) = nil;

@implementation TGProxyBypassManager

+ (void)initialize
{
    if (self == [TGProxyBypassManager class])
    {
        _2xProxyEnabled = [[NSUserDefaults standardUserDefaults] boolForKey:@"2xProxyEnabled"];
        
        /* Built-in list is a placeholder: the user will supply real
           MTProxy links later ("скину позже ссылку на прокси"). */
        _2xBuiltInServers = [[NSArray alloc] initWithObjects:
            [[TGProxyItem alloc] initWithServer:@"proxy1.example.com" port:443 username:@"" password:@"" secret:@"dd00000000000000000000000000000000"],
            [[TGProxyItem alloc] initWithServer:@"proxy2.example.com" port:443 username:@"" password:@"" secret:@"dd00000000000000000000000000000000"],
            nil];
    }
}

+ (void)setEnabled:(bool)enabled
{
    _2xProxyEnabled = enabled;
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"2xProxyEnabled"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    
    if (enabled)
        [self applyBestProxy];
    else
        [TGProxySignals applyProxy:nil inactive:true];
}

+ (bool)isEnabled
{
    return _2xProxyEnabled;
}

+ (void)applyBestProxy
{
    if (!_2xProxyEnabled)
        return;
    
    NSArray *servers = [self availableProxyServers];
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
                /* Nothing reachable: fall back to the first server so the
                   user still has an active choice instead of nothing. */
                [TGProxySignals applyProxy:[servers objectAtIndex:0] inactive:false];
            }
        };
        
        pingDisposable = [[[[TGProxySignals availabiltyForProxy:server withContext:context datacenterId:datacenterId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGProxyCachedAvailability *availability)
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

+ (NSArray *)availableProxyServers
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
    
    NSArray *servers = [self availableProxyServers];
    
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
