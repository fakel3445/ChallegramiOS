#import "TGRedGramPresentationPallete.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

@implementation TGRedGramPresentationPallete

/*
 * Inherits every dark surface from the night palette and overrides only what the
 * accent drives, so the theme reads as "black with red" instead of a light theme
 * with red details.
 */

- (UIColor *)accentColor
{
    return UIColorRGB(0xe03131);
}

- (UIColor *)maybeAccentColor
{
    return [self accentColor];
}

- (UIColor *)linkColor
{
    return UIColorRGB(0xf06565);
}

- (UIColor *)dialogChecksColor
{
    return [self accentColor];
}

- (UIColor *)chatChecksColor
{
    return [self accentColor];
}

- (UIColor *)dialogBadgeColor
{
    return [self accentColor];
}

- (UIColor *)navigationBadgeColor
{
    return [self accentColor];
}

- (UIColor *)tabBadgeColor
{
    return [self accentColor];
}

- (UIColor *)tabActiveIconColor
{
    return [self accentColor];
}

- (UIColor *)navigationSpinnerColor
{
    return [self accentColor];
}

- (UIColor *)collectionMenuAccentColor
{
    return [self accentColor];
}

- (UIColor *)collectionMenuBadgeColor
{
    return [self accentColor];
}

- (UIColor *)menuAccentColor
{
    return [self accentColor];
}

- (UIColor *)menuLinkColor
{
    return [self linkColor];
}

- (UIColor *)checkButtonBackgroundColor
{
    return [self accentColor];
}

- (UIColor *)checkButtonBlueColor
{
    return [self accentColor];
}

- (UIColor *)locationAccentColor
{
    return [self accentColor];
}

/* Outgoing bubbles pick up the accent so the chat itself reads as red-on-black. */
- (UIColor *)chatOutgoingBubbleColor
{
    return UIColorRGB(0x5a1f1f);
}

- (UIColor *)chatOutgoingBubbleBorderColor
{
    return [self chatOutgoingBubbleColor];
}

- (UIColor *)chatOutgoingAccentColor
{
    return UIColorRGB(0xf58787);
}

- (UIColor *)chatOutgoingLineColor
{
    return [self chatOutgoingAccentColor];
}

- (UIColor *)chatIncomingAccentColor
{
    return [self accentColor];
}

- (UIColor *)chatIncomingLineColor
{
    return [self accentColor];
}

- (UIColor *)chatInputSendButtonColor
{
    return [self accentColor];
}

- (UIColor *)chatInputRecordingColor
{
    return [self accentColor];
}

@end
