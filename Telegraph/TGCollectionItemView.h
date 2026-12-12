/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <UIKit/UIKit.h>

#import "TGCollectionMenuSectionList.h"

typedef enum {
    TGCollectionItemViewPositionFirstInBlock = 1,
    TGCollectionItemViewPositionLastInBlock = 2,
    TGCollectionItemViewPositionMiddleInBlock = 4,
    TGCollectionItemViewPositionIncludeNextSeparator = 8
} TGCollectionItemViewPosition;

@class TGCollectionItem;
@class TGPresentation;

@interface TGCollectionItemView : UICollectionViewCell
{
    UIView *_topStripeView;
    UIView *_bottomStripeView;
    
    int _itemPosition;
}


@property (nonatomic) bool ignoreSeparatorInset;

/*
 * True when the classic iOS 6 chrome is on. Item views read this to pick the
 * legacy grouped-table typography (bold captions, blue value labels, embossed
 * section headers) instead of the modern flat one.
 *
 * Sampled once in -initWithFrame:, because switching the chrome recreates the
 * presentation and therefore every cell.
 */
@property (nonatomic, readonly) bool ios6Style;

/*
 * In the iOS 6 chrome this reports the raw safe area inset widened by the
 * grouped block margin, so item views that lay out relative to it end up inside
 * the rounded block without having to know about it.
 */
@property (nonatomic) UIEdgeInsets safeAreaInset;

/*
 * The unwidened inset, for the few item views that place their own full-width
 * content (the appearance preview) and therefore need the block geometry rather
 * than the content geometry.
 */
@property (nonatomic, readonly) UIEdgeInsets rawSafeAreaInset;
@property (nonatomic) CGFloat separatorInset;
@property (nonatomic) UIEdgeInsets selectionInsets;

@property (nonatomic, strong) TGCollectionItem *boundItem;
@property (nonatomic, strong) TGPresentation *presentation;

@property (nonatomic, assign) bool highlightDisabled;

- (void)setItemPosition:(int)itemPosition;
- (void)setItemPosition:(int)itemPosition animated:(bool)animated;

@end
