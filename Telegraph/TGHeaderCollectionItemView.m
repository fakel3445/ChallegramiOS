#import "TGHeaderCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGIOS6Theme.h"

#import "TGPresentation.h"

@interface TGHeaderCollectionItemView ()
{
    UILabel *_label;
}

@end

@implementation TGHeaderCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
        _label = [[UILabel alloc] init];
        _label.backgroundColor = [UIColor clearColor];
        // iOS 6 grouped section headers are bold and embossed, the modern ones
        // are a small flat caption.
        _label.font = self.ios6Style ? TGBoldSystemFontOfSize(17.0f) : TGSystemFontOfSize(14.0f);
        _label.textAlignment = NSTextAlignmentLeft;
        _label.lineBreakMode = NSLineBreakByTruncatingTail;
        _label.numberOfLines = 1;
        
        if (self.ios6Style)
        {
            _label.shadowColor = TGIOS6ThemeGroupedHeaderShadowColor();
            _label.shadowOffset = TGIOS6ThemeGroupedCaptionShadowOffset();
        }
        
        [self addSubview:_label];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _label.textColor = self.ios6Style ? TGIOS6ThemeGroupedHeaderTextColor() : presentation.pallete.collectionMenuCommentColor;
}

- (void)setTitle:(NSString *)title
{
    _label.text = title;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    // The header caption sits slightly outside the grouped block, at 19pt rather
    // than at the 21pt the rows use.
    CGFloat leftInset = 15.0f + self.safeAreaInset.left - (self.ios6Style ? 2.0f : 0.0f);
    
    CGSize labelSize = [_label sizeThatFits:CGSizeMake(self.bounds.size.width - 30.0f, CGFLOAT_MAX)];
    // Bottom-aligned in the taller iOS 6 header, so the caption hugs the block
    // that follows it.
    CGFloat labelY = self.ios6Style ? MAX(0.0f, self.bounds.size.height - labelSize.height - 4.0f) : 0.0f;
    _label.frame = CGRectMake(leftInset, labelY, labelSize.width, labelSize.height);
}

@end
