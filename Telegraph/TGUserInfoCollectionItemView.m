#import "TGUserInfoCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGTextField.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGIOS6Theme.h"

#import "TGSynchronizeContactsActor.h"

#import "TGPresentation.h"
#import "TGUserBadgeManager.h"
#import "TGCustomAlertView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryTransitionView.h"

@interface TGLetteredAvatarView (TGModernGalleryTransition) <TGModernGalleryTransitionView>

@end

@implementation TGLetteredAvatarView (TGModernGalleryTransition)

- (UIImage *)transitionImage
{
    return self.image;
}

@end

@interface TGUserInfoCollectionItemView () <UITextFieldDelegate>
{
    TGLetteredAvatarView *_avatarView;
    UILabel *_nameLabel;
    UILabel *_statusLabel;
    UILabel *_phoneLabel;
    UILabel *_usernameLabel;
    CGSize _avatarOffset;
    CGSize _nameOffset;
    
    NSString *_firstName;
    NSString *_lastName;
    
    TGTextField *_firstNameField;
    TGTextField *_lastNameField;
    
    bool _editing;
    bool _showCameraIcon;
    
    bool _multilineName;
    
    UIView *_editingFirstNameSeparator;
    UIView *_editingLastNameSeparator;
    
    UIImageView *_avatarIconView;
    UIImageView *_avatarOverlay;
    UIActivityIndicatorView *_activityIndicator;
    bool _avatarPlaceholderDisabled;
    
    int32_t _uidForPlaceholderCalculation;
    
    UIImageView *_verifiedIcon;

    /* Custom badge from the badge server; nil when the user has none. */
    UIImageView *_userBadgeView;
    id _badgeObserver;
    /* Needed for badges granted by @username rather than by numeric id. */
    NSString *_badgeUsername;
    UIImageView *_disclosureIndicator;
    
    TGModernButton *_callButton;
}

@end

@implementation TGUserInfoCollectionItemView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {   
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectMake(15, 15 + TGScreenPixel, 66, 66)];
        [_avatarView setSingleFontSize:28.0f doubleFontSize:28.0f useBoldFont:false];
        
        /*
         * iOS 6 profiles show a rounded square avatar, not a circle. The same
         * treatment the classic dialog list uses is applied here: the layer is
         * rounded and the image is requested unmasked, see -setAvatarUri:.
         */
        if (self.ios6Style)
        {
            _avatarView.clipsToBounds = true;
            _avatarView.layer.cornerRadius = 7.0f;
        }
        
        _avatarView.fadeTransition = true;
        _avatarView.userInteractionEnabled = true;
        [_avatarView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(avatarTapGesture:)]];
        [self addSubview:_avatarView];
        
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.backgroundColor = [UIColor clearColor];
        _nameLabel.textColor = [UIColor blackColor];
        _nameLabel.font = TGMediumSystemFontOfSize(20);
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _nameLabel.numberOfLines = 1;
        [self addSubview:_nameLabel];
        
        _statusLabel = [[UILabel alloc] init];
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.font = TGSystemFontOfSize(15.0f);
        [self addSubview:_statusLabel];
        
        _firstNameField = [[TGTextField alloc] init];
        _firstNameField.placeholder = TGLocalized(@"UserInfo.FirstNamePlaceholder");
        _firstNameField.placeholderFont = TGSystemFontOfSize(17.0f);
        _firstNameField.placeholderColor = UIColorRGB(0xc7c7cd);
        [_firstNameField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];
        _firstNameField.textColor = [UIColor blackColor];
        _firstNameField.font = TGSystemFontOfSize(17.0f);
        _firstNameField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        if (TGIsRTL())
            _firstNameField.textAlignment = NSTextAlignmentRight;
        else if (iosMajorVersion() >= 7)
            _firstNameField.textAlignment = NSTextAlignmentNatural;
        _firstNameField.alpha = 0.0f;
        _firstNameField.hidden = true;
        _firstNameField.autocorrectionType = UITextAutocorrectionTypeNo;
        _firstNameField.spellCheckingType = UITextSpellCheckingTypeNo;
        [self addSubview:_firstNameField];
        
        _lastNameField = [[TGTextField alloc] init];
        _lastNameField.placeholder = TGLocalized(@"UserInfo.LastNamePlaceholder");
        _lastNameField.placeholderFont = TGSystemFontOfSize(17.0f);
        _lastNameField.placeholderColor = UIColorRGB(0xc7c7cd);
        [_lastNameField addTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];
        _lastNameField.textColor = [UIColor blackColor];
        _lastNameField.font = TGSystemFontOfSize(17.0f);
        _lastNameField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        if (TGIsRTL())
            _lastNameField.textAlignment = NSTextAlignmentRight;
        else if (iosMajorVersion() >= 7)
            _lastNameField.textAlignment = NSTextAlignmentNatural;
        _lastNameField.alpha = 0.0f;
        _lastNameField.hidden = true;
        _lastNameField.autocorrectionType = UITextAutocorrectionTypeNo;
        _lastNameField.spellCheckingType = UITextSpellCheckingTypeNo;
        [self addSubview:_lastNameField];
        
        _editingFirstNameSeparator = [[UIView alloc] init];
        _editingFirstNameSeparator.backgroundColor = TGSeparatorColor();
        _editingFirstNameSeparator.hidden = true;
        _editingFirstNameSeparator.alpha = 0.0f;
        [self addSubview:_editingFirstNameSeparator];
        
        _editingLastNameSeparator = [[UIView alloc] init];
        _editingLastNameSeparator.backgroundColor = TGSeparatorColor();
        _editingLastNameSeparator.hidden = true;
        _editingLastNameSeparator.alpha = 0.0f;
        //[self addSubview:_editingLastNameSeparator];
        
        _callButton = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 44.0f, 44.0f)];
        _callButton.adjustsImageWhenHighlighted = false;
        _callButton.exclusiveTouch = true;
        _callButton.hidden = true;
        [_callButton addTarget:self action:@selector(callButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_callButton];
    }
    return self;
}

- (void)dealloc
{
    _firstNameField.delegate = nil;
    [_firstNameField removeTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];
    _lastNameField.delegate = nil;
    [_lastNameField removeTarget:self action:@selector(textFieldDidChange:) forControlEvents:UIControlEventEditingChanged];

    if (_badgeObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_badgeObserver];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    /*
     * The profile header is a grouped block too, so in the iOS 6 chrome its text
     * follows the legacy grouped palette (dark caption on the white artwork)
     * instead of the modern one, which would be light grey in a dark theme.
     */
    bool ios6 = self.ios6Style;
    UIColor *textColor = ios6 ? TGIOS6ThemeGroupedCellTextColor() : presentation.pallete.collectionMenuTextColor;
    UIColor *variantColor = ios6 ? TGIOS6ThemeGroupedCellVariantColor() : presentation.pallete.collectionMenuVariantColor;
    
    _nameLabel.textColor = textColor;
    _phoneLabel.textColor = variantColor;
    _usernameLabel.textColor = variantColor;
    _verifiedIcon.image = presentation.images.profileVerifiedIcon;
    
    UIImage *ios6DisclosureImage = ios6 ? TGIOS6ThemeGroupedDisclosureImage(false) : nil;
    if (ios6DisclosureImage != nil)
    {
        _disclosureIndicator.image = ios6DisclosureImage;
        _disclosureIndicator.highlightedImage = TGIOS6ThemeGroupedDisclosureImage(true);
    }
    else
    {
        _disclosureIndicator.image = presentation.images.collectionMenuDisclosureIcon;
    }
    
    _firstNameField.textColor = textColor;
    _firstNameField.placeholderColor = presentation.pallete.collectionMenuPlaceholderColor;
    _lastNameField.textColor = textColor;
    _lastNameField.placeholderColor = presentation.pallete.collectionMenuPlaceholderColor;
    
    _firstNameField.keyboardAppearance = presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    _lastNameField.keyboardAppearance = presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    
    // The editing separators sit on top of the white grouped artwork, where the
    // modern dark-theme hairline would be invisible.
    UIColor *separatorColor = ios6 ? TGIOS6ThemeGroupedSeparatorColor() : presentation.pallete.collectionMenuSeparatorColor;
    _editingFirstNameSeparator.backgroundColor = separatorColor;
    _editingLastNameSeparator.backgroundColor = separatorColor;
    
    [_callButton setImage:presentation.images.profileCallIcon forState:UIControlStateNormal];
}

- (void)setMultilineName:(bool)multilineName
{
    _multilineName = multilineName;
    _nameLabel.numberOfLines = multilineName ? 2 : 1;
    [self setNeedsLayout];
}

- (void)setAvatarHidden:(bool)hidden animated:(bool)animated
{
    if (animated)
    {
        _avatarView.alpha = hidden ? 0.0f : 1.0f;
        [UIView animateWithDuration:0.2 animations:^
        {
            _avatarOverlay.alpha = hidden ? 0.0f : 1.0f;;
            _avatarIconView.alpha = hidden ? 0.0f : 1.0f;;
        }];
    }
    else
    {
        CGFloat alpha = hidden ? 0.0f : 1.0f;
        _avatarView.alpha = alpha;
        _avatarOverlay.alpha = alpha;
        _avatarIconView.alpha = alpha;
    }
}

- (id)avatarView
{
    return _avatarView;
}

- (void)callButtonPressed
{
    [_itemHandle requestAction:@"callTapped" options:nil];
}

- (void)makeNameFieldFirstResponder
{
    [_firstNameField becomeFirstResponder];
}

- (void)setShowDisclosureIndicator:(bool)show
{
    if (_disclosureIndicator == nil && show)
    {
        _disclosureIndicator = [[UIImageView alloc] initWithImage:self.presentation.images.collectionMenuDisclosureIcon];
        [self addSubview:_disclosureIndicator];
    }
    else if (!show)
    {
        [_disclosureIndicator removeFromSuperview];
        _disclosureIndicator = nil;
    }
}

- (void)setFirstName:(NSString *)firstName lastName:(NSString *)lastName uidForPlaceholderCalculation:(int32_t)uidForPlaceholderCalculation
{
    _uidForPlaceholderCalculation = uidForPlaceholderCalculation;
    
    [self updateUserBadge];
    
    _firstName = firstName;
    _lastName = lastName;
    
    NSString *nameText = nil;
    NSString *displayFirstName = firstName;
    NSString *displayLastName = lastName;
    if (TGIsKorean())
    {
        displayFirstName = lastName;
        displayLastName = firstName;
    }
    
    NSString *prefix = self.customProperties[@"prefix"];
    NSString *middleName = self.customProperties[@"middleName"];
    NSString *suffix = self.customProperties[@"suffix"];
    
    NSMutableArray *nameComponents = [[NSMutableArray alloc] init];
    if (prefix != nil)
        [nameComponents addObject:prefix];
    if (displayFirstName != nil)
        [nameComponents addObject:displayFirstName];
    if (middleName != nil)
        [nameComponents addObject:middleName];
    if (displayLastName != nil)
        [nameComponents addObject:displayLastName];
    if (suffix != nil)
        [nameComponents addObject:suffix];
    
    nameText = [nameComponents componentsJoinedByString:@" "];
    
    if (!TGStringCompare(nameText, _nameLabel.text))
    {
        _nameLabel.text = nameText;
        
        if (_avatarPlaceholderDisabled)
            [_avatarView setFirstName:nil lastName:nil];
        else
            [_avatarView setFirstName:firstName lastName:lastName];
        
        [self setNeedsLayout];
    }
    
    if (!_editing)
    {
        if (!TGStringCompare(firstName, _firstNameField.text))
        {
            _firstNameField.text = firstName;
            [self setNeedsLayout];
        }
        
        if (!TGStringCompare(lastName, _lastNameField.text))
        {
            _lastNameField.text = lastName;
            [self setNeedsLayout];
        }
    }
}

- (void)setDisableAvatarPlaceholder:(bool)disable
{
    _avatarPlaceholderDisabled = disable;
    
    if (disable)
        [_avatarView setFirstName:nil lastName:nil];
}

- (void)setShowCameraIcon:(bool)show
{
    _showCameraIcon = show;
    if (show)
    {
        [self avatarOverlay].hidden = !show;
        [self avatarIconView].hidden = !show;
    }
    else
    {
        _avatarOverlay.hidden = !show;
        _avatarIconView.hidden = !show;
    }
}

- (void)setEditing:(bool)editing animated:(bool)animated
{
    if (_editing != editing)
    {
        _editing = editing;
        
        _verifiedIcon.hidden = _editing;
        _userBadgeView.hidden = _editing;
        
        if (editing)
        {
            _firstNameField.hidden = false;
            _lastNameField.hidden = false;
            _editingFirstNameSeparator.hidden = false;
            _editingLastNameSeparator.hidden = false;
            _callButton.userInteractionEnabled = false;
            
            if (animated)
            {
                [UIView animateWithDuration:0.3 animations:^
                {
                    _nameLabel.alpha = 0.0f;
                    _statusLabel.alpha = 0.0f;
                    _callButton.alpha = 0.0f;
                    
                    _firstNameField.alpha = 1.0f;
                    _lastNameField.alpha = 1.0f;
                    _editingFirstNameSeparator.alpha = 1.0f;
                    _editingLastNameSeparator.alpha = 1.0f;
                }];
            }
            else
            {
                _nameLabel.alpha = 0.0f;
                _statusLabel.alpha = 0.0f;
                _callButton.alpha = 0.0f;
                
                _firstNameField.alpha = 1.0f;
                _lastNameField.alpha = 1.0f;
                _editingFirstNameSeparator.alpha = 1.0f;
                _editingLastNameSeparator.alpha = 1.0f;
            }
        }
        else
        {
            [self endEditing:true];
            
            _callButton.userInteractionEnabled = true;
            
            if (animated)
            {
                [UIView animateWithDuration:0.3 animations:^
                {
                    _nameLabel.alpha = 1.0f;
                    _statusLabel.alpha = 1.0f;
                    _callButton.alpha = 1.0f;
                    
                    _firstNameField.alpha = 0.0f;
                    _lastNameField.alpha = 0.0f;
                    _editingFirstNameSeparator.alpha = 0.0f;
                    _editingLastNameSeparator.alpha = 0.0f;
                } completion:^(BOOL finished)
                {
                    if (finished)
                    {
                        _firstNameField.hidden = true;
                        _lastNameField.hidden = true;
                        _editingFirstNameSeparator.hidden = true;
                        _editingLastNameSeparator.hidden = true;
                    }
                }];
            }
            else
            {
                _nameLabel.alpha = 1.0f;
                _statusLabel.alpha = 1.0f;
                _callButton.alpha = 1.0f;
                
                _firstNameField.alpha = 0.0f;
                _lastNameField.alpha = 0.0f;
                _editingFirstNameSeparator.alpha = 0.0f;
                _editingLastNameSeparator.alpha = 0.0f;
                
                _firstNameField.hidden = true;
                _lastNameField.hidden = true;
                _editingFirstNameSeparator.hidden = true;
                _editingLastNameSeparator.hidden = true;
            }
        }
        
        if (_avatarPlaceholderDisabled)
            [_avatarView setFirstName:nil lastName:nil];
        else
            [_avatarView setFirstName:_editing ? _firstNameField.text : _firstName lastName:_editing ? _lastNameField.text : _lastName];
    }
}

- (void)setStatus:(NSString *)status active:(bool)active
{
    if (!TGStringCompare(status, _statusLabel.text))
    {
        _statusLabel.text = status;
        _statusLabel.textColor = active ? self.presentation.pallete.accentColor : self.presentation.pallete.collectionMenuVariantColor;
        [self setNeedsLayout];
    }
}

- (void)setAvatarUri:(NSString *)avatarUri animated:(bool)animated synchronous:(bool)synchronous
{
    UIImage *placeholder = [self.presentation.images avatarPlaceholderWithDiameter:64.0f];

    UIImage *currentPlaceholder = [_avatarView currentImage];
    if (currentPlaceholder == nil)
        currentPlaceholder = placeholder;
    
    if (avatarUri.length == 0)
    {
        int uid = _avatarPlaceholderDisabled ? 0 : _uidForPlaceholderCalculation;
        NSString *firstName = _avatarPlaceholderDisabled ? nil : _firstName;
        NSString *lastName = _avatarPlaceholderDisabled ? nil : _lastName;
        [_avatarView loadUserPlaceholderWithSize:CGSizeMake(64.0f, 64.0f) uid:uid firstName:firstName lastName:lastName placeholder:placeholder];
    }
    else if (!TGStringCompare([_avatarView currentUrl], avatarUri))
    {
        _avatarView.fadeTransitionDuration = animated ? 0.3 : 0.1;
        _avatarView.contentHints = synchronous ? TGRemoteImageContentHintLoadFromDiskSynchronously : 0;
        // The "circle" processor bakes a round mask into the bitmap, so the iOS 6
        // rounded square asks for a plain scale and relies on the layer's corner
        // radius instead.
        [_avatarView loadImage:avatarUri filter:@"circle:64x64" placeholder:currentPlaceholder forceFade:animated];
    }
}

- (void)setAvatarImage:(UIImage *)avatarImage animated:(bool)__unused animated
{
    [_avatarView loadImage:avatarImage];
}

- (UIView *)avatarOverlay
{
    if (_avatarOverlay == nil)
    {
        static UIImage *overlayImage = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
        {
            UIGraphicsBeginImageContextWithOptions(CGSizeMake(64.0f, 64.0f), false, 0.0f);
            CGContextRef context = UIGraphicsGetCurrentContext();
            
            CGContextSetFillColorWithColor(context, UIColorRGBA(0x000000, 0.5f).CGColor);
            CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, 64.0f, 64.0f));
            
            overlayImage = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        });
        
        _avatarOverlay = [[UIImageView alloc] initWithImage:overlayImage];
        _avatarOverlay.frame = _avatarView.frame;
        _avatarOverlay.userInteractionEnabled = false;
        [self insertSubview:_avatarOverlay aboveSubview:_avatarView];
    }
    
    return _avatarOverlay;
}

- (UIImageView *)avatarIconView
{
    if (_avatarIconView == nil)
    {
        _avatarIconView = [[UIImageView alloc] initWithImage:TGImageNamed(@"SettingsCameraIcon")];
        _avatarIconView.center = CGPointMake(CGRectGetMidX(_avatarView.frame), CGRectGetMidY(_avatarView.frame));
        [self insertSubview:_avatarIconView aboveSubview:_avatarOverlay];
    }
    return _avatarIconView;
}

- (void)setUpdatingAvatar:(bool)updatingAvatar animated:(bool)animated
{
    if (updatingAvatar)
    {
        UIView *avatarOverlay = [self avatarOverlay];
        
        if (_activityIndicator == nil)
        {
            _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
            _activityIndicator.userInteractionEnabled = false;
            CGRect activityFrame = _activityIndicator.frame;
            activityFrame.origin = CGPointMake(_avatarView.frame.origin.x + CGFloor((_avatarView.frame.size.width - activityFrame.size.width) / 2.0f), _avatarView.frame.origin.y + CGFloor((_avatarView.frame.size.height - activityFrame.size.height) / 2.0f));
            _activityIndicator.frame = activityFrame;
            [self insertSubview:_activityIndicator aboveSubview:avatarOverlay];
        }
        
        _activityIndicator.hidden = false;
        [_activityIndicator startAnimating];
        
        if (animated)
        {
            avatarOverlay.alpha = 0.0f;
            _activityIndicator.alpha = 0.0f;
            [UIView animateWithDuration:0.3 animations:^
            {
                _avatarIconView.alpha = 0.0f;
                avatarOverlay.alpha = 1.0f;
                _activityIndicator.alpha = 1.0f;
            }];
        }
        else
        {
            _avatarIconView.alpha = 0.0f;
            avatarOverlay.alpha = 1.0f;
            _activityIndicator.alpha = 1.0f;
        }
    }
    else if (_avatarOverlay != nil)
    {
        if (animated)
        {
            [UIView animateWithDuration:0.3 animations:^
            {
                if (!_showCameraIcon)
                    _avatarOverlay.alpha = 0.0f;
                else
                    [self avatarIconView].alpha = 1.0f;
                _activityIndicator.alpha = 0.0f;
            } completion:^(BOOL finished) {
                if (finished)
                    [_activityIndicator stopAnimating];
            }];
        }
        else
        {
            if (!_showCameraIcon)
                _avatarOverlay.alpha = 0.0f;
            else
                [self avatarIconView].alpha = 1.0f;
            [_activityIndicator stopAnimating];
            _activityIndicator.alpha = 0.0f;
        }
    }
}

- (void)setAvatarOffset:(CGSize)avatarOffset
{
    _avatarOffset = avatarOffset;
    
    [self setNeedsLayout];
}

- (void)setNameOffset:(CGSize)nameOffset
{
    _nameOffset = nameOffset;
    
    [self setNeedsLayout];
}

- (void)setShowCall:(bool)showCall
{
    _callButton.hidden = !showCall;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGRect bounds = self.bounds;
    
    _avatarView.frame = CGRectMake(15.0f + _avatarOffset.width + self.safeAreaInset.left, 16.0f + _avatarOffset.height, 66.0f, 66.0f);
    
    _callButton.frame = CGRectMake(self.frame.size.width - 57.0f - self.safeAreaInset.right, 25.0f, _callButton.frame.size.width, _callButton.frame.size.height);
    
    _disclosureIndicator.frame = CGRectMake(bounds.size.width - _disclosureIndicator.frame.size.width - 15 - self.safeAreaInset.right, CGFloor((bounds.size.height - _disclosureIndicator.frame.size.height) / 2), _disclosureIndicator.frame.size.width, _disclosureIndicator.frame.size.height);
    
    CGFloat maxNameWidth = bounds.size.width - 92 - 14 - self.safeAreaInset.left - self.safeAreaInset.right;
    CGFloat maxStatusWidth = bounds.size.width - 92 - 14 - self.safeAreaInset.left - self.safeAreaInset.right;
    
    if (_verifiedIcon.superview != nil) {
        maxNameWidth -= _verifiedIcon.bounds.size.width + 5.0f;
    }
    if (_userBadgeView.superview != nil && !_userBadgeView.hidden) {
        maxNameWidth -= _userBadgeView.bounds.size.width + 5.0f;
    }
    if (!_callButton.hidden) {
        maxNameWidth -= 54.0f;
        maxStatusWidth -= 54.0f;
    }
    
    if (_disclosureIndicator != nil) {
        maxStatusWidth -= 40.0f;
    }
    
    CGSize nameSize = [_nameLabel sizeThatFits:CGSizeMake(maxNameWidth, CGFLOAT_MAX)];
    nameSize.width = MIN(nameSize.width, maxNameWidth);
    if (nameSize.height < FLT_EPSILON)
    {
        NSString *currentText = _nameLabel.text;
        _nameLabel.text = @" ";
        nameSize = [_nameLabel sizeThatFits:CGSizeMake(maxNameWidth, CGFLOAT_MAX)];
        _nameLabel.text = currentText;
    }
    
    CGFloat nameY = (_statusLabel.text.length > 0 || _phoneLabel != nil || _usernameLabel != nil) ? 81.0f : 98.0f;
    
    nameSize.width = MIN(nameSize.width, maxNameWidth);
    CGRect nameLabelFrame = CGRectMake(92 + _nameOffset.width + self.safeAreaInset.left, floor((nameY - nameSize.height) / 2.0f) + _nameOffset.height, nameSize.width, nameSize.height);
    _nameLabel.frame = nameLabelFrame;
    
    
    CGSize statusLabelSize = [_statusLabel sizeThatFits:CGSizeMake(maxStatusWidth, 1000)];
    statusLabelSize.width = MIN(statusLabelSize.width, maxStatusWidth);
    CGRect statusLabelFrame = CGRectMake(92 + _nameOffset.width + self.safeAreaInset.left, CGRectGetMaxY(nameLabelFrame) + 2.0f, statusLabelSize.width, statusLabelSize.height);
    _statusLabel.frame = statusLabelFrame;
    
    if (_phoneLabel != nil)
    {
        CGSize phoneLabelSize = [_phoneLabel sizeThatFits:CGSizeMake(maxStatusWidth, 1000)];
        phoneLabelSize.width = MIN(phoneLabelSize.width, maxStatusWidth);
        CGRect phoneLabelFrame = CGRectMake(92 + _nameOffset.width + self.safeAreaInset.left, 53 + _nameOffset.height, phoneLabelSize.width, phoneLabelSize.height);
        _phoneLabel.frame = phoneLabelFrame;
    }
    
    if (_usernameLabel != nil)
    {
        CGSize usernameLabelSize = [_usernameLabel sizeThatFits:CGSizeMake(maxStatusWidth, 1000)];
        usernameLabelSize.width = MIN(usernameLabelSize.width, maxStatusWidth);
        
        _nameLabel.frame = CGRectOffset(_nameLabel.frame, 0.0f, -11.0f);
        _phoneLabel.frame = CGRectOffset(_phoneLabel.frame, 0.0f, -11.0f);
        
        CGRect usernameLabelFrame = CGRectMake(92 + _nameOffset.width + self.safeAreaInset.left, 62 + _nameOffset.height + TGScreenPixel, usernameLabelSize.width, usernameLabelSize.height);
        _usernameLabel.frame = usernameLabelFrame;
        
    }
    
    CGFloat fieldLeftPadding = 100.0f + self.safeAreaInset.left;
    
    CGRect firstNameFieldFrame = CGRectMake(fieldLeftPadding + 13.0f, 12 + TGScreenPixel, bounds.size.width - fieldLeftPadding - 14.0f - 13.0f, 30);
    _firstNameField.frame = firstNameFieldFrame;
    
    CGRect lastNameFieldFrame = CGRectMake(fieldLeftPadding + 13.0f, 56 + TGScreenPixel, bounds.size.width - fieldLeftPadding - 14.0f - 13.0f, 30);
    _lastNameField.frame = lastNameFieldFrame;
    
    CGFloat separatorHeight = TGScreenPixel;
    _editingFirstNameSeparator.frame = CGRectMake(fieldLeftPadding, 49.0f, bounds.size.width - fieldLeftPadding, separatorHeight);
    _editingLastNameSeparator.frame = CGRectMake(fieldLeftPadding, 88.0f, bounds.size.width - fieldLeftPadding, separatorHeight);
    
    // The username branch above nudges the name up, so use the live frame rather
    // than the local copy taken before that adjustment.
    nameLabelFrame = _nameLabel.frame;
    
    if (_verifiedIcon.superview != nil) {
        _verifiedIcon.frame = CGRectOffset(_verifiedIcon.bounds, nameLabelFrame.origin.x + nameLabelFrame.size.width + 4.0f, nameLabelFrame.origin.y + 4.0f + TGScreenPixel);
    }
    
    if (_userBadgeView.superview != nil && !_userBadgeView.hidden) {
        // Height follows the cap height of the name, width follows the artwork's
        // aspect ratio, and the badge is centred on the label rather than pinned
        // to its top edge, which made it hang below short names.
        CGFloat badgeHeight = MIN(22.0f, MAX(16.0f, CGFloor(nameLabelFrame.size.height * 0.82f)));
        CGSize imageSize = _userBadgeView.image.size;
        CGFloat badgeWidth = imageSize.height > FLT_EPSILON ? CGFloor(imageSize.width * badgeHeight / imageSize.height) : badgeHeight;
        badgeWidth = MIN(MAX(badgeWidth, 14.0f), 96.0f);
        
        CGFloat badgeX = nameLabelFrame.origin.x + nameLabelFrame.size.width + 4.0f;
        if (_verifiedIcon.superview != nil)
            badgeX = CGRectGetMaxX(_verifiedIcon.frame) + 3.0f;
        
        CGFloat badgeY = CGFloor(CGRectGetMidY(nameLabelFrame) - badgeHeight / 2.0f);
        _userBadgeView.frame = CGRectMake(badgeX, badgeY, badgeWidth, badgeHeight);
    }
    
    _avatarOverlay.frame = _avatarView.frame;
    _avatarIconView.center = CGPointMake(CGRectGetMidX(_avatarView.frame), CGRectGetMidY(_avatarView.frame));
}

#pragma mark -

- (void)userBadgeTapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateRecognized)
        return;

    NSString *title = [[TGUserBadgeManager instance] badgeNameForUserId:_uidForPlaceholderCalculation username:_badgeUsername];
    if (title.length == 0)
        return;

    [TGCustomAlertView presentAlertWithTitle:title message:nil cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)avatarTapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized)
    {
        [_itemHandle requestAction:@"avatarTapped" options:nil];
    }
}

- (void)textFieldDidChange:(UITextField *)textField
{
    if (textField == _firstNameField || textField == _lastNameField)
    {
        if (textField.text.length > 64)
            textField.text = [textField.text substringToIndex:64];
     
        if (_editing)
        {
            NSString *nameText = nil;
            if (_firstNameField.text.length != 0 && _lastNameField.text.length != 0)
                nameText = [[NSString alloc] initWithFormat:@"%@ %@", _firstNameField.text, _lastNameField.text];
            else if (_firstNameField.text != nil)
                nameText = _firstNameField.text;
            else if (_lastNameField.text != nil)
                nameText = _lastNameField.text;
            
            _nameLabel.text = nameText;
            
            if (_editing)
                [_avatarView setFirstName:_firstNameField.text lastName:_lastNameField.text];
            
            [self setNeedsLayout];
            
            [_itemHandle requestAction:@"editingNameChanged" options:@{@"field": textField == _firstNameField ? @"firstName" : @"lastName", @"text": textField.text == nil ? @"" : textField.text}];
        }
    }
}

#pragma mark - Custom badge

/*
 * Badges are granted per user id by the badge server, so the view is created
 * lazily and torn down when the item view is reused for another user.
 */
- (void)updateUserBadge
{
    if (_badgeObserver == nil)
    {
        // The artwork may still be downloading when the screen first appears.
        __weak TGUserInfoCollectionItemView *weakSelf = self;
        _badgeObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGUserBadgesUpdatedNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *notification)
        {
            __strong TGUserInfoCollectionItemView *strongSelf = weakSelf;
            [strongSelf updateUserBadge];
        }];
    }

    UIImage *badgeImage = [[TGUserBadgeManager instance] badgeImageForUserId:_uidForPlaceholderCalculation username:_badgeUsername];

    if (badgeImage == nil)
    {
        if (_userBadgeView.superview != nil)
        {
            [_userBadgeView removeFromSuperview];
            _userBadgeView = nil;
            [self setNeedsLayout];
        }

        if (_uidForPlaceholderCalculation != 0)
            [[TGUserBadgeManager instance] refresh];

        return;
    }

    if (_userBadgeView == nil)
    {
        _userBadgeView = [[UIImageView alloc] init];
        _userBadgeView.contentMode = UIViewContentModeScaleAspectFit;
        // Tapping a badge explains what it is, so it must accept touches; with
        // interaction disabled the tap fell through to the row instead.
        _userBadgeView.userInteractionEnabled = true;
        [_userBadgeView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(userBadgeTapGesture:)]];
    }
    if (_userBadgeView.superview == nil)
        [self.contentView addSubview:_userBadgeView];

    _userBadgeView.image = badgeImage;
    _userBadgeView.hidden = _editing;
    [self setNeedsLayout];
}

- (void)setIsVerified:(bool)isVerified {
    if (_isVerified != isVerified) {
        _isVerified = isVerified;
        
        if (_isVerified) {
            if (_verifiedIcon == nil) {
                _verifiedIcon = [[UIImageView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 16.0f, 16.0f)];
                _verifiedIcon.image = self.presentation.images.profileVerifiedIcon;
            }
            if (_verifiedIcon.superview == nil) {
                [self.contentView addSubview:_verifiedIcon];
            }
        } else if (_verifiedIcon.superview != nil) {
            [_verifiedIcon removeFromSuperview];
        }
        
        [self setNeedsLayout];
    }
}

- (void)setPhoneNumber:(NSString *)phoneNumber
{
    if (_phoneLabel == nil && phoneNumber.length > 0)
    {
        _phoneLabel = [[UILabel alloc] init];
        _phoneLabel.backgroundColor = [UIColor clearColor];
        _phoneLabel.font = TGSystemFontOfSize(15.0f);
        _phoneLabel.textColor = self.presentation.pallete.collectionMenuVariantColor;
        [self addSubview:_phoneLabel];
    }
    
    if (_phoneLabel != nil)
    {
        _phoneLabel.text = phoneNumber;
        [self setNeedsLayout];
    }
}

- (void)setBadgeUsername:(NSString *)badgeUsername
{
    if (badgeUsername == _badgeUsername || [badgeUsername isEqualToString:_badgeUsername])
        return;

    _badgeUsername = [badgeUsername copy];
    [self updateUserBadge];
}

- (void)setUsername:(NSString *)username
{
    [self setBadgeUsername:username];

    if (_usernameLabel == nil && username.length > 0)
    {
        _usernameLabel = [[UILabel alloc] init];
        _usernameLabel.backgroundColor = [UIColor clearColor];
        _usernameLabel.font = TGSystemFontOfSize(15.0f);
        _usernameLabel.textColor = self.presentation.pallete.collectionMenuVariantColor;
        [self addSubview:_usernameLabel];
    }
    
    if (_usernameLabel != nil)
    {
        _usernameLabel.text = username;
        [self setNeedsLayout];
    }
}

- (void)copyPhoneNumber:(id)__unused sender
{
    [[UIPasteboard generalPasteboard] setString:_phoneLabel.text];
}

- (void)copyUsername:(id)__unused sender
{
    [[UIPasteboard generalPasteboard] setString:_usernameLabel.text];
}

@end
