#import <UIKit/UIKit.h>

#import "TGAppDelegate.h"
#import "TGApplication.h"

#import "TGDatabase.h"
#import "TGAccountStore.h"

int main(int argc, char *argv[])
{
    mainLaunchTimestamp = CFAbsoluteTimeGetCurrent();
    applicationStartupTimestamp = mainLaunchTimestamp;
    
    @autoreleasepool
    {
        // Applies a pending account switch before anything opens account data.
        [TGAccountStore currentAccountId];
        [TGDatabase setDatabaseName:@"tgdata"];
     
        return UIApplicationMain(argc, argv, @"TGApplication", @"TGAppDelegate");
    }
    
}
