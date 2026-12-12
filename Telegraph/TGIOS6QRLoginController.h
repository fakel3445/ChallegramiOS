#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

/*
 * QR-code login screen.
 *
 * Shows a tg://login?token=... QR generated locally (CIQRCodeGenerator is iOS 7+
 * only, so the vendored qrcodegen matrix is drawn by hand). An already-authorized
 * phone scans it; this device polls auth.exportLoginToken until the server
 * answers loginTokenSuccess and the authorization is applied.
 *
 * Presented on top of the phone-number login screen, which stays the default;
 * this is an alternative, not a replacement.
 */
@interface TGIOS6QRLoginController : TGViewController

@end
