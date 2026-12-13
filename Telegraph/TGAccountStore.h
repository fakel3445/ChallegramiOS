#import <UIKit/UIKit.h>

/*
 * Several accounts on one device.
 *
 * Every account except the first keeps its database, auth keys and caches in
 * "accounts/<id>" below the usual folders; the first one stays where it always
 * was, so existing data needs no migration. The rest of the app assumes one
 * account per process, so switching records the choice, closes the app and
 * applies it on the next launch.
 */
@interface TGAccountStore : NSObject

+ (int)currentAccountId;
+ (NSString *)directoryForRoot:(NSString *)root;
+ (NSString *)keychainName:(NSString *)name;

+ (void)recordCurrentAccountWithUserId:(int32_t)userId name:(NSString *)name phone:(NSString *)phone;
// Logged in accounts other than the current one.
+ (NSArray *)otherAccounts;
+ (bool)canAddAccount;
+ (int)newAccountId;
+ (void)setPendingAccountId:(int)accountId;

@end

@interface TGAccountSwitcher : NSObject

+ (void)presentFromController:(UIViewController *)controller allowAdding:(bool)allowAdding;

@end
