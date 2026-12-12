#import "TGClassicTourController.h"

#import "TGPresentation.h"
#import "TGLoginPhoneController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFont.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGIOS6Theme.h"

/*
 * Tour.bundle candidates, in priority order for the active theme.
 *
 * Each colour variant ships its own Resources/<Theme>/Tour.bundle, so the tour
 * artwork follows the selected theme. Previously only the flat Resources/Tour.bundle
 * was ever loaded, which is why icons replaced inside a theme's Tour.bundle never
 * showed up.
 *
 *   Classic / Day  -> DayTheme, then ClassicIOS6
 *   RedGram        -> RedGram6Theme, then ClassicIOS6, then DayTheme
 *   Monochrome     -> MonoChromeTheme, then ClassicIOS6, then DayTheme
 *   NightBlue      -> BlueBlackTheme, then ClassicIOS6, then DayTheme
 *
 * The flat Resources/Tour.bundle is always the last fallback, and the mainBundle
 * root after that, so a theme only has to ship the images it actually changes.
 */
static NSArray *TGTourThemeDirectories(void)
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
            return @[@"DayTheme", @"ClassicIOS6"];
    }
}

static NSArray *TGTourBundles(void)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });

    // Keyed by variant, because the directory order depends on it.
    NSNumber *key = @((int)TGIOS6ThemeCurrentVariant());

    @synchronized (cache)
    {
        NSArray *cached = cache[key];
        if (cached != nil)
            return cached;

        NSMutableArray *bundles = [[NSMutableArray alloc] init];

        for (NSString *directory in TGTourThemeDirectories())
        {
            NSString *path = [[NSBundle mainBundle] pathForResource:@"Tour" ofType:@"bundle" inDirectory:directory];
            NSBundle *bundle = path.length != 0 ? [NSBundle bundleWithPath:path] : nil;
            if (bundle != nil)
                [bundles addObject:bundle];
        }

        // Flat Resources/Tour.bundle, always packaged, as the final fallback.
        NSString *flatPath = [[NSBundle mainBundle] pathForResource:@"Tour" ofType:@"bundle"];
        NSBundle *flatBundle = flatPath.length != 0 ? [NSBundle bundleWithPath:flatPath] : nil;
        if (flatBundle != nil)
            [bundles addObject:flatBundle];

        cache[key] = bundles;
        return bundles;
    }
}

static UIImage *TGTourImage(NSString *name, NSString *extension)
{
    bool retina = [UIScreen mainScreen].scale > 1.5f;

    NSArray *candidates = retina ? @[[name stringByAppendingString:@"@2x"], name] : @[name, [name stringByAppendingString:@"@2x"]];

    // Try every candidate name in each themed bundle in turn, then the app bundle
    // root, so a theme override wins over the shared flat artwork.
    NSMutableArray *searchBundles = [[NSMutableArray alloc] initWithArray:TGTourBundles()];
    [searchBundles addObject:[NSBundle mainBundle]];

    for (NSBundle *bundle in searchBundles)
    {
        for (NSString *candidate in candidates)
        {
            NSString *path = [bundle pathForResource:candidate ofType:extension];
            if (path.length == 0)
                continue;

            UIImage *image = [UIImage imageWithContentsOfFile:path];
            if (image == nil)
                continue;

            // Files are stored with an explicit @2x suffix inside the bundle, so
            // the scale has to be restored manually when loading them by path.
            if ([candidate hasSuffix:@"@2x"] && image.CGImage != NULL && image.scale < 1.5f)
                image = [UIImage imageWithCGImage:image.CGImage scale:2.0f orientation:UIImageOrientationUp];

            return image;
        }
    }

    return nil;
}

static UIFont *TGTourFont(NSString *name, CGFloat size, bool bold)
{
    UIFont *font = [UIFont fontWithName:name size:size];
    if (font != nil)
        return font;

    return bold ? TGBoldSystemFontOfSize(size) : TGSystemFontOfSize(size);
}

static NSAttributedString *TGTourAttributedDescription(NSString *text, CGFloat fontSize)
{
    NSMutableArray *boldRanges = [[NSMutableArray alloc] init];
    NSMutableString *cleanText = [[NSMutableString alloc] initWithString:text == nil ? @"" : text];

    while (true)
    {
        NSRange startRange = [cleanText rangeOfString:@"**"];
        if (startRange.location == NSNotFound)
            break;

        [cleanText deleteCharactersInRange:startRange];

        NSRange endRange = [cleanText rangeOfString:@"**"];
        if (endRange.location == NSNotFound)
            break;

        [cleanText deleteCharactersInRange:endRange];

        [boldRanges addObject:[NSValue valueWithRange:NSMakeRange(startRange.location, endRange.location - startRange.location)]];
    }

    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.lineSpacing = 2.0f;
    style.lineBreakMode = NSLineBreakByWordWrapping;
    style.alignment = NSTextAlignmentCenter;

    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithString:cleanText];
    [result addAttributes:@{ NSFontAttributeName: TGTourFont(@"HelveticaNeue", fontSize, false),
                             NSForegroundColorAttributeName: [UIColor whiteColor],
                             NSParagraphStyleAttributeName: style }
                   range:NSMakeRange(0, result.length)];

    UIFont *boldFont = TGTourFont(@"HelveticaNeue-Bold", fontSize, true);
    for (NSValue *value in boldRanges)
    {
        NSRange range = value.rangeValue;
        if (range.location + range.length > result.length)
            continue;

        [result addAttribute:NSFontAttributeName value:boldFont range:range];
    }

    return result;
}


#pragma mark -

@interface TGClassicTourPageView : UIView
{
    UIImageView *_panelView;
    UIImageView *_iconView;
    UILabel *_headlineLabel;
    UILabel *_descriptionLabel;
}

@property (nonatomic, strong) UIImage *icon;
@property (nonatomic, strong) NSString *headline;
@property (nonatomic, strong) NSString *text;

@end

@implementation TGClassicTourPageView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = false;

        UIImage *panelImage = TGTourImage(@"TourContentBackground", @"png");
        if (panelImage != nil)
            panelImage = [panelImage stretchableImageWithLeftCapWidth:(int)(panelImage.size.width / 2.0f) topCapHeight:(int)(panelImage.size.height / 2.0f)];

        _panelView = [[UIImageView alloc] initWithImage:panelImage];
        if (panelImage == nil)
        {
            // No artwork in the bundle: fall back to a translucent panel tinted
            // towards the active theme rather than a flat grey-black box.
            _panelView.backgroundColor = [TGIOS6ThemeTourBackgroundColor() colorWithAlphaComponent:0.72f];
            _panelView.layer.cornerRadius = 12.0f;
        }
        [self addSubview:_panelView];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_iconView];

        _headlineLabel = [[UILabel alloc] init];
        _headlineLabel.backgroundColor = [UIColor clearColor];
        _headlineLabel.opaque = false;
        _headlineLabel.textColor = [UIColor whiteColor];
        _headlineLabel.textAlignment = NSTextAlignmentCenter;
        _headlineLabel.shadowColor = UIColorRGBA(0x000000, 0.5f);
        _headlineLabel.shadowOffset = CGSizeMake(0.0f, 1.0f);
        [self addSubview:_headlineLabel];

        _descriptionLabel = [[UILabel alloc] init];
        _descriptionLabel.backgroundColor = [UIColor clearColor];
        _descriptionLabel.opaque = false;
        _descriptionLabel.numberOfLines = 0;
        _descriptionLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_descriptionLabel];
    }
    return self;
}

- (void)setIcon:(UIImage *)icon
{
    _icon = icon;
    _iconView.image = icon;
}

- (void)setHeadline:(NSString *)headline
{
    _headline = headline;
    _headlineLabel.text = headline;
    [self setNeedsLayout];
}

- (void)setText:(NSString *)text
{
    _text = text;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    if (size.width < FLT_EPSILON || size.height < FLT_EPSILON)
        return;

    bool isPad = TGIsPad();
    bool compact = size.height < 380.0f;

    CGFloat headlineFontSize = isPad ? 40.0f : (compact ? 28.0f : 32.0f);
    CGFloat descriptionFontSize = isPad ? 19.0f : (compact ? 13.0f : 14.0f);

    _headlineLabel.font = TGTourFont(@"HelveticaNeue-Light", headlineFontSize, false);
    _descriptionLabel.attributedText = TGTourAttributedDescription(_text, descriptionFontSize);

    CGFloat panelInset = isPad ? 40.0f : 10.0f;
    CGRect panelFrame = CGRectMake(panelInset, 0.0f, size.width - panelInset * 2.0f, size.height);
    _panelView.frame = panelFrame;

    CGFloat contentInset = isPad ? 24.0f : 14.0f;
    CGFloat contentWidth = panelFrame.size.width - contentInset * 2.0f;

    CGFloat headlineHeight = CGCeil(headlineFontSize * 1.25f);
    CGSize descriptionSize = [_descriptionLabel sizeThatFits:CGSizeMake(contentWidth, size.height)];
    CGFloat descriptionHeight = CGCeil(MIN(descriptionSize.height, size.height / 2.0f));

    CGFloat textBlockHeight = headlineHeight + 4.0f + descriptionHeight;
    CGFloat iconHeight = MAX(0.0f, panelFrame.size.height - contentInset * 2.0f - textBlockHeight - 8.0f);

    CGFloat iconY = panelFrame.origin.y + contentInset;
    _iconView.frame = CGRectMake(panelFrame.origin.x + contentInset, iconY, contentWidth, iconHeight);

    CGFloat headlineY = iconY + iconHeight + 8.0f;
    _headlineLabel.frame = CGRectMake(panelFrame.origin.x + contentInset, headlineY, contentWidth, headlineHeight);
    _descriptionLabel.frame = CGRectMake(panelFrame.origin.x + contentInset, headlineY + headlineHeight + 4.0f, contentWidth, descriptionHeight);
}

@end


#pragma mark -

@interface TGClassicTourController ()
{
    UIImageView *_backgroundView;
    UIImageView *_nextBackgroundView;

    UIScrollView *_scrollView;
    NSMutableArray *_pageViews;
    NSMutableArray *_dotViews;
    UIView *_dotsContainer;

    TGModernButton *_startButton;

    NSArray *_headlines;
    NSArray *_descriptions;
    NSArray *_backgrounds;
    NSArray *_icons;

    NSInteger _currentPage;
}

+ (UIImage *)glossyButtonImageHighlighted:(bool)highlighted;

- (void)reloadContent;
- (void)updateDots;
- (void)startButtonPressed;

@end

@implementation TGClassicTourController

+ (bool)isAvailable
{
    if (iosMajorVersion() < 7)
        return true;

    return [TGPresentation classicIOS6Style];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.wantsFullScreenLayout = true;
        if (iosMajorVersion() >= 7)
            self.automaticallyAdjustsScrollViewInsets = false;

        [self reloadContent];
    }
    return self;
}

- (NSString *)appTitle
{
    NSString *appTitle = [[[NSBundle mainBundle] localizedInfoDictionary] objectForKey:@"CFBundleDisplayName"];
    if (appTitle == nil)
        appTitle = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleDisplayName"];
    if (appTitle == nil)
        appTitle = @"Telegram";

    return appTitle;
}

- (void)reloadContent
{
    NSString *appTitle = [self appTitle];

    NSArray *headlines = @[ appTitle,
                            TGLocalized(@"Tour.Title2"),
                            TGLocalized(@"Tour.Title6"),
                            TGLocalized(@"Tour.Title3"),
                            TGLocalized(@"Tour.Title4"),
                            TGLocalized(@"Tour.Title5") ];

    NSArray *texts = @[ TGLocalized(@"Tour.Text1"),
                        TGLocalized(@"Tour.Text2"),
                        TGLocalized(@"Tour.Text6"),
                        TGLocalized(@"Tour.Text3"),
                        TGLocalized(@"Tour.Text4"),
                        TGLocalized(@"Tour.Text5") ];

    NSMutableArray *cleanHeadlines = [[NSMutableArray alloc] init];
    NSMutableArray *cleanDescriptions = [[NSMutableArray alloc] init];
    NSMutableArray *backgrounds = [[NSMutableArray alloc] init];
    NSMutableArray *icons = [[NSMutableArray alloc] init];

    for (NSUInteger i = 0; i < headlines.count; i++)
    {
        [cleanHeadlines addObject:[headlines[i] stringByReplacingOccurrencesOfString:@"Telegram" withString:appTitle]];
        [cleanDescriptions addObject:[texts[i] stringByReplacingOccurrencesOfString:@"Telegram" withString:appTitle]];

        UIImage *background = TGTourImage([[NSString alloc] initWithFormat:@"Tour%d", (int)i], @"jpg");
        [backgrounds addObject:background == nil ? [NSNull null] : background];

        UIImage *icon = i == 0 ? TGTourImage(@"TourLogo", @"png") : TGTourImage([[NSString alloc] initWithFormat:@"TourIcon%d", (int)i], @"png");
        [icons addObject:icon == nil ? [NSNull null] : icon];
    }

    _headlines = cleanHeadlines;
    _descriptions = cleanDescriptions;
    _backgrounds = backgrounds;
    _icons = icons;
}

- (UIImage *)backgroundImageForPage:(NSInteger)page
{
    if (page < 0 || page >= (NSInteger)_backgrounds.count)
        return nil;

    id image = _backgrounds[page];
    return image == [NSNull null] ? nil : image;
}

- (UIImage *)iconForPage:(NSInteger)page
{
    if (page < 0 || page >= (NSInteger)_icons.count)
        return nil;

    id image = _icons[page];
    return image == [NSNull null] ? nil : image;
}

- (void)loadView
{
    [super loadView];

    // Visible around the artwork and before it loads, so it has to follow the
    // active theme; a fixed blue read as a grey band in the monochrome theme.
    self.view.backgroundColor = TGIOS6ThemeTourBackgroundColor();
    self.view.clipsToBounds = true;

    _backgroundView = [[UIImageView alloc] init];
    _backgroundView.contentMode = UIViewContentModeScaleAspectFill;
    _backgroundView.clipsToBounds = true;
    _backgroundView.image = [self backgroundImageForPage:0];
    [self.view addSubview:_backgroundView];

    _nextBackgroundView = [[UIImageView alloc] init];
    _nextBackgroundView.contentMode = UIViewContentModeScaleAspectFill;
    _nextBackgroundView.clipsToBounds = true;
    _nextBackgroundView.alpha = 0.0f;
    [self.view addSubview:_nextBackgroundView];

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.backgroundColor = [UIColor clearColor];
    _scrollView.opaque = false;
    _scrollView.pagingEnabled = true;
    _scrollView.showsHorizontalScrollIndicator = false;
    _scrollView.showsVerticalScrollIndicator = false;
    _scrollView.delegate = self;
    [self.view addSubview:_scrollView];

    _pageViews = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < _headlines.count; i++)
    {
        TGClassicTourPageView *pageView = [[TGClassicTourPageView alloc] init];
        pageView.icon = [self iconForPage:(NSInteger)i];
        pageView.headline = _headlines[i];
        pageView.text = _descriptions[i];
        [_pageViews addObject:pageView];
        [_scrollView addSubview:pageView];
    }

    _dotsContainer = [[UIView alloc] init];
    [self.view addSubview:_dotsContainer];

    UIImage *dotImage = TGTourImage(@"TourDot", @"png");
    _dotViews = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < _headlines.count; i++)
    {
        UIView *dotView = nil;
        if (dotImage != nil)
        {
            dotView = [[UIImageView alloc] initWithImage:dotImage];
        }
        else
        {
            dotView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 6.0f, 6.0f)];
            dotView.backgroundColor = [UIColor whiteColor];
            dotView.layer.cornerRadius = 3.0f;
        }
        dotView.alpha = i == 0 ? 1.0f : 0.35f;
        [_dotViews addObject:dotView];
        [_dotsContainer addSubview:dotView];
    }

    _startButton = [[TGModernButton alloc] init];
    _startButton.modernHighlight = false;
    [_startButton setTitle:TGLocalized(@"Tour.StartButton") forState:UIControlStateNormal];
    _startButton.titleLabel.font = TGTourFont(@"HelveticaNeue-Bold", 19.0f, true);
    [_startButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _startButton.titleLabel.shadowColor = UIColorRGBA(0x000000, 0.4f);
    _startButton.titleLabel.shadowOffset = CGSizeMake(0.0f, -1.0f);
    [_startButton setBackgroundImage:[TGClassicTourController glossyButtonImageHighlighted:false] forState:UIControlStateNormal];
    [_startButton setBackgroundImage:[TGClassicTourController glossyButtonImageHighlighted:true] forState:UIControlStateHighlighted];
    [_startButton addTarget:self action:@selector(startButtonPressed) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_startButton];
}

+ (UIImage *)glossyButtonImageHighlighted:(bool)highlighted
{
    CGSize size = CGSizeMake(30.0f, 44.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();

    CGFloat cornerRadius = 6.0f;
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.5f, 0.5f, size.width - 1.0f, size.height - 1.0f) cornerRadius:cornerRadius];

    // Lime-green glossy button (салатовый), fixed regardless of the theme accent
    // so the tour's call-to-action always reads as the bright "Start Messaging"
    // green. Highlighted darkens it.
    CGFloat brightness = highlighted ? 0.82f : 1.0f;
    CGFloat components[8] = {
        (0xB4 / 255.0f) * brightness, (0xE0 / 255.0f) * brightness, (0x4C / 255.0f) * brightness, 1.0f,
        (0x74 / 255.0f) * brightness, (0xB2 / 255.0f) * brightness, (0x1E / 255.0f) * brightness, 1.0f
    };

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGFloat locations[2] = { 0.0f, 1.0f };
    CGGradientRef gradient = CGGradientCreateWithColorComponents(colorSpace, components, locations, 2);

    CGContextSaveGState(context);
    CGContextAddPath(context, path.CGPath);
    CGContextClip(context);
    CGContextDrawLinearGradient(context, gradient, CGPointZero, CGPointMake(0.0f, size.height), 0);

    CGContextSetFillColorWithColor(context, UIColorRGBA(0xffffff, 0.22f).CGColor);
    CGContextFillRect(context, CGRectMake(0.0f, 0.0f, size.width, size.height / 2.0f));
    CGContextRestoreGState(context);

    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);

    // Darker green rim to match the fill.
    CGContextSetStrokeColorWithColor(context, UIColorRGBA(0x4F8016, 0.9f).CGColor);
    CGContextSetLineWidth(context, 1.0f);
    CGContextAddPath(context, path.CGPath);
    CGContextStrokePath(context);

    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    return [image stretchableImageWithLeftCapWidth:(int)cornerRadius + 2 topCapHeight:(int)(size.height / 2.0f)];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];

    CGSize size = self.view.bounds.size;
    if (size.width < FLT_EPSILON || size.height < FLT_EPSILON)
        return;

    bool isPad = TGIsPad();

    // On iOS 6 the view starts below the status bar only when full screen layout
    // is disabled; here the background always covers the whole screen.
    _backgroundView.frame = CGRectMake(0.0f, 0.0f, size.width, size.height);
    _nextBackgroundView.frame = _backgroundView.frame;

    CGFloat statusBarHeight = 20.0f;

    CGFloat sideInset = isPad ? 60.0f : 10.0f;
    CGFloat buttonHeight = isPad ? 52.0f : 44.0f;
    CGFloat bottomInset = isPad ? 44.0f : (size.height < 500.0f ? 16.0f : 26.0f);

    CGFloat buttonY = size.height - bottomInset - buttonHeight;
    _startButton.frame = CGRectMake(sideInset + (isPad ? 0.0f : 10.0f), buttonY, size.width - (sideInset + (isPad ? 0.0f : 10.0f)) * 2.0f, buttonHeight);

    CGFloat dotSize = 6.0f;
    CGFloat dotSpacing = 12.0f;
    CGFloat dotsWidth = _dotViews.count == 0 ? 0.0f : (_dotViews.count - 1) * dotSpacing + dotSize;
    CGFloat dotsY = buttonY - 12.0f - dotSize;
    _dotsContainer.frame = CGRectMake(CGFloor((size.width - dotsWidth) / 2.0f), dotsY, dotsWidth, dotSize);

    [_dotViews enumerateObjectsUsingBlock:^(UIView *dotView, NSUInteger index, __unused BOOL *stop)
    {
        dotView.frame = CGRectMake(index * dotSpacing, 0.0f, dotSize, dotSize);
    }];

    CGFloat scrollY = statusBarHeight + (isPad ? 40.0f : 14.0f);
    CGFloat scrollHeight = MAX(80.0f, dotsY - 14.0f - scrollY);
    _scrollView.frame = CGRectMake(0.0f, scrollY, size.width, scrollHeight);
    _scrollView.contentSize = CGSizeMake(size.width * _pageViews.count, scrollHeight);

    [_pageViews enumerateObjectsUsingBlock:^(UIView *pageView, NSUInteger index, __unused BOOL *stop)
    {
        pageView.frame = CGRectMake(index * size.width, 0.0f, size.width, scrollHeight);
    }];

    _scrollView.contentOffset = CGPointMake(_currentPage * size.width, 0.0f);
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleLightContent;
}

- (BOOL)shouldAutorotate
{
    return TGIsPad();
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return TGIsPad() ? UIInterfaceOrientationMaskAll : UIInterfaceOrientationMaskPortrait;
}

- (void)startButtonPressed
{
    TGLoginPhoneController *phoneController = [[TGLoginPhoneController alloc] init];
    [self.navigationController pushViewController:phoneController animated:true];
}

- (void)updateLocalization
{
    [self reloadContent];

    [_startButton setTitle:TGLocalized(@"Tour.StartButton") forState:UIControlStateNormal];

    [_pageViews enumerateObjectsUsingBlock:^(TGClassicTourPageView *pageView, NSUInteger index, __unused BOOL *stop)
    {
        if (index >= _headlines.count)
            return;

        pageView.headline = _headlines[index];
        pageView.text = _descriptions[index];
        [pageView setNeedsLayout];
    }];
}

#pragma mark - UIScrollViewDelegate

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    CGFloat width = scrollView.frame.size.width;
    if (width < FLT_EPSILON)
        return;

    CGFloat position = scrollView.contentOffset.x / width;
    NSInteger fromPage = (NSInteger)floor(position);
    CGFloat progress = position - fromPage;

    // Cross-fade the photographic backgrounds while swiping between pages.
    UIImage *fromImage = [self backgroundImageForPage:fromPage];
    UIImage *toImage = [self backgroundImageForPage:fromPage + 1];

    if (fromImage != nil)
        _backgroundView.image = fromImage;

    if (toImage != nil)
    {
        _nextBackgroundView.image = toImage;
        _nextBackgroundView.alpha = progress;
    }
    else
    {
        _nextBackgroundView.alpha = 0.0f;
    }

    NSInteger page = (NSInteger)(position + 0.5f);
    page = MAX(0, MIN((NSInteger)_pageViews.count - 1, page));
    if (page != _currentPage)
    {
        _currentPage = page;
        [self updateDots];
    }
}

- (void)updateDots
{
    [_dotViews enumerateObjectsUsingBlock:^(UIView *dotView, NSUInteger index, __unused BOOL *stop)
    {
        dotView.alpha = (NSInteger)index == _currentPage ? 1.0f : 0.35f;
    }];
}

@end
