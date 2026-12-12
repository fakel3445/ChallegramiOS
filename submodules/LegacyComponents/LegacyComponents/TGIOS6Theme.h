#ifndef TGIOS6Theme_h
#define TGIOS6Theme_h

#import <UIKit/UIKit.h>

/*
 * Shared description of the classic iOS 6 skin and of its colour variants.
 *
 * Implemented as static inline functions in a header so that both the
 * Telegraph application target and the LegacyComponents library can use them
 * without introducing a new cross-target dependency.
 *
 * User defaults used here:
 *
 *   TGClassicIOS6Style        - master switch, enables the iOS 6 chrome.
 *   TGIOS6ThemeVariant        - which artwork/colour set the iOS 6 chrome uses:
 *                               0 = Classic   (blue bar,      Resources/ClassicIOS6)
 *                               1 = RedGram   (red bar,       Resources/RedGram6Theme)
 *                               2 = Monochrome(black bar,     Resources/MonoChromeTheme)
 *                               3 = NightBlue (dark navy bar, Resources/BlueBlackTheme)
 *   TGIOS6ThemeConfigured     - set once the iOS 6 chrome has been enabled for
 *                               the first time, so that the first activation can
 *                               pick the documented defaults.
 *
 * The variant is not chosen by hand: it follows the colour theme selected in
 * Appearance, see +[TGPresentation syncIOS6ThemeVariantWithPallete:].
 *
 * Artwork lookup order depends on the variant. Every non-classic variant is an
 * overlay on top of the classic set: assets missing from its own directory are
 * taken from Resources/ClassicIOS6, and only then from the flat Resources
 * directory. That way a variant only has to ship the images it actually
 * recolours, and an empty variant directory degrades to the classic look
 * instead of breaking the chrome.
 */

/* Guarded: the legacy TGClassicSkin.h header declares the same key. */
#ifndef TGClassicIOS6StyleKey
#define TGClassicIOS6StyleKey @"TGClassicIOS6Style"
#endif
#define TGIOS6ThemeVariantKey @"TGIOS6ThemeVariant"
#define TGIOS6ThemeConfiguredKey @"TGIOS6ThemeConfigured"

typedef enum
{
    TGIOS6ThemeVariantClassic = 0,
    TGIOS6ThemeVariantRedGram = 1,
    TGIOS6ThemeVariantMonochrome = 2,
    TGIOS6ThemeVariantNightBlue = 3
} TGIOS6ThemeVariant;

static inline bool TGIOS6ThemeEnabled(void)
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:TGClassicIOS6StyleKey];
}

static inline TGIOS6ThemeVariant TGIOS6ThemeCurrentVariant(void)
{
    NSInteger value = [[NSUserDefaults standardUserDefaults] integerForKey:TGIOS6ThemeVariantKey];
    switch (value)
    {
        case TGIOS6ThemeVariantRedGram:
        case TGIOS6ThemeVariantMonochrome:
        case TGIOS6ThemeVariantNightBlue:
            return (TGIOS6ThemeVariant)value;
        default:
            return TGIOS6ThemeVariantClassic;
    }
}

static inline void TGIOS6ThemeSetCurrentVariant(TGIOS6ThemeVariant variant)
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if ([userDefaults integerForKey:TGIOS6ThemeVariantKey] == (NSInteger)variant)
        return;

    [userDefaults setInteger:(NSInteger)variant forKey:TGIOS6ThemeVariantKey];
    [userDefaults synchronize];
}

/*
 * True once the iOS 6 chrome has been switched on at least once. The first
 * activation picks the documented defaults (Classic artwork, blue bar) instead
 * of whatever palette happened to be selected before.
 */
static inline bool TGIOS6ThemeConfigured(void)
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:TGIOS6ThemeConfiguredKey];
}

static inline void TGIOS6ThemeSetConfigured(bool configured)
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    [userDefaults setBool:configured forKey:TGIOS6ThemeConfiguredKey];
    [userDefaults synchronize];
}

/* Directories the iOS 6 artwork is looked up in, in priority order. */
static inline NSArray *TGIOS6ThemeResourceDirectories(void)
{
    switch (TGIOS6ThemeCurrentVariant())
    {
        case TGIOS6ThemeVariantRedGram:
            return @[@"RedGram6Theme", @"ClassicIOS6", @"DayTheme"];
        case TGIOS6ThemeVariantMonochrome:
            return @[@"MonoChromeTheme", @"ClassicIOS6", @"DayTheme"];
        case TGIOS6ThemeVariantNightBlue:
            return @[@"BlueBlackTheme", @"ClassicIOS6", @"DayTheme"];
        default:
            // Classic (light) ships its own chrome artwork in ClassicIOS6 but not
            // the settings row glyphs; DayTheme carries the iOS 6 styled
            // Settings*Icon set, so it is appended as the fallback. It is last so
            // it only fills names ClassicIOS6 is missing.
            return @[@"ClassicIOS6", @"DayTheme"];
    }
}

/*
 * Strict variant: looks only inside the theme directories and returns nil when
 * the asset is absent, so a same-named modern asset in Resources cannot leak
 * into the classic chrome. Callers keep their own fallbacks.
 *
 * `name` may carry an extension and/or an explicit @2x/@3x suffix.
 */
static inline UIImage *TGIOS6ThemeImageNamed(NSString *name)
{
    if (name.length == 0)
        return nil;

    NSString *component = [name lastPathComponent];
    NSString *extension = component.pathExtension.length == 0 ? @"png" : component.pathExtension;
    NSString *baseName = [component stringByDeletingPathExtension];

    bool hasExplicitScale = [baseName rangeOfString:@"@2x"].location != NSNotFound || [baseName rangeOfString:@"@3x"].location != NSNotFound;
    bool retina = [UIScreen mainScreen].scale > 1.5f;

    NSArray *candidates = nil;
    if (hasExplicitScale)
        candidates = @[baseName];
    else if (retina)
        candidates = @[[baseName stringByAppendingString:@"@2x"], baseName];
    else
        candidates = @[baseName, [baseName stringByAppendingString:@"@2x"]];

    for (NSString *directory in TGIOS6ThemeResourceDirectories())
    {
        for (NSString *candidate in candidates)
        {
            NSString *path = [[NSBundle mainBundle] pathForResource:candidate ofType:extension inDirectory:directory];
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

#pragma mark - Colours

static inline UIColor *TGIOS6ThemeColor(uint32_t rgb, CGFloat alpha)
{
    return [[UIColor alloc] initWithRed:((rgb >> 16) & 0xff) / 255.0f
                                 green:((rgb >> 8) & 0xff) / 255.0f
                                  blue:(rgb & 0xff) / 255.0f
                                 alpha:alpha];
}

/*
 * Multiplies a colour's brightness, clamped to [0, 1].
 *
 * Deliberately self-contained instead of using -colorWithHueMultiplier:… from
 * TGPresentation.h: that category lives in the Telegraph target, and this header
 * is also compiled into LegacyComponents.
 */
static inline UIColor *TGIOS6ThemeShadeColor(UIColor *color, CGFloat brightnessMultiplier)
{
    CGFloat red = 0.0f, green = 0.0f, blue = 0.0f, alpha = 1.0f;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha])
    {
        CGFloat white = 0.0f;
        if (![color getWhite:&white alpha:&alpha])
            return color;
        red = green = blue = white;
    }

    return [[UIColor alloc] initWithRed:MAX(0.0f, MIN(1.0f, red * brightnessMultiplier))
                                 green:MAX(0.0f, MIN(1.0f, green * brightnessMultiplier))
                                  blue:MAX(0.0f, MIN(1.0f, blue * brightnessMultiplier))
                                 alpha:alpha];
}

/*
 * Per-variant colour table.
 *
 * One entry per variant keeps the bar, its buttons, the pinned-message panel and
 * the accents in step: adding a variant means adding a row here, not touching
 * call sites. `barTop`/`barBottom` are the glossy gradient, `separator` the
 * hairline under it, `shadow` the caption shadow, `subtitle` the second line in
 * the title view, `accent` tinted controls, and `panel` the pinned-message and
 * action-panel background.
 */
typedef struct
{
    uint32_t barTop;
    uint32_t barBottom;
    uint32_t separator;
    uint32_t shadow;
    uint32_t subtitle;
    uint32_t accent;
    uint32_t panel;
    uint32_t toolbarTop;
    uint32_t toolbarBottom;
    uint32_t toolbarField;
    uint32_t toolbarFieldBorder;
    uint32_t toolbarIcon;
    uint32_t tourBackground;
    uint32_t searchField;
    uint32_t searchFieldBorder;
    uint32_t searchText;
    uint32_t searchPlaceholder;
} TGIOS6ThemeColorSet;

static inline TGIOS6ThemeColorSet TGIOS6ThemeCurrentColorSet(void)
{
    switch (TGIOS6ThemeCurrentVariant())
    {
        case TGIOS6ThemeVariantRedGram:
        {
            TGIOS6ThemeColorSet set = {0xE63A3A, 0xC42727, 0xC42727, 0x8E1C1C, 0xf0d7d7, 0xCC0000, 0xD03030,
                                       0x2A1414, 0x140808, 0x1A0E0E, 0x40201F, 0xf0e0e0, 0x5C1E1E,
                                       0xFFFFFF, 0x8B1A1A, 0x000000, 0x8E8E93};
            return set;
        }
        case TGIOS6ThemeVariantMonochrome:
        {
            // Near-black bar with a soft gradient so the gloss stays readable.
            TGIOS6ThemeColorSet set = {0x3A3A3A, 0x0D0D0D, 0x000000, 0x000000, 0xc7c7c7, 0x8E8E93, 0x262626,
                                       0x1D1D1D, 0x080808, 0x111111, 0x303030, 0xf0f0f0, 0x1C1C1C,
                                       0xFFFFFF, 0x000000, 0x000000, 0x8E8E93};
            return set;
        }
        case TGIOS6ThemeVariantNightBlue:
        {
            TGIOS6ThemeColorSet set = {0x2C3E52, 0x141C26, 0x0E141B, 0x0A0F14, 0x9fb4c9, 0x4E9BD8, 0x1F2B38,
                                       0x18222E, 0x0A0E13, 0x101821, 0x2A3A4C, 0xdce6f0, 0x14202C,
                                       0xFFFFFF, 0x0A1218, 0x000000, 0x8E8E93};
            return set;
        }
        default:
        {
            /*
             * Classic (light) theme. The message bar and the search field are the
             * light brushed-metal surfaces of stock iOS 6, not the dark ones the
             * other variants use, so a white colour theme no longer gets a black
             * input bar.
             */
            TGIOS6ThemeColorSet set = {0x5F8FC0, 0x28598C, 0x294768, 0x203B58, 0xd7e4f0, 0x007EE5, 0x4A7BA8,
                                       0xF2F4F7, 0xC9CFD8, 0xFFFFFF, 0xA9B2BF, 0x2B3A4B, 0x1B3A5C,
                                       0xFFFFFF, 0x9AA5B2, 0x000000, 0x8E97A3};
            return set;
        }
    }
}

/* Top colour of the glossy navigation bar gradient. */
static inline UIColor *TGIOS6ThemeBarTopColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().barTop, 1.0f);
}

/* Bottom colour of the glossy navigation bar gradient. */
static inline UIColor *TGIOS6ThemeBarBottomColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().barBottom, 1.0f);
}

/* Hairline below the navigation bar. */
static inline UIColor *TGIOS6ThemeBarSeparatorColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().separator, 1.0f);
}

/* Text shadow behind navigation bar captions. */
static inline UIColor *TGIOS6ThemeBarShadowColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().shadow, 0.9f);
}

/* Subtitle colour used under the navigation bar title. */
static inline UIColor *TGIOS6ThemeBarSubtitleColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().subtitle, 1.0f);
}

/*
 * Background of the pinned-message bar and of the action panels that sit
 * directly under the navigation bar, so they read as part of the same chrome.
 */
static inline UIColor *TGIOS6ThemePanelColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().panel, 1.0f);
}

/* Accent used for tinted controls, links and selection. */
static inline UIColor *TGIOS6ThemeAccentColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().accent, 1.0f);
}

#pragma mark - Message input toolbar

/*
 * The message bar is a dark glossy toolbar in every variant, tinted towards the
 * bar colour so it reads as part of the same chrome instead of a stock black
 * strip.
 */
static inline UIColor *TGIOS6ThemeToolbarTopColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().toolbarTop, 1.0f);
}

static inline UIColor *TGIOS6ThemeToolbarBottomColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().toolbarBottom, 1.0f);
}

/* Flat fill for surfaces that sit next to the toolbar (custom keyboard, etc). */
static inline UIColor *TGIOS6ThemeToolbarColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().toolbarField, 1.0f);
}

/* Inset text field inside the toolbar. */
static inline UIColor *TGIOS6ThemeToolbarFieldColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().toolbarField, 1.0f);
}

static inline UIColor *TGIOS6ThemeToolbarFieldBorderColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().toolbarFieldBorder, 1.0f);
}

/* Icon and text colour on the toolbar. */
static inline UIColor *TGIOS6ThemeToolbarIconColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().toolbarIcon, 1.0f);
}

/* Backdrop behind the welcome tour, visible while the artwork loads. */
static inline UIColor *TGIOS6ThemeTourBackgroundColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().tourBackground, 1.0f);
}

#pragma mark - Search bar

/*
 * The search bar sits directly under the navigation bar, so its gradient reuses
 * the bar colours while the inset field stays a light surface with readable text.
 */
static inline UIColor *TGIOS6ThemeSearchFieldColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().searchField, 1.0f);
}

static inline UIColor *TGIOS6ThemeSearchFieldBorderColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().searchFieldBorder, 1.0f);
}

static inline UIColor *TGIOS6ThemeSearchTextColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().searchText, 1.0f);
}

static inline UIColor *TGIOS6ThemeSearchPlaceholderColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentColorSet().searchPlaceholder, 1.0f);
}

/*
 * Accent for controls that are drawn the same way with and without the iOS 6
 * chrome (search bars, segmented controls). When the chrome is off the stock
 * Telegram blue is used, so a stored FlowGram variant cannot tint the modern UI.
 */
static inline UIColor *TGIOS6ThemeControlAccentColor(void)
{
    return TGIOS6ThemeEnabled() ? TGIOS6ThemeAccentColor() : TGIOS6ThemeColor(0x007EE5, 1.0f);
}

/*
 * Tint handed to UIKit on iOS 6, where tintColor drives the real glossy
 * UIBarButtonItem artwork. White would render the native buttons as unfinished
 * white cut-outs, so the bar colour itself is used instead.
 */
static inline UIColor *TGIOS6ThemeNativeBarTintColor(void)
{
    return TGIOS6ThemeBarTopColor();
}

#pragma mark - Grouped tables

/*
 * Settings, profiles, contacts and every other list built on
 * TGCollectionMenuController are drawn as an iOS 6 grouped table: a tiled
 * backdrop, rounded white blocks made of the GroupedCell* artwork, bold cell
 * captions and embossed section headers.
 *
 * The modern chrome draws the same lists as full-width white rows separated by
 * hairlines, so the switch happens in TGCollectionItemView (background artwork
 * and content inset) and in the individual item views (fonts and colours).
 */

/* Side margin of a grouped block, matching the 300pt wide iOS 6 cell. */
static inline CGFloat TGIOS6ThemeGroupedInset(void)
{
    return 10.0f;
}

/* Extra content inset the grouped block adds on top of the modern 15pt one. */
static inline CGFloat TGIOS6ThemeGroupedContentInset(void)
{
    // Legacy cells place their caption 11pt inside a block that is itself inset
    // by 10pt, so the caption sits at 21pt. The modern item views already start
    // at 15pt.
    return TGIOS6ThemeGroupedInset() - 4.0f;
}

typedef struct
{
    uint32_t background;    /* tiled backdrop behind the blocks */
    uint32_t cellText;      /* primary caption */
    uint32_t cellVariant;   /* right hand value */
    uint32_t cellAccent;    /* actions and links */
    uint32_t cellSeparator; /* fallback hairline when artwork is missing */
    uint32_t headerText;    /* section header caption */
    uint32_t headerShadow;  /* emboss under the header caption */
    uint32_t footerText;    /* section footer caption */
    uint32_t footerShadow;
} TGIOS6ThemeGroupedColorSet;

/*
 * True for the variants whose colour theme is dark. Only the classic variant
 * ships genuinely light grouped artwork; the dark variants reuse the same white
 * GroupedCell* bitmaps, so their blocks have to be recoloured at runtime, see
 * TGIOS6ThemeGroupedCellImage.
 */
static inline bool TGIOS6ThemeGroupedIsDark(void)
{
    switch (TGIOS6ThemeCurrentVariant())
    {
        case TGIOS6ThemeVariantRedGram:
        case TGIOS6ThemeVariantMonochrome:
        case TGIOS6ThemeVariantNightBlue:
            return true;
        default:
            return false;
    }
}

/*
 * True when the rounded GroupedCell* artwork is used for the rows.
 *
 * Only the light classic variant ships artwork that matches its palette. The dark
 * variants reuse the same white bitmaps, and recolouring them at runtime never
 * looked right: the shading and the anti-aliased corners are baked for a white
 * fill, so a dark block came out with pale rims and corners that read as square.
 * Those variants therefore keep the flat palette fill with hairline separators,
 * and only the iOS 6 typography is applied - see TGCollectionItemView.
 */
static inline bool TGIOS6ThemeGroupedArtworkEnabled(void)
{
    return TGIOS6ThemeEnabled() && !TGIOS6ThemeGroupedIsDark();
}

/*
 * True when the iOS 6 grouped *layout* is used: rounded blocks inset from the
 * screen edges, content shifted in to match, and an inter-row hairline.
 *
 * This is on for every iOS 6 variant, dark ones included. The light classic
 * variant fills those blocks with the GroupedCell* bitmaps
 * (TGIOS6ThemeGroupedArtworkEnabled); the dark variants, whose white bitmaps
 * never recoloured cleanly, draw the same rounded blocks with a flat palette
 * fill instead. Either way the row is a rounded, inset iOS 6 block rather than a
 * full-width modern row.
 */
static inline bool TGIOS6ThemeGroupedLayoutEnabled(void)
{
    return TGIOS6ThemeEnabled();
}

/* Corner radius of a drawn (flat) grouped block, matching the iOS 6 artwork. */
static inline CGFloat TGIOS6ThemeGroupedCornerRadius(void)
{
    return 8.0f;
}


static inline TGIOS6ThemeGroupedColorSet TGIOS6ThemeCurrentGroupedColorSet(void)
{
    switch (TGIOS6ThemeCurrentVariant())
    {
        case TGIOS6ThemeVariantRedGram:
        {
            TGIOS6ThemeGroupedColorSet set = {0x1C1416, 0xf0e0e0, 0xE58080, 0xE58080, 0x3A2A2A,
                                              0xd8b8b8, 0x000000, 0xc9a8a8, 0x000000};
            return set;
        }
        case TGIOS6ThemeVariantMonochrome:
        {
            TGIOS6ThemeGroupedColorSet set = {0x131313, 0xf0f0f0, 0xa8a8a8, 0xb4b4b4, 0x333333,
                                              0xc7c7c7, 0x000000, 0xa0a0a0, 0x000000};
            return set;
        }
        case TGIOS6ThemeVariantNightBlue:
        {
            TGIOS6ThemeGroupedColorSet set = {0x121A24, 0xdce6f0, 0x6FA8D8, 0x6FA8D8, 0x2A3846,
                                              0x9fb4c9, 0x000000, 0x8298ad, 0x000000};
            return set;
        }
        default:
        {
            /*
             * Stock iOS 6: the #c9d1db tiled backdrop of SettingsBackground.png,
             * black captions, the #356596 blue value labels of
             * TGVariantMenuItemCell and headers embossed with white.
             */
            TGIOS6ThemeGroupedColorSet set = {0xC9D1DB, 0x000000, 0x356596, 0x356596, 0xDFE3E8,
                                              0x4C566C, 0xFFFFFF, 0x4C566C, 0xFFFFFF};
            return set;
        }
    }
}

static inline UIColor *TGIOS6ThemeGroupedBackgroundColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().background, 1.0f);
}

/*
 * Tiled backdrop of a grouped table, i.e. the legacy SettingsBackground bitmap
 * repeated over the screen. Falls back to the flat colour when the variant
 * ships no artwork.
 *
 * The asset is 1x in the dark variants, so it is not rescaled: -colorWithPatternImage
 * tiles in points and a subtle noise texture reads the same either way.
 */
static inline UIColor *TGIOS6ThemeGroupedBackgroundPatternColor(void)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });

    NSNumber *key = @((int)TGIOS6ThemeCurrentVariant());

    @synchronized (cache)
    {
        UIColor *cached = cache[key];
        if (cached != nil)
            return cached;

        UIImage *image = TGIOS6ThemeImageNamed(@"SettingsBackground");
        UIColor *color = image != nil ? [UIColor colorWithPatternImage:image] : TGIOS6ThemeGroupedBackgroundColor();
        cache[key] = color;
        return color;
    }
}

static inline UIColor *TGIOS6ThemeGroupedCellTextColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().cellText, 1.0f);
}

static inline UIColor *TGIOS6ThemeGroupedCellVariantColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().cellVariant, 1.0f);
}

static inline UIColor *TGIOS6ThemeGroupedCellAccentColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().cellAccent, 1.0f);
}

static inline UIColor *TGIOS6ThemeGroupedSeparatorColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().cellSeparator, 1.0f);
}

static inline UIColor *TGIOS6ThemeGroupedHeaderTextColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().headerText, 1.0f);
}

static inline UIColor *TGIOS6ThemeGroupedHeaderShadowColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().headerShadow, 0.7f);
}

static inline UIColor *TGIOS6ThemeGroupedFooterTextColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().footerText, 1.0f);
}

static inline UIColor *TGIOS6ThemeGroupedFooterShadowColor(void)
{
    return TGIOS6ThemeColor(TGIOS6ThemeCurrentGroupedColorSet().footerShadow, 0.7f);
}

/* Emboss offset of grouped header and footer captions. */
static inline CGSize TGIOS6ThemeGroupedCaptionShadowOffset(void)
{
    return CGSizeMake(0.0f, 1.0f);
}

typedef enum
{
    TGIOS6ThemeGroupedCellPositionSingle = 0,
    TGIOS6ThemeGroupedCellPositionTop,
    TGIOS6ThemeGroupedCellPositionMiddle,
    TGIOS6ThemeGroupedCellPositionBottom
} TGIOS6ThemeGroupedCellPosition;

/*
 * Resizable grouped block artwork. The assets carry the rounded corners, the
 * side borders and the inter-row hairline, so a cell only has to pick the piece
 * that matches its position and stretch it over its own bounds.
 *
 * The stretchable caps are taken from the centre of the image the way
 * TGInterfaceAssets did on iOS 6, which keeps both the corner radius and the
 * one pixel borders intact at any row height.
 */
static inline UIImage *TGIOS6ThemeGroupedCellImage(TGIOS6ThemeGroupedCellPosition position, bool highlighted)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });

    NSString *name = nil;
    switch (position)
    {
        case TGIOS6ThemeGroupedCellPositionTop:
            name = @"GroupedCellTop";
            break;
        case TGIOS6ThemeGroupedCellPositionMiddle:
            name = @"GroupedCellMiddle";
            break;
        case TGIOS6ThemeGroupedCellPositionBottom:
            name = @"GroupedCellBottom";
            break;
        default:
            name = @"GroupedCellSingle";
            break;
    }

    if (highlighted)
        name = [name stringByAppendingString:@"_Selected"];

    // The artwork is per variant, so the cache has to be keyed by variant too.
    NSString *key = [[NSString alloc] initWithFormat:@"%d_%@", (int)TGIOS6ThemeCurrentVariant(), name];

    @synchronized (cache)
    {
        UIImage *cached = cache[key];
        if (cached != nil)
            return cached;

        UIImage *rawImage = TGIOS6ThemeImageNamed(name);
        if (rawImage == nil)
            return nil;

        CGFloat leftCap = floor(rawImage.size.width / 2.0f);
        CGFloat topCap = floor(rawImage.size.height / 2.0f);

        UIImage *image = nil;
        if ([rawImage respondsToSelector:@selector(resizableImageWithCapInsets:resizingMode:)])
            image = [rawImage resizableImageWithCapInsets:UIEdgeInsetsMake(topCap, leftCap, rawImage.size.height - topCap - 1.0f, rawImage.size.width - leftCap - 1.0f) resizingMode:UIImageResizingModeStretch];
        else
            image = [rawImage stretchableImageWithLeftCapWidth:(int)leftCap topCapHeight:(int)topCap];

        if (image == nil)
            return nil;

        cache[key] = image;
        return image;
    }
}

/* Disclosure chevron of the grouped cells, nil when the variant ships none. */
static inline UIImage *TGIOS6ThemeGroupedDisclosureImage(bool highlighted)
{
    return TGIOS6ThemeImageNamed(highlighted ? @"MenuDisclosureIndicator_Highlighted" : @"MenuDisclosureIndicator");
}

#pragma mark - Alerts

/*
 * iOS 6 alerts are a dark glossy rounded panel with white embossed captions and
 * separate glossy buttons, not the flat white sheet with hairline dividers that
 * iOS 7 introduced. TGCallAlertView draws every alert in the app, so switching
 * it here covers all of them.
 */

/* Corner radius of the alert panel. */
static inline CGFloat TGIOS6ThemeAlertCornerRadius(void)
{
    return 8.0f;
}

/* Margin between the panel edge and its buttons. */
static inline CGFloat TGIOS6ThemeAlertButtonInset(void)
{
    return 10.0f;
}

/* Gap between two side by side buttons. */
static inline CGFloat TGIOS6ThemeAlertButtonSpacing(void)
{
    return 8.0f;
}

static inline UIColor *TGIOS6ThemeAlertTopColor(void)
{
    // Slightly lighter than the bar so the panel reads as raised over the dim.
    return TGIOS6ThemeShadeColor(TGIOS6ThemePanelColor(), 1.35f);
}

static inline UIColor *TGIOS6ThemeAlertBottomColor(void)
{
    return TGIOS6ThemeShadeColor(TGIOS6ThemePanelColor(), 0.72f);
}

static inline UIColor *TGIOS6ThemeAlertBorderColor(void)
{
    return TGIOS6ThemeColor(0xFFFFFF, 0.35f);
}

static inline UIColor *TGIOS6ThemeAlertTextColor(void)
{
    return [UIColor whiteColor];
}

static inline UIColor *TGIOS6ThemeAlertTextShadowColor(void)
{
    return TGIOS6ThemeColor(0x000000, 0.55f);
}

static inline CGSize TGIOS6ThemeAlertTextShadowOffset(void)
{
    return CGSizeMake(0.0f, -1.0f);
}

/*
 * Glossy alert button artwork. `MenuGrayButton` is the neutral button and
 * `MenuRedButton` the destructive one; the highlighted variants are the blue
 * pressed state of stock iOS 6.
 */
static inline UIImage *TGIOS6ThemeAlertButtonImage(bool destructive, bool highlighted)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });

    NSString *name = destructive ? @"MenuRedButton" : @"MenuGrayButton";
    if (highlighted)
        name = [name stringByAppendingString:@"_Highlighted"];

    NSString *key = [[NSString alloc] initWithFormat:@"%d_%@", (int)TGIOS6ThemeCurrentVariant(), name];

    @synchronized (cache)
    {
        UIImage *cached = cache[key];
        if (cached != nil)
            return cached;

        UIImage *rawImage = TGIOS6ThemeImageNamed(name);
        if (rawImage == nil)
            return nil;

        CGFloat leftCap = floor(rawImage.size.width / 2.0f);
        CGFloat topCap = floor(rawImage.size.height / 2.0f);

        UIImage *image = nil;
        if ([rawImage respondsToSelector:@selector(resizableImageWithCapInsets:resizingMode:)])
            image = [rawImage resizableImageWithCapInsets:UIEdgeInsetsMake(topCap, leftCap, rawImage.size.height - topCap - 1.0f, rawImage.size.width - leftCap - 1.0f) resizingMode:UIImageResizingModeStretch];
        else
            image = [rawImage stretchableImageWithLeftCapWidth:(int)leftCap topCapHeight:(int)topCap];

        if (image == nil)
            return nil;

        cache[key] = image;
        return image;
    }
}

#endif /* TGIOS6Theme_h */
