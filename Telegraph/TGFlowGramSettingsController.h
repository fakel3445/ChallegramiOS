#import "TGCollectionMenuController.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASWatcher.h"

/*
 * FlowGram-specific settings.
 *
 * Everything this fork adds on top of stock Telegram lives here instead of being
 * scattered through the standard screens: round-video camera choice, keeping
 * messages other people delete, and the custom badge service.
 */
@interface TGFlowGramSettingsController : TGCollectionMenuController <ASWatcher>

@property (nonatomic, strong) ASHandle *actionHandle;

@end
