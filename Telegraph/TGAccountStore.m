#import "TGAccountStore.h"

#import <unistd.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGUserDefaults.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"

static NSString *const TGAccountListKey = @"TGAccountList";
static NSString *const TGAccountCurrentKey = @"TGAccountCurrent";
static NSString *const TGAccountPendingKey = @"TGAccountPending";
static NSString *const TGAccountLastIdKey = @"TGAccountLastId";
static NSString *const TGAccountSavedDefaultsKey = @"TGAccountSavedDefaults";

static const NSUInteger TGAccountLimit = 5;

// NSUserDefaults values that refer to one account's messages, folders or history.
static NSArray *TGAccountDefaultsKeys(void)
{
    return @[
        @"TGKeptDeletedMessageIds",
        @"TGIOS6SelectedDialogFilterId",
        @"Telegram_recentSearch_peers",
        @"autocompletion.recentHashtags.entered",
        @"autocompletion.recentHashtags.searchedBy",
        @"recentBots_v0",
        @"recentStickers_v0",
        @"recentGifs_v0",
        @"TG_stickerPacks",
        @"webSearchRecentQueries",
        @"webSearchRecentSelectedItems_v1",
        @"TG_inviteText"
    ];
}

static NSString *TGAccountKey(int accountId)
{
    return [NSString stringWithFormat:@"%d", accountId];
}

static void TGAccountSwapDefaults(NSUserDefaults *defaults, int fromId, int toId)
{
    NSMutableDictionary *saved = [NSMutableDictionary dictionaryWithDictionary:[defaults dictionaryForKey:TGAccountSavedDefaultsKey]];
    NSDictionary *incoming = [saved objectForKey:TGAccountKey(toId)];
    NSMutableDictionary *outgoing = [NSMutableDictionary dictionary];
    
    for (NSString *key in TGAccountDefaultsKeys())
    {
        id value = [defaults objectForKey:key];
        if (value != nil)
            [outgoing setObject:value forKey:key];
        
        if ([incoming objectForKey:key] != nil)
            [defaults setObject:[incoming objectForKey:key] forKey:key];
        else
            [defaults removeObjectForKey:key];
    }
    
    [saved setObject:outgoing forKey:TGAccountKey(fromId)];
    [saved removeObjectForKey:TGAccountKey(toId)];
    [defaults setObject:saved forKey:TGAccountSavedDefaultsKey];
}

// Drops logged out accounts and unfinished logins that are not in use.
static void TGAccountRemoveEmpty(NSUserDefaults *defaults, int currentId)
{
    NSMutableArray *kept = [NSMutableArray array];
    NSMutableDictionary *saved = [NSMutableDictionary dictionaryWithDictionary:[defaults dictionaryForKey:TGAccountSavedDefaultsKey]];
    
    for (NSDictionary *account in [defaults arrayForKey:TGAccountListKey])
    {
        int accountId = [[account objectForKey:@"id"] intValue];
        if (accountId == currentId || [[account objectForKey:@"userId"] intValue] != 0)
        {
            [kept addObject:account];
            continue;
        }
        
        [saved removeObjectForKey:TGAccountKey(accountId)];
        
        // The first account lives in the root folders, which must stay.
        if (accountId != 0)
        {
            NSSearchPathDirectory directories[] = { NSDocumentDirectory, NSCachesDirectory };
            for (int i = 0; i < 2; i++)
            {
                NSString *root = [NSSearchPathForDirectoriesInDomains(directories[i], NSUserDomainMask, true) objectAtIndex:0];
                NSString *path = [root stringByAppendingPathComponent:[NSString stringWithFormat:@"accounts/%d", accountId]];
                [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
            }
        }
    }
    
    if (kept.count != [[defaults arrayForKey:TGAccountListKey] count])
    {
        [defaults setObject:kept forKey:TGAccountListKey];
        [defaults setObject:saved forKey:TGAccountSavedDefaultsKey];
        [defaults synchronize];
    }
}

// Runs once, before any account data is opened.
static int TGAccountActivate(void)
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    int currentId = (int)[defaults integerForKey:TGAccountCurrentKey];
    
    NSNumber *pending = [defaults objectForKey:TGAccountPendingKey];
    if (pending != nil)
    {
        if ([pending intValue] != currentId)
        {
            TGAccountSwapDefaults(defaults, currentId, [pending intValue]);
            currentId = [pending intValue];
            [defaults setInteger:currentId forKey:TGAccountCurrentKey];
        }
        [defaults removeObjectForKey:TGAccountPendingKey];
        [defaults synchronize];
    }
    
    TGAccountRemoveEmpty(defaults, currentId);
    
    return currentId;
}

@implementation TGAccountStore

+ (int)currentAccountId
{
    static int currentId = 0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        currentId = TGAccountActivate();
    });
    return currentId;
}

+ (NSString *)directoryForRoot:(NSString *)root
{
    int accountId = [self currentAccountId];
    if (accountId == 0)
        return root;
    
    NSString *path = [root stringByAppendingPathComponent:[NSString stringWithFormat:@"accounts/%d", accountId]];
    [[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:true attributes:nil error:NULL];
    return path;
}

// Auth keychains must not share a system keychain entry between accounts.
+ (NSString *)keychainName:(NSString *)name
{
    int accountId = [self currentAccountId];
    return accountId == 0 ? name : [name stringByAppendingFormat:@"-account%d", accountId];
}

+ (void)recordCurrentAccountWithUserId:(int32_t)userId name:(NSString *)name phone:(NSString *)phone
{
    int currentId = [self currentAccountId];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSMutableArray *list = [NSMutableArray arrayWithArray:[defaults arrayForKey:TGAccountListKey]];
    NSDictionary *entry = @{@"id": @(currentId), @"userId": @(userId), @"name": name == nil ? @"" : name, @"phone": phone == nil ? @"" : phone};
    
    NSUInteger index = 0;
    for (; index < list.count; index++)
    {
        if ([[[list objectAtIndex:index] objectForKey:@"id"] intValue] == currentId)
            break;
    }
    
    if (index < list.count)
        [list replaceObjectAtIndex:index withObject:entry];
    else
        [list addObject:entry];
    
    [defaults setObject:list forKey:TGAccountListKey];
    [defaults synchronize];
}

+ (NSArray *)otherAccounts
{
    int currentId = [self currentAccountId];
    NSMutableArray *accounts = [NSMutableArray array];
    for (NSDictionary *account in [[NSUserDefaults standardUserDefaults] arrayForKey:TGAccountListKey])
    {
        if ([[account objectForKey:@"id"] intValue] != currentId && [[account objectForKey:@"userId"] intValue] != 0)
            [accounts addObject:account];
    }
    return accounts;
}

+ (bool)canAddAccount
{
    NSUInteger count = 0;
    for (NSDictionary *account in [[NSUserDefaults standardUserDefaults] arrayForKey:TGAccountListKey])
    {
        if ([[account objectForKey:@"userId"] intValue] != 0)
            count++;
    }
    return count < TGAccountLimit;
}

+ (int)newAccountId
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    // Ids are never reused, so a new account cannot pick up old files.
    int accountId = MAX((int)[defaults integerForKey:TGAccountLastIdKey], [self currentAccountId]) + 1;
    [defaults setInteger:accountId forKey:TGAccountLastIdKey];
    [defaults synchronize];
    return accountId;
}

+ (void)setPendingAccountId:(int)accountId
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:accountId forKey:TGAccountPendingKey];
    [defaults synchronize];
}

@end

@implementation TGAccountSwitcher

+ (void)recordCurrentAccount
{
    int32_t userId = TGTelegraphInstance.clientIsActivated ? TGTelegraphInstance.clientUserId : 0;
    TGUser *user = userId == 0 ? nil : [TGDatabaseInstance() loadUser:userId];
    [TGAccountStore recordCurrentAccountWithUserId:userId name:user.displayName phone:user.formattedPhoneNumber];
}

+ (void)presentFromController:(UIViewController *)controller allowAdding:(bool)allowAdding
{
    [self recordCurrentAccount];
    
    NSMutableArray *actions = [NSMutableArray array];
    for (NSDictionary *account in [TGAccountStore otherAccounts])
    {
        NSString *title = [account objectForKey:@"name"];
        if (title.length == 0)
            title = TGLocalized(@"Accounts.Unnamed");
        NSString *phone = [account objectForKey:@"phone"];
        if (phone.length != 0)
            title = [title stringByAppendingFormat:@" (%@)", phone];
        
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:title action:TGAccountKey([[account objectForKey:@"id"] intValue])]];
    }
    
    if (allowAdding && [TGAccountStore canAddAccount])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Accounts.Add") action:@"add"]];
    
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"Accounts.Title") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if (![action isEqualToString:@"cancel"])
            [TGAccountSwitcher confirmAction:action];
    } target:controller];
    [actionSheet showInView:controller.view];
}

+ (void)confirmAction:(NSString *)action
{
    bool adding = [action isEqualToString:@"add"];
    NSString *title = TGLocalized(adding ? @"Accounts.Add" : @"Accounts.Switch");
    NSString *message = TGLocalized(adding ? @"Accounts.AddMessage" : @"Accounts.SwitchMessage");
    
    [TGCustomAlertView presentAlertWithTitle:title message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.OK") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [TGAccountSwitcher switchToAccountId:adding ? [TGAccountStore newAccountId] : [action intValue]];
    }];
}

+ (void)switchToAccountId:(int)accountId
{
    [TGAppDelegateInstance saveSettings];
    [[TGUserDefaults standard] synchronize];
    [TGDatabaseInstance() dispatchOnDatabaseThread:^{} synchronous:true];
    [TGAccountStore setPendingAccountId:accountId];
    
    // An app cannot reopen itself; the notification is a one tap way back.
    UIApplication *application = [UIApplication sharedApplication];
    [application cancelAllLocalNotifications];
    [application setApplicationIconBadgeNumber:0];
    
    UILocalNotification *notification = [[UILocalNotification alloc] init];
    notification.fireDate = [NSDate dateWithTimeIntervalSinceNow:1.0];
    notification.alertBody = TGLocalized(@"Accounts.Notification");
    [application scheduleLocalNotification:notification];
    
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        _exit(0);
    });
}

@end
