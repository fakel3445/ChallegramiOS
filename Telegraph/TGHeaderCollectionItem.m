/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGHeaderCollectionItem.h"

#import "TGHeaderCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGIOS6Theme.h"

@interface TGHeaderCollectionItem ()
{
    NSString *_title;
}

@end

@implementation TGHeaderCollectionItem

- (instancetype)initWithTitle:(NSString *)title
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
        
        _title = title;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGHeaderCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    // The iOS 6 grouped header is a bold 17pt caption and needs more room than
    // the modern flat 14pt one.
    return CGSizeMake(containerSize.width, TGIOS6ThemeEnabled() ? 30.0f : 22.0f);
}

- (void)bindView:(TGHeaderCollectionItemView *)view
{
    [super bindView:view];
    
    [view setTitle:_title];
}

- (void)setTitle:(NSString *)title
{
    if (!TGStringCompare(_title, title))
    {
        _title = title;
        
        [((TGHeaderCollectionItemView *)[self boundView]) setTitle:_title];
    }
}

@end
