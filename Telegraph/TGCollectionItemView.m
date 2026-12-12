#import "TGCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGIOS6Theme.h"

#import <QuartzCore/QuartzCore.h>

#import "TGPresentation.h"

#import "TGCollectionItem.h"

@interface TGCollectionItemView ()
{
    /*
     * iOS 6 chrome. Two separate flags on purpose:
     *
     * _ios6Style      - typography (bold captions, blue value labels, embossed
     *                   section headers). Applies to every variant.
     * _ios6Artwork    - the rounded GroupedCell* blocks. Only the light classic
     *                   variant ships artwork that suits its palette, so the dark
     *                   variants keep the modern full-width fill and hairlines
     *                   in the palette's own colours. See
     *                   TGIOS6ThemeGroupedArtworkEnabled().
     */
    bool _ios6Style;
    bool _ios6Artwork;
    /*
     * iOS 6 grouped *layout* without the bitmap artwork: the dark variants draw
     * their rounded blocks with a flat palette fill (see
     * TGIOS6ThemeGroupedLayoutEnabled). True for every iOS 6 variant that is not
     * the light classic one, i.e. exactly when _ios6Style && !_ios6Artwork.
     */
    bool _ios6FlatBlock;
    UIImageView *_ios6BackgroundView;
    UIImageView *_ios6SelectedBackgroundView;
    /* Rounded-corner masks for the drawn (flat) dark blocks. */
    CAShapeLayer *_ios6BackgroundMask;
    CAShapeLayer *_ios6SelectedMask;
}

@end

@implementation TGCollectionItemView

/*
 * Both accessors are implemented by hand (the getter widens the inset for the
 * iOS 6 grouped block), so the backing store has to be requested explicitly.
 */
@synthesize safeAreaInset = _safeAreaInset;

// The flag is declared as an ivar in the class extension, so the read-only
// property is bound to it explicitly rather than through autosynthesis.
@synthesize ios6Style = _ios6Style;

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
        _itemPosition = 1 << 31;
        _separatorInset = 15.0f;
        
        _ios6Style = TGIOS6ThemeEnabled();
        _ios6Artwork = TGIOS6ThemeGroupedArtworkEnabled();
        // Dark variants: iOS 6 grouped layout, but the block is drawn flat
        // instead of using the (light) bitmap artwork.
        _ios6FlatBlock = TGIOS6ThemeGroupedLayoutEnabled() && !_ios6Artwork;
        
        if (_ios6Artwork)
        {
            _ios6BackgroundView = [[UIImageView alloc] init];
            self.backgroundView = _ios6BackgroundView;
            
            _ios6SelectedBackgroundView = [[UIImageView alloc] init];
            self.selectedBackgroundView = _ios6SelectedBackgroundView;
        }
        else if (_ios6FlatBlock)
        {
            // Plain colour views clipped to a rounded-rect mask give the iOS 6
            // block shape without the mismatched white bitmaps.
            _ios6BackgroundView = [[UIImageView alloc] init];
            _ios6BackgroundMask = [CAShapeLayer layer];
            _ios6BackgroundView.layer.mask = _ios6BackgroundMask;
            self.backgroundView = _ios6BackgroundView;
            
            _ios6SelectedBackgroundView = [[UIImageView alloc] init];
            _ios6SelectedMask = [CAShapeLayer layer];
            _ios6SelectedBackgroundView.layer.mask = _ios6SelectedMask;
            self.selectedBackgroundView = _ios6SelectedBackgroundView;
        }
        else
        {
            self.backgroundView = [[UIView alloc] init];
            
            self.selectedBackgroundView = [[UIView alloc] init];
        }
        
        if (_topStripeView == nil)
        {
            _topStripeView = [[UIView alloc] init];
            [self.backgroundView addSubview:_topStripeView];
        }
        
        if (_bottomStripeView == nil)
        {
            _bottomStripeView = [[UIView alloc] init];
            [self.backgroundView addSubview:_bottomStripeView];
        }
        
        if (_ios6Artwork)
        {
            // The hairlines are part of the artwork.
            _topStripeView.hidden = true;
            _bottomStripeView.hidden = true;
        }
        else if (_ios6FlatBlock)
        {
            // Only the inter-row hairline at the bottom of a block is kept; the
            // rounded block edges replace the top hairline.
            _topStripeView.hidden = true;
        }
    }
    return self;
}

/*
 * Grouped blocks are inset from the screen edges, and every item view lays its
 * content out relative to safeAreaInset, so widening it here shifts the whole
 * settings UI in one place instead of in each of the 120 item views.
 */
- (UIEdgeInsets)safeAreaInset
{
    UIEdgeInsets inset = _safeAreaInset;
    
    // Both the artwork blocks and the drawn flat blocks are inset from the
    // screen edges, so the content is shifted in for either iOS 6 grouped path.
    if (_ios6Artwork || _ios6FlatBlock)
    {
        CGFloat contentInset = TGIOS6ThemeGroupedContentInset();
        inset.left += contentInset;
        inset.right += contentInset;
    }
    
    return inset;
}

- (UIEdgeInsets)rawSafeAreaInset
{
    return _safeAreaInset;
}

- (TGIOS6ThemeGroupedCellPosition)ios6GroupedPosition
{
    bool first = (_itemPosition & TGCollectionItemViewPositionFirstInBlock) != 0;
    bool last = (_itemPosition & TGCollectionItemViewPositionLastInBlock) != 0;
    
    if (first && last)
        return TGIOS6ThemeGroupedCellPositionSingle;
    else if (first)
        return TGIOS6ThemeGroupedCellPositionTop;
    else if (last)
        return TGIOS6ThemeGroupedCellPositionBottom;
    
    return TGIOS6ThemeGroupedCellPositionMiddle;
}

- (void)ios6UpdateBackgroundArtwork
{
    if (!_ios6Artwork)
        return;
    
    // A transparent item (section header, comment) has no block behind it.
    bool hasBlock = (_itemPosition & (TGCollectionItemViewPositionFirstInBlock | TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionMiddleInBlock)) != 0;
    if (!hasBlock || self.boundItem.transparent)
    {
        _ios6BackgroundView.image = nil;
        _ios6BackgroundView.backgroundColor = [UIColor clearColor];
        _ios6SelectedBackgroundView.image = nil;
        _ios6SelectedBackgroundView.backgroundColor = [UIColor clearColor];
        return;
    }
    
    TGIOS6ThemeGroupedCellPosition position = [self ios6GroupedPosition];
    
    UIImage *backgroundImage = TGIOS6ThemeGroupedCellImage(position, false);
    _ios6BackgroundView.image = backgroundImage;
    // Fall back to the flat modern fill when a variant ships no artwork, so a
    // missing asset cannot leave the row without a background at all.
    _ios6BackgroundView.backgroundColor = backgroundImage != nil ? [UIColor clearColor] : self.presentation.pallete.collectionMenuCellBackgroundColor;
    
    if (self.highlightDisabled)
    {
        _ios6SelectedBackgroundView.image = nil;
        _ios6SelectedBackgroundView.backgroundColor = [UIColor clearColor];
    }
    else
    {
        UIImage *selectedImage = TGIOS6ThemeGroupedCellImage(position, true);
        _ios6SelectedBackgroundView.image = selectedImage;
        _ios6SelectedBackgroundView.backgroundColor = selectedImage != nil ? [UIColor clearColor] : self.presentation.pallete.collectionMenuCellSelectionColor;
    }
}

/*
 * Dark-variant grouped block, drawn flat instead of using the light bitmap
 * artwork. Fills the block with the palette cell colour, rounds the corners that
 * face the block edge (top row rounds the top, bottom row the bottom, a single
 * row all four, a middle row none) and keeps a bottom hairline between rows.
 */
- (void)ios6UpdateFlatBlock
{
    if (!_ios6FlatBlock)
        return;
    
    bool hasBlock = (_itemPosition & (TGCollectionItemViewPositionFirstInBlock | TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionMiddleInBlock)) != 0;
    if (!hasBlock || self.boundItem.transparent)
    {
        _ios6BackgroundView.backgroundColor = [UIColor clearColor];
        _ios6SelectedBackgroundView.backgroundColor = [UIColor clearColor];
        _bottomStripeView.hidden = true;
        return;
    }
    
    _ios6BackgroundView.backgroundColor = _presentation.pallete.collectionMenuCellBackgroundColor;
    _ios6SelectedBackgroundView.backgroundColor = self.highlightDisabled ? [UIColor clearColor] : _presentation.pallete.collectionMenuCellSelectionColor;
    
    // Hairline between rows, hidden on the last row of a block (the rounded
    // bottom edge closes the block there).
    bool lastInBlock = (_itemPosition & TGCollectionItemViewPositionLastInBlock) != 0;
    _bottomStripeView.hidden = lastInBlock;
    _bottomStripeView.backgroundColor = _presentation.pallete.collectionMenuSeparatorColor;
    
    [self ios6LayoutBackgroundViews];
}

/* Rounded-corner mask matching the block position, applied to a flat block. */
- (UIRectCorner)ios6FlatBlockCorners
{
    switch ([self ios6GroupedPosition])
    {
        case TGIOS6ThemeGroupedCellPositionSingle:
            return UIRectCornerAllCorners;
        case TGIOS6ThemeGroupedCellPositionTop:
            return UIRectCornerTopLeft | UIRectCornerTopRight;
        case TGIOS6ThemeGroupedCellPositionBottom:
            return UIRectCornerBottomLeft | UIRectCornerBottomRight;
        default:
            return 0;
    }
}

- (void)ios6ApplyFlatMask:(CAShapeLayer *)mask toFrame:(CGRect)frame
{
    if (mask == nil)
        return;
    
    CGRect bounds = CGRectMake(0.0f, 0.0f, frame.size.width, frame.size.height);
    UIRectCorner corners = [self ios6FlatBlockCorners];
    if (corners == 0)
    {
        // Middle row: no rounding, plain rectangle.
        mask.path = [UIBezierPath bezierPathWithRect:bounds].CGPath;
    }
    else
    {
        CGFloat radius = TGIOS6ThemeGroupedCornerRadius();
        mask.path = [UIBezierPath bezierPathWithRoundedRect:bounds byRoundingCorners:corners cornerRadii:CGSizeMake(radius, radius)].CGPath;
    }
    mask.frame = bounds;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    if (_ios6Artwork)
    {
        [self ios6UpdateBackgroundArtwork];
        return;
    }
    
    if (_ios6FlatBlock)
    {
        [self ios6UpdateFlatBlock];
        return;
    }
    
    if (!self.boundItem.transparent)
        self.backgroundView.backgroundColor = presentation.pallete.collectionMenuCellBackgroundColor;
    
    self.selectedBackgroundView.backgroundColor = self.highlightDisabled ? [UIColor clearColor] : presentation.pallete.collectionMenuCellSelectionColor;
    _topStripeView.backgroundColor = presentation.pallete.collectionMenuSeparatorColor;
    _bottomStripeView.backgroundColor = presentation.pallete.collectionMenuSeparatorColor;
}

- (void)setHighlightDisabled:(bool)highlightDisabled
{
    _highlightDisabled = highlightDisabled;
    
    if (_ios6Artwork)
    {
        [self ios6UpdateBackgroundArtwork];
        return;
    }
    
    if (_ios6FlatBlock)
    {
        [self ios6UpdateFlatBlock];
        return;
    }
    
    self.selectedBackgroundView.backgroundColor = highlightDisabled ? [UIColor clearColor] : _presentation.pallete.collectionMenuCellSelectionColor;
}

- (void)setItemPosition:(int)itemPosition
{
    [self setItemPosition:itemPosition animated:false];
}

- (void)setItemPosition:(int)itemPosition animated:(bool)animated
{
    if (_itemPosition != itemPosition)
    {
        _itemPosition = itemPosition;
        if (animated)
        {
            [UIView animateWithDuration:0.25 animations:^
            {
                [self _updateStripes];
            }];
            [self setNeedsLayout];
        }
        else
        {
            [self _updateStripes];
            [self setNeedsLayout];
        }
    }
}

- (void)setIgnoreSeparatorInset:(bool)ignoreSeparatorInset
{
    _ignoreSeparatorInset = ignoreSeparatorInset;
    [self setNeedsLayout];
}

- (void)_updateStripes
{
    if (_ios6Artwork)
    {
        // The rounded artwork replaces both the fill and the hairlines, and it
        // depends on the position inside the block.
        [self ios6UpdateBackgroundArtwork];
        return;
    }
    
    if (_ios6FlatBlock)
    {
        // The drawn block fill and its inter-row hairline both depend on the
        // position inside the block.
        [self ios6UpdateFlatBlock];
        return;
    }
    
    _topStripeView.alpha = (_itemPosition & (TGCollectionItemViewPositionFirstInBlock | TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionMiddleInBlock)) == 0 ? 0.0f : 1.0f;
    _bottomStripeView.alpha = (_itemPosition & (TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionIncludeNextSeparator)) == 0 ? 0.0f : 1.0f;
    self.backgroundView.backgroundColor = _itemPosition == 0 ? [UIColor clearColor] : _presentation.pallete.collectionMenuCellBackgroundColor;
}

static void adjustSelectedBackgroundViewFrame(CGSize viewSize, int positionMask, UIEdgeInsets selectionInsets, UIView *backgroundView)
{
    CGRect frame = backgroundView.frame;
    
    CGFloat stripeHeight = TGScreenPixel;
    
    if ((positionMask & TGCollectionItemViewPositionFirstInBlock) && (positionMask & TGCollectionItemViewPositionLastInBlock))
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height;
    }
    else if (positionMask & (TGCollectionItemViewPositionLastInBlock | TGCollectionItemViewPositionIncludeNextSeparator))
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height;
    }
    else if (positionMask & TGCollectionItemViewPositionFirstInBlock)
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height + stripeHeight;
    }
    else
    {
        frame.origin.y = 0;
        frame.size.height = viewSize.height + stripeHeight;
    }
    
    frame.origin.y -= selectionInsets.top;
    frame.size.height += selectionInsets.top + selectionInsets.bottom;

    backgroundView.frame = frame;
}

/*
 * Frame of the rounded block inside the full width cell. The artwork carries the
 * borders, so both the background and the selection background use it verbatim
 * instead of the modern "extend by one hairline" trick.
 */
- (CGRect)ios6BlockFrame
{
    CGSize viewSize = self.bounds.size;
    CGFloat inset = TGIOS6ThemeGroupedInset();
    return CGRectMake(inset, 0.0f, MAX(0.0f, viewSize.width - inset * 2.0f), viewSize.height);
}

- (void)ios6LayoutBackgroundViews
{
    CGRect blockFrame = [self ios6BlockFrame];
    _ios6BackgroundView.frame = blockFrame;
    _ios6SelectedBackgroundView.frame = blockFrame;
    
    if (_ios6FlatBlock)
    {
        // Re-cut the rounded-corner masks for the current block size.
        [self ios6ApplyFlatMask:_ios6BackgroundMask toFrame:blockFrame];
        [self ios6ApplyFlatMask:_ios6SelectedMask toFrame:blockFrame];
        
        // Inter-row hairline, inset on the left to match the caption like the
        // stock iOS 6 grouped separator.
        CGFloat stripeHeight = TGScreenPixel;
        CGFloat separatorInset = !_ignoreSeparatorInset ? _separatorInset : 0.0f;
        _bottomStripeView.frame = CGRectMake(separatorInset, blockFrame.size.height - stripeHeight, MAX(0.0f, blockFrame.size.width - separatorInset), stripeHeight);
    }
}

/*
 * A pressed iOS 6 grouped row turns blue and inverts its whole content to white.
 * UITableViewCell did this for free; UICollectionViewCell does not, so the
 * highlighted state is pushed into the labels here. Item views only have to set
 * highlightedTextColor, exactly as the legacy cells did.
 */
- (void)ios6PropagateHighlightedState:(bool)highlighted toView:(UIView *)view
{
    for (UIView *subview in view.subviews)
    {
        // The block artwork is driven by -ios6UpdateBackgroundArtwork, and an
        // image view without a highlighted image renders nothing at all while
        // highlighted, so only views that opted in are switched over.
        if (subview == _ios6BackgroundView || subview == _ios6SelectedBackgroundView)
            continue;
        
        if ([subview isKindOfClass:[UILabel class]])
        {
            UILabel *label = (UILabel *)subview;
            if (label.highlightedTextColor != nil)
                label.highlighted = highlighted;
        }
        else if ([subview isKindOfClass:[UIImageView class]])
        {
            UIImageView *imageView = (UIImageView *)subview;
            if (imageView.highlightedImage != nil)
                imageView.highlighted = highlighted;
        }
        
        [self ios6PropagateHighlightedState:highlighted toView:subview];
    }
}

- (void)ios6UpdateHighlightedState
{
    bool highlighted = (self.highlighted || self.selected) && !self.highlightDisabled;
    [self ios6PropagateHighlightedState:highlighted toView:self.contentView];
    [self ios6PropagateHighlightedState:highlighted toView:self];
}

- (void)setSelected:(BOOL)selected
{
    [super setSelected:selected];
    
    if (_ios6Artwork || _ios6FlatBlock)
        [self ios6UpdateHighlightedState];
    
    if (selected)
    {
        if (_ios6Artwork || _ios6FlatBlock)
            [self ios6LayoutBackgroundViews];
        else
            adjustSelectedBackgroundViewFrame(self.frame.size, _itemPosition, _selectionInsets, self.selectedBackgroundView);
        
        [self adjustOrdering];
    }
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    
    if (_ios6Artwork || _ios6FlatBlock)
        [self ios6UpdateHighlightedState];
    
    if (highlighted)
    {
        if (_ios6Artwork || _ios6FlatBlock)
            [self ios6LayoutBackgroundViews];
        else
            adjustSelectedBackgroundViewFrame(self.frame.size, _itemPosition, _selectionInsets, self.selectedBackgroundView);
        
        [self adjustOrdering];
    }
}

- (void)adjustOrdering
{
    Class UITableViewCellClass = [UICollectionViewCell class];
    Class UISearchBarClass = [UISearchBar class];
    int maxCellIndex = 0;
    int index = -1;
    int selfIndex = 0;
    for (UIView *view in self.superview.subviews)
    {
        index++;
        if ([view isKindOfClass:UITableViewCellClass] || [view isKindOfClass:UISearchBarClass])
        {
            maxCellIndex = index;
            
            if (view == self)
                selfIndex = index;
        }
    }
    
    if (selfIndex < maxCellIndex)
    {
        [self.superview insertSubview:self atIndex:maxCellIndex];
    }
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize viewSize = self.bounds.size;
    
    if (_ios6Artwork || _ios6FlatBlock)
    {
        // Both stripe views stay hidden (artwork) or are placed by
        // ios6LayoutBackgroundViews (flat block), so there is nothing else to place.
        [self ios6LayoutBackgroundViews];
        return;
    }
    
    adjustSelectedBackgroundViewFrame(viewSize, _itemPosition, _selectionInsets, self.selectedBackgroundView);
    
    static CGFloat stripeHeight = 0.0f;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        stripeHeight = TGScreenPixel;
    });
    
    CGFloat separatorInset = !_ignoreSeparatorInset ? _separatorInset + self.safeAreaInset.left : 0.0f;
    
    if (_itemPosition & TGCollectionItemViewPositionFirstInBlock)
        _topStripeView.frame = CGRectMake(0, 0, viewSize.width, stripeHeight);
    else
        _topStripeView.frame = CGRectMake(separatorInset, 0, viewSize.width - separatorInset, stripeHeight);
    
    if (_itemPosition & TGCollectionItemViewPositionLastInBlock)
        _bottomStripeView.frame = CGRectMake(0, viewSize.height - stripeHeight, viewSize.width, stripeHeight);
    else if (_itemPosition & TGCollectionItemViewPositionIncludeNextSeparator)
        _bottomStripeView.frame = CGRectMake(separatorInset, viewSize.height - stripeHeight, viewSize.width - separatorInset, stripeHeight);
}

@end
