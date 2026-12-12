#import <Foundation/Foundation.h>

@class TGProxyItem;
@class TGViewController;

@interface TGProxyBypassManager : NSObject

+ (void)setEnabled:(bool)enabled;
+ (bool)isEnabled;

+ (void)showServerSelectionFromController:(TGViewController *)parentController completion:(void (^)(NSString *selectedServer))completion;

+ (NSArray *)availableProxyServers;

@end
