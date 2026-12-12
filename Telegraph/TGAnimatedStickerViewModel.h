#import "TGModernViewModel.h"

@class TGDocumentMediaAttachment;

/*
 * Modern-view model wrapper around TGAnimatedStickerView.
 *
 * The conversation view models are built on TGModernViewModel rather than plain
 * UIViews, so animated stickers need a thin model that binds the Lottie-backed
 * view into the message container.
 *
 * The sticker document itself is downloaded by the regular sticker image
 * pipeline (TGStickerImageDataSource triggers the fetch when the static image
 * is requested). This model only watches the destination path and starts
 * playback as soon as the .tgs file appears on disk.
 */
@interface TGAnimatedStickerViewModel : TGModernViewModel

- (instancetype)initWithDocument:(TGDocumentMediaAttachment *)document;

/* Local path of the sticker file, derived from the document identifiers. */
+ (NSString *)filePathForDocument:(TGDocumentMediaAttachment *)document;

/* True when the document is a Telegram animated sticker (.tgs). */
+ (bool)isAnimatedStickerDocument:(TGDocumentMediaAttachment *)document;

@end
