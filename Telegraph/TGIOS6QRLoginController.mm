#import "TGIOS6QRLoginController.h"

#import "TGTelegraph.h"
#import "TGUserDataRequestBuilder.h"
#import "TGAppDelegate.h"

#import "TLauth_Authorization.h"
#import "TLUser$modernUser.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFont.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGImageUtils.h"

#import "../thirdparty/QRCodeGen/qrcodegen.h"

/* Poll interval while waiting for the phone to scan. */
static const NSTimeInterval TGQRLoginPollInterval = 3.0;

#pragma mark - QR rendering

/*
 * QR image for `string`, `size` points square, black modules on a transparent
 * background. Drawn from the vendored qrcodegen matrix with no interpolation so
 * a phone camera reads it cleanly. Returns nil when the string does not fit.
 */
static UIImage *TGQRLoginImage(NSString *string, CGFloat size)
{
    const char *utf8 = [string UTF8String];
    if (utf8 == NULL || size < 1.0f)
        return nil;

    uint8_t qrcode[qrcodegen_BUFFER_LEN_MAX];
    uint8_t tempBuffer[qrcodegen_BUFFER_LEN_MAX];
    if (!qrcodegen_encodeText(utf8, tempBuffer, qrcode, qrcodegen_Ecc_MEDIUM,
            qrcodegen_VERSION_MIN, qrcodegen_VERSION_MAX, qrcodegen_Mask_AUTO, true))
        return nil;

    int moduleCount = qrcodegen_getSize(qrcode);
    if (moduleCount <= 0)
        return nil;

    int quietZone = 2;
    int totalModules = moduleCount + quietZone * 2;

    CGFloat screenScale = [UIScreen mainScreen].scale;
    CGFloat pixelSize = size * screenScale;
    CGFloat module = floor(pixelSize / totalModules);
    if (module < 1.0f)
        module = 1.0f;
    CGFloat dimension = module * totalModules;

    UIGraphicsBeginImageContextWithOptions(CGSizeMake(dimension, dimension), false, 1.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context == NULL)
    {
        UIGraphicsEndImageContext();
        return nil;
    }

    CGContextSetInterpolationQuality(context, kCGInterpolationNone);
    CGContextSetFillColorWithColor(context, [UIColor blackColor].CGColor);
    for (int y = 0; y < moduleCount; y++)
    {
        for (int x = 0; x < moduleCount; x++)
        {
            if (qrcodegen_getModule(qrcode, x, y))
                CGContextFillRect(context, CGRectMake((x + quietZone) * module, (y + quietZone) * module, module, module));
        }
    }

    UIImage *bitmap = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return bitmap == nil ? nil : [UIImage imageWithCGImage:bitmap.CGImage scale:screenScale orientation:UIImageOrientationUp];
}

/* base64url (no padding) of the login token, for the tg://login URL. */
static NSString *TGQRLoginBase64URL(NSData *data)
{
    if (data.length == 0)
        return @"";

    static const char table[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    // .mm compiles as C++, where const void* does not implicitly convert to
    // const uint8_t*, so the cast is required (unlike plain .m / C).
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger length = data.length;
    NSMutableString *result = [[NSMutableString alloc] init];

    for (NSUInteger i = 0; i < length; i += 3)
    {
        uint32_t chunk = 0;
        NSUInteger n = 0;
        for (NSUInteger j = 0; j < 3 && i + j < length; j++)
        {
            chunk |= ((uint32_t)bytes[i + j]) << (16 - 8 * j);
            n++;
        }

        [result appendFormat:@"%c", table[(chunk >> 18) & 0x3f]];
        [result appendFormat:@"%c", table[(chunk >> 12) & 0x3f]];
        if (n > 1)
            [result appendFormat:@"%c", table[(chunk >> 6) & 0x3f]];
        if (n > 2)
            [result appendFormat:@"%c", table[chunk & 0x3f]];
    }

    return result;
}

#pragma mark - Controller

@interface TGIOS6QRLoginController ()
{
    UIImageView *_qrView;
    UILabel *_titleLabel;
    UILabel *_hintLabel;
    UIActivityIndicatorView *_activityIndicator;

    /*
     * Invalidates in-flight polls after the view goes away or a new token
     * arrives, so a late callback cannot resurrect the loop.
     */
    int32_t _generation;
    bool _finished;
}
@end

@implementation TGIOS6QRLoginController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        // Hardcoded Russian: these keys are not in the .strings bundle, so
        // TGLocalized would return the raw key. FlowGram's UI is Russian.
        self.title = @"Вход по QR-коду";
    }
    return self;
}

- (void)loadView
{
    [super loadView];

    self.view.backgroundColor = [UIColor whiteColor];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.backgroundColor = [UIColor clearColor];
    _titleLabel.textColor = [UIColor blackColor];
    _titleLabel.font = TGBoldSystemFontOfSize(20.0f);
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.text = @"Вход по QR-коду";
    [self.view addSubview:_titleLabel];

    _qrView = [[UIImageView alloc] init];
    _qrView.contentMode = UIViewContentModeScaleToFill;
    [self.view addSubview:_qrView];

    _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.hidesWhenStopped = true;
    [self.view addSubview:_activityIndicator];

    _hintLabel = [[UILabel alloc] init];
    _hintLabel.backgroundColor = [UIColor clearColor];
    _hintLabel.textColor = UIColorRGB(0x6d6d72);
    _hintLabel.font = TGSystemFontOfSize(14.0f);
    _hintLabel.numberOfLines = 0;
    _hintLabel.textAlignment = NSTextAlignmentCenter;
    _hintLabel.text = @"1. Откройте Telegram на телефоне\n2. Перейдите в Настройки → Устройства → Подключить устройство\n3. Наведите камеру телефона на этот экран, чтобы подтвердить вход";
    [self.view addSubview:_hintLabel];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self layoutContent];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];

    if (!_finished)
    {
        [_activityIndicator startAnimating];
        [self exportToken];
    }
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    // Stop polling once the screen is gone.
    _generation++;
}

- (void)dealloc
{
    _generation++;
}

- (void)layoutContent
{
    CGSize size = self.view.bounds.size;
    if (size.width < FLT_EPSILON)
        return;

    CGFloat topInset = [self controllerInset].top;

    CGFloat qrSize = MIN(size.width - 60.0f, 240.0f);
    CGFloat titleY = topInset + 20.0f;
    _titleLabel.frame = CGRectMake(20.0f, titleY, size.width - 40.0f, 26.0f);

    CGFloat qrY = CGRectGetMaxY(_titleLabel.frame) + 24.0f;
    _qrView.frame = CGRectMake(CGFloor((size.width - qrSize) / 2.0f), qrY, qrSize, qrSize);
    _activityIndicator.center = CGPointMake(size.width / 2.0f, qrY + qrSize / 2.0f);

    CGFloat hintY = CGRectGetMaxY(_qrView.frame) + 24.0f;
    CGSize hintSize = [_hintLabel sizeThatFits:CGSizeMake(size.width - 60.0f, CGFLOAT_MAX)];
    _hintLabel.frame = CGRectMake(30.0f, hintY, size.width - 60.0f, hintSize.height);
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutContent];
}

#pragma mark - Flow

- (void)exportToken
{
    if (_finished)
        return;

    int32_t generation = ++_generation;
    __weak TGIOS6QRLoginController *weakSelf = self;
    [TGTelegraphInstance doExportLoginTokenWithCompletion:^(id result, id error)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGIOS6QRLoginController *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf->_generation != generation || strongSelf->_finished)
                return;
            [strongSelf handleLoginToken:result error:error retryOnError:true];
        });
    }];
}

- (void)handleLoginToken:(id)result error:(id)error retryOnError:(bool)retryOnError
{
    if (![result isKindOfClass:[NSDictionary class]])
    {
        // Transient failure: keep the screen up and try again shortly.
        if (retryOnError)
            [self scheduleNextExport];
        return;
    }

    NSDictionary *token = result;
    int kind = [token[@"loginTokenKind"] intValue];

    if (kind == 0) // loginToken: show it and keep polling
    {
        NSData *tokenData = token[@"token"];
        [self showTokenData:tokenData];
        [self scheduleNextExport];
    }
    else if (kind == 1) // loginTokenMigrateTo: finish on the target datacenter
    {
        NSData *tokenData = token[@"token"];
        int dcId = [token[@"dcId"] intValue];

        int32_t generation = ++_generation;
        __weak TGIOS6QRLoginController *weakSelf = self;
        [TGTelegraphInstance doImportLoginToken:tokenData datacenterId:dcId completion:^(id importResult, id importError)
        {
            dispatch_async(dispatch_get_main_queue(), ^
            {
                __strong TGIOS6QRLoginController *strongSelf = weakSelf;
                if (strongSelf == nil || strongSelf->_generation != generation || strongSelf->_finished)
                    return;
                // The import answers loginTokenSuccess (or, rarely, another
                // migrate); reuse the same handler, but do not loop on error.
                [strongSelf handleLoginToken:importResult error:importError retryOnError:false];
            });
        }];
    }
    else if (kind == 2) // loginTokenSuccess: authorization ready
    {
        [self completeWithAuthorization:token[@"authorization"]];
    }
}

- (void)showTokenData:(NSData *)tokenData
{
    if (tokenData.length == 0)
        return;

    NSString *urlString = [[NSString alloc] initWithFormat:@"tg://login?token=%@", TGQRLoginBase64URL(tokenData)];
    UIImage *image = TGQRLoginImage(urlString, 240.0f);
    if (image != nil)
    {
        [_activityIndicator stopAnimating];
        _qrView.image = image;
    }
}

- (void)scheduleNextExport
{
    if (_finished)
        return;

    int32_t generation = _generation;
    __weak TGIOS6QRLoginController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TGQRLoginPollInterval * NSEC_PER_SEC)), dispatch_get_main_queue(), ^
    {
        __strong TGIOS6QRLoginController *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_generation != generation || strongSelf->_finished)
            return;
        [strongSelf exportToken];
    });
}

- (void)completeWithAuthorization:(id)authorizationObject
{
    if (![authorizationObject isKindOfClass:[TLauth_Authorization class]])
        return;

    _finished = true;
    _generation++;

    TLauth_Authorization *authorization = (TLauth_Authorization *)authorizationObject;
    if (authorization.user == nil)
        return;

    // Same path a phone-code sign-in takes, so the rest of the app sees no
    // difference between QR and phone login.
    [TGUserDataRequestBuilder executeUserDataUpdate:@[authorization.user]];
    [TGTelegraphInstance processAuthorizedWithUserId:((TLUser$modernUser *)authorization.user).n_id clientIsActivated:true];
}

@end
