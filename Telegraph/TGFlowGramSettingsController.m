#import "TGFlowGramSettingsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGClassicSkin.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGButtonCollectionItem.h"

#import "TGDeletedMessageKeeper.h"
#import "TGUserBadgeManager.h"
#import "TGStickersSignals.h"
#import "TGProxySignals.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

@interface TGFlowGramSettingsController ()
{
    TGSwitchCollectionItem *_rearCameraItem;
    TGSwitchCollectionItem *_keepDeletedMessagesItem;
    TGSwitchCollectionItem *_badgesEnabledItem;
    TGSwitchCollectionItem *_stickerAutoplayItem;
    TGSwitchCollectionItem *_2xProxyEnabledItem;
    TGButtonCollectionItem *_downloadAllStickersItem;
    TGButtonCollectionItem *_2xProxyServerItem;
}
@end

@implementation TGFlowGramSettingsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];

        [self setTitleText:TGLocalized(@"FlowGram.Title")];
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];

        // 2xProxy.
        _2xProxyEnabledItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.2xProxyToggle") isOn:[TGProxySignals is2xProxyEnabled]];
        _2xProxyEnabledItem.interfaceHandle = _actionHandle;

        _2xProxyServerItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.2xProxyManage") action:@selector(_2xProxyServerPressed)];

        TGCollectionMenuSection *proxySection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.2xProxyTitle")],
            _2xProxyEnabledItem,
            _2xProxyServerItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"FlowGram.2xProxyHelp")]
        ]];
        [self.menuSections addSection:proxySection];

        // Round video messages.
        _rearCameraItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.RoundVideoRearCamera") isOn:TGRoundVideoUsesRearCamera()];
        _rearCameraItem.interfaceHandle = _actionHandle;

        TGCollectionMenuSection *cameraSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.RoundVideoTitle")],
            _rearCameraItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"FlowGram.RoundVideoRearCameraHelp")]
        ]];
        [self.menuSections addSection:cameraSection];

        // Animated stickers.
        _stickerAutoplayItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.AnimatedStickersAutoplay") isOn:TGAnimatedStickersAutoplay()];
        _stickerAutoplayItem.interfaceHandle = _actionHandle;

        _downloadAllStickersItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.DownloadAllStickers") action:@selector(downloadAllStickersPressed)];

        TGCollectionMenuSection *stickerSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.StickersTitle")],
            _stickerAutoplayItem,
            _downloadAllStickersItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"FlowGram.AnimatedStickersAutoplayHelp")]
        ]];
        [self.menuSections addSection:stickerSection];

        // Messages other participants delete.
        _keepDeletedMessagesItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"ChatSettings.KeepDeletedMessages") isOn:[TGDeletedMessageKeeper enabled]];
        _keepDeletedMessagesItem.interfaceHandle = _actionHandle;

        TGCollectionMenuSection *historySection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.HistoryTitle")],
            _keepDeletedMessagesItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"ChatSettings.KeepDeletedMessagesHelp")]
        ]];
        [self.menuSections addSection:historySection];

        // Custom badges.
        _badgesEnabledItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.ShowBadges") isOn:[TGUserBadgeManager instance].badgesEnabled];
        _badgesEnabledItem.interfaceHandle = _actionHandle;

        TGCollectionMenuSection *badgeSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"FlowGram.BadgesTitle")],
            _badgesEnabledItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"FlowGram.ShowBadgesHelp")]
        ]];
        [self.menuSections addSection:badgeSection];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
}

#pragma mark -

- (void)_2xProxyServerPressed
{
    if (![TGProxySignals is2xProxyEnabled])
        return;

    [TGProxySignals showServerSelectionFromController:self completion:^(NSString *selectedServer)
    {
        if (selectedServer != nil)
        {
            [_2xProxyServerItem setTitle:[[NSString alloc] initWithFormat:TGLocalized(@"FlowGram.2xProxyServerFormat"), selectedServer]];
            [self.collectionView reloadData];
        }
    }];
}

- (void)downloadAllStickersPressed
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];

    // The manager reports progress on the main thread; the window is just a
    // spinner, so it is dismissed on completion regardless of how many failed.
    [TGStickersSignals preloadAllStickerDocumentsWithProgress:nil completion:^
    {
        [progressWindow dismissWithSuccess];
    }];
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if (![action isEqualToString:@"switchItemChanged"])
        return;

    TGSwitchCollectionItem *switchItem = options[@"item"];

    if (switchItem == _rearCameraItem)
    {
        TGSetRoundVideoUsesRearCamera(switchItem.isOn);
    }
    else if (switchItem == _keepDeletedMessagesItem)
    {
        [TGDeletedMessageKeeper setEnabled:switchItem.isOn];
    }
    else if (switchItem == _stickerAutoplayItem)
    {
        TGSetAnimatedStickersAutoplay(switchItem.isOn);
    }
    else if (switchItem == _badgesEnabledItem)
    {
        [TGUserBadgeManager instance].badgesEnabled = switchItem.isOn;
    }
    else if (switchItem == _2xProxyEnabledItem)
    {
        [TGProxySignals set2xProxyEnabled:switchItem.isOn];
    }
}

@end
