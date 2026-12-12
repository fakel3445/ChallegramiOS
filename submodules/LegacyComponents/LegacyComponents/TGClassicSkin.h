#ifndef TGClassicSkin_h
#define TGClassicSkin_h

#import <UIKit/UIKit.h>

/*
 * Shared helpers for the classic iOS 6 skin.
 *
 * Implemented as static inline functions in a header so that both the
 * Telegraph application target and the LegacyComponents library can use them
 * without introducing a new cross-target dependency.
 *
 * User defaults used here:
 *
 *   TGClassicIOS6Style        - master switch, enables the iOS 6 chrome.
 *   TGClassicIOS6BlueStyle    - stock Telegram blue colour scheme instead of
 *                               the RedGram red one (blue bar, blue badges,
 *                               green outgoing bubbles, default buttons).
 *   TGRoundVideoRearCamera    - start round video messages with the rear camera.
 *
 * Artwork lookup order for the blue scheme is Resources/iOS6Theme, then
 * Resources/ClassicIOS6, then the flat Resources directory. The red scheme
 * keeps ClassicIOS6 first.
 */

#define TGClassicIOS6StyleKey @"TGClassicIOS6Style"
#define TGClassicIOS6BlueStyleKey @"TGClassicIOS6BlueStyle"
#define TGRoundVideoRearCameraKey @"TGRoundVideoRearCamera"
#define TGAnimatedStickersAutoplayKey @"TGAnimatedStickersAutoplay"

static inline bool TGClassicSkinEnabled(void)
{
    if (![[NSUserDefaults standardUserDefaults] boolForKey:TGClassicIOS6StyleKey])
        return false;

    // Mirrors +[TGPresentation classicIOS6StyleAvailable]: the iOS 6 chrome is
    // only emulated on iOS 6/7, so a flag left over from an OS upgrade must not
    // keep individual controls in classic mode while the rest of the app is
    // modern.
    static bool available = false;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        available = [[[UIDevice currentDevice] systemVersion] integerValue] < 8;
    });

    return available;
}

/*
 * Deliberately independent of the classic skin switch: the blue scheme also
 * works with the modern iOS 7 chrome, where it restores the stock Telegram
 * colours instead of the RedGram red ones.
 */
static inline bool TGClassicSkinUsesBlueScheme(void)
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:TGClassicIOS6BlueStyleKey];
}

static inline bool TGRoundVideoUsesRearCamera(void)
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:TGRoundVideoRearCameraKey];
}

/*
 * Play animated stickers as soon as they arrive. Defaults to true; turning it off
 * leaves the sticker as its still first frame, which costs no CPU on the oldest
 * hardware.
 */
static inline bool TGAnimatedStickersAutoplay(void)
{
    NSNumber *value = [[NSUserDefaults standardUserDefaults] objectForKey:TGAnimatedStickersAutoplayKey];
    return [value isKindOfClass:[NSNumber class]] ? value.boolValue : true;
}

static inline void TGSetAnimatedStickersAutoplay(bool autoplay)
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    [userDefaults setObject:@(autoplay) forKey:TGAnimatedStickersAutoplayKey];
    [userDefaults synchronize];
}

static inline void TGSetRoundVideoUsesRearCamera(bool useRearCamera)
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    [userDefaults setBool:useRearCamera forKey:TGRoundVideoRearCameraKey];
    [userDefaults synchronize];
}

#pragma mark - Artwork

/*
 * Strict variant: looks only inside the two theme directories and returns nil
 * when the asset is absent. Callers that fall back to their own drawn artwork
 * use this so a same-named modern asset in Resources cannot leak in.
 */
static inline UIImage *TGClassicSkinThemeImage(NSString *name)
{
    if (name.length == 0)
        return nil;

    NSString *baseName = [[name pathExtension] length] == 0 ? name : [name stringByDeletingPathExtension];

    bool retina = [UIScreen mainScreen].scale > 1.5f;

    NSArray *directories = TGClassicSkinUsesBlueScheme() ? @[@"iOS6Theme", @"ClassicIOS6"] : @[@"ClassicIOS6", @"iOS6Theme"];
    NSArray *candidates = retina ? @[[baseName stringByAppendingString:@"@2x"], baseName] : @[baseName, [baseName stringByAppendingString:@"@2x"]];

    for (NSString *directory in directories)
    {
        for (NSString *candidate in candidates)
        {
            NSString *path = [[NSBundle mainBundle] pathForResource:candidate ofType:@"png" inDirectory:directory];
            if (path.length == 0)
                continue;

            UIImage *image = [UIImage imageWithContentsOfFile:path];
            if (image == nil)
                continue;

            // Files inside the folder references carry an explicit @2x suffix,
            // so the scale factor has to be restored by hand.
            if ([candidate hasSuffix:@"@2x"] && image.CGImage != NULL && image.scale < 1.5f)
                image = [UIImage imageWithCGImage:image.CGImage scale:2.0f orientation:UIImageOrientationUp];

            return image;
        }
    }

    return nil;
}

/*
 * Loads a themed bitmap by name, honouring the current colour scheme and
 * falling back to the flat Resources directory when the image is missing from
 * both theme directories.
 */
static inline UIImage *TGClassicSkinImage(NSString *name)
{
    UIImage *image = TGClassicSkinThemeImage(name);
    if (image != nil)
        return image;

    NSString *baseName = [[name pathExtension] length] == 0 ? name : [name stringByDeletingPathExtension];
    return [UIImage imageNamed:[baseName stringByAppendingPathExtension:@"png"]];
}

#pragma mark - Colours

static inline UIColor *TGClassicSkinColor(uint32_t rgb, CGFloat alpha)
{
    return [[UIColor alloc] initWithRed:((rgb >> 16) & 0xff) / 255.0f
                                 green:((rgb >> 8) & 0xff) / 255.0f
                                  blue:(rgb & 0xff) / 255.0f
                                 alpha:alpha];
}

/* Top colour of the glossy navigation bar gradient. */
static inline UIColor *TGClassicSkinBarTopColor(void)
{
    return TGClassicSkinUsesBlueScheme() ? TGClassicSkinColor(0x5F8FC0, 1.0f) : TGClassicSkinColor(0xE63A3A, 1.0f);
}

/* Bottom colour of the glossy navigation bar gradient. */
static inline UIColor *TGClassicSkinBarBottomColor(void)
{
    return TGClassicSkinUsesBlueScheme() ? TGClassicSkinColor(0x28598C, 1.0f) : TGClassicSkinColor(0xC42727, 1.0f);
}

/* Hairline below the navigation bar. */
static inline UIColor *TGClassicSkinBarSeparatorColor(void)
{
    return TGClassicSkinUsesBlueScheme() ? TGClassicSkinColor(0x294768, 1.0f) : TGClassicSkinColor(0xC42727, 1.0f);
}

/* Text shadow behind navigation bar captions. */
static inline UIColor *TGClassicSkinBarShadowColor(void)
{
    return TGClassicSkinUsesBlueScheme() ? TGClassicSkinColor(0x203B58, 0.9f) : TGClassicSkinColor(0xE63A3A, 0.9f);
}

/* Accent used for tinted controls, links and selection. */
static inline UIColor *TGClassicSkinAccentColor(void)
{
    return TGClassicSkinUsesBlueScheme() ? TGClassicSkinColor(0x007EE5, 1.0f) : TGClassicSkinColor(0xCC0000, 1.0f);
}

/* Unread counters and other badges. */
static inline UIColor *TGClassicSkinBadgeColor(void)
{
    return TGClassicSkinUsesBlueScheme() ? TGClassicSkinColor(0x0F94F3, 1.0f) : TGClassicSkinColor(0xCC0000, 1.0f);
}

/* Pinned message / panel accent. */
static inline UIColor *TGClassicSkinPanelAccentColor(void)
{
    return TGClassicSkinUsesBlueScheme() ? TGClassicSkinColor(0x3B87C4, 1.0f) : TGClassicSkinColor(0xCC3333, 1.0f);
}

#endif /* TGClassicSkin_h */
