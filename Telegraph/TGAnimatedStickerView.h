#import <UIKit/UIKit.h>

@class TGDocumentMediaAttachment;

/*
 * Renders Telegram animated stickers (.tgs) on iOS 6+.
 *
 * A .tgs file is a gzip-compressed Lottie/Bodymovin JSON document.  The file is
 * inflated on a background queue, parsed into a LOTComposition and played with
 * the Lottie renderer that is already linked into the project.
 *
 * Implemented in TGStickerMessageViewModel.m together with the view model that
 * owns it, so the renderer needs no separate entry in the Xcode project.
 *
 * The view is intentionally free of any Telegram media-pipeline dependency: the
 * caller supplies a local file path (the sticker pipeline already downloads the
 * document), which keeps this usable from message view models, the sticker
 * keyboard and the sticker preview alike.
 */
@interface TGAnimatedStickerView : UIView

/* Local path of the .tgs (or plain .json) file currently loaded. */
@property (nonatomic, copy, readonly) NSString *filePath;

/* Loops the animation indefinitely. Defaults to true. */
@property (nonatomic) bool loop;

/* Called on the main thread once the composition is ready. */
@property (nonatomic, copy) void (^onReady)(void);

/*
 * Loads and starts playing an animated sticker. Passing nil clears the view.
 * Repeated calls with the same path are ignored.
 */
- (void)setFilePath:(NSString *)filePath;

- (void)play;
- (void)pause;
- (void)reset;

@property (nonatomic, readonly) bool isPlaying;

@end


/*
 * Detection is a pure string check, so it is provided as an inline function
 * instead of a class method: call sites that only need to classify a document
 * (message item, animated-image model) then require no link-time dependency on
 * the renderer at all.
 */
static inline bool TGAnimatedStickerIsAnimatedStickerMimeType(NSString *mimeType, NSString *fileName)
{
    if ([mimeType isEqualToString:@"application/x-tgsticker"])
        return true;

    return [[fileName lowercaseString] hasSuffix:@".tgs"];
}