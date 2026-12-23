#import "SearchBar_Private.h"
#import "TextEditing_Private.h"

@implementation UISearchTextField
@end

@interface UISearchBar () <UITextFieldDelegate>
@end
@implementation UISearchBar {
  UISearchTextField *_field;
  NSString *_cancelButtonText;
  UIButton *_cancelButton, *_bookmark;
  UISegmentedControl *_scopes;
  UILabel *_promptLabel;
  UIView *_backdrop;
  __weak id<ApxSearchBarOwner> _owner;
  UIView *_accessory;
}
@dynamic tintColor;

- (void)_apxSetUp {
  _enabled = _translucent = YES;
  _backdrop = [[UIView alloc] initWithFrame:self.bounds];
  _backdrop.userInteractionEnabled = NO;
  [self addSubview:_backdrop];
  _field = [[UISearchTextField alloc] initWithFrame:CGRectZero];
  _field.font = [UIFont systemFontOfSize:17];
  _field.backgroundColor = UIColor.tertiarySystemFillColor;
  _field.layer.cornerRadius = 10;
  _field.clipsToBounds = YES;
  _field.returnKeyType = UIReturnKeySearch;
  _field.clearButtonMode = UITextFieldViewModeWhileEditing;
  _field.enablesReturnKeyAutomatically = YES;
  UIImageView *glass = [[UIImageView alloc] initWithImage:apx_glyph(ApxGlyphSearch, 17)];
  glass.tintColor = UIColor.secondaryLabelColor;
  glass.contentMode = UIViewContentModeCenter;
  glass.frame = CGRectMake(0, 0, 30, 30);
  _field.leftView = glass;
  _field.leftViewMode = UITextFieldViewModeAlways;
  _field.placeholder = apx_kit_string(@"Search");
  _field.delegate = self;
  [_field addTarget:self action:@selector(_apxTextChanged) forControlEvents:UIControlEventEditingChanged];
  [self addSubview:_field];
}
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) [self _apxSetUp];
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    [self _apxSetUp];
    NSString *text = [c decodeObjectForKey:@"UIText"], *placeholder = [c decodeObjectForKey:@"UIPlaceholder"];
    if (text) self.text = text;
    if (placeholder) self.placeholder = placeholder;
    self.showsCancelButton = [c decodeBoolForKey:@"UIShowsCancelButton"];
    self.scopeButtonTitles = [c decodeObjectForKey:@"UIScopeButtonTitles"];
    self.showsScopeBar = [c decodeBoolForKey:@"UIShowsScopeBar"];
    apx_nib_decode_text_traits(self, c);
  }
  return self;
}
- (id<ApxSearchBarOwner>)_apxOwner { return _owner; }
- (void)set_apxOwner:(id<ApxSearchBarOwner>)owner { _owner = owner; }
- (UISearchTextField *)searchTextField { return _field; }
// Private on iOS too, for valueForKey: and setValue:forKey: of apps.
- (UISearchTextField *)searchField { return _field; }
- (UISearchTextField *)_searchBarTextField { return _field; }
- (UIButton *)cancelButton { return _cancelButton; }
- (NSString *)cancelButtonText { return _cancelButtonText; }
- (void)setCancelButtonText:(NSString *)text {
  _cancelButtonText = [text copy];
  [_cancelButton setTitle:text ?: apx_kit_string(@"Cancel") forState:UIControlStateNormal];
  [self setNeedsLayout];
}
- (UIBarPosition)barPosition {
  id<UISearchBarDelegate> d = _delegate;
  return [d respondsToSelector:@selector(positionForBar:)] ? [d positionForBar:self] : UIBarPositionAny;
}
- (NSString *)text { return _field.text; }
- (void)setText:(NSString *)text {
  NSString *before = _field.text;
  _field.text = text;
  // Setting it in code tells the delegate as well.
  if (![before isEqualToString:_field.text ?: @""]) [self _apxTextChanged];
}
- (NSString *)placeholder { return _field.placeholder; }
- (void)setPlaceholder:(NSString *)placeholder { _field.placeholder = placeholder; }
- (void)setPrompt:(NSString *)prompt {
  _prompt = [prompt copy];
  if (prompt.length && !_promptLabel) {
    _promptLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _promptLabel.font = [UIFont systemFontOfSize:12];
    _promptLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_promptLabel];
  }
  _promptLabel.text = prompt;
  apx_invalidate_content(self);
  [self setNeedsLayout];
}
- (void)setShowsCancelButton:(BOOL)shows { [self setShowsCancelButton:shows animated:NO]; }
- (void)setShowsCancelButton:(BOOL)shows animated:(BOOL)animated {
  if (shows == _showsCancelButton) return;
  _showsCancelButton = shows;
  if (shows && !_cancelButton) {
    _cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_cancelButton setTitle:_cancelButtonText ?: apx_kit_string(@"Cancel") forState:UIControlStateNormal];
    _cancelButton.titleLabel.font = [UIFont systemFontOfSize:17];
    [_cancelButton addTarget:self action:@selector(_apxCancelTapped) forControlEvents:UIControlEventTouchUpInside];
  }
  if (shows) [self addSubview:_cancelButton];
  else [_cancelButton removeFromSuperview];
  [self setNeedsLayout];
  if (animated && self.window) [UIView animateWithDuration:0.25 animations:^{ [self layoutIfNeeded]; }];
}
- (void)setShowsBookmarkButton:(BOOL)shows {
  _showsBookmarkButton = shows;
  [self _apxRightButton];
}
- (void)setShowsSearchResultsButton:(BOOL)shows {
  _showsSearchResultsButton = shows;
  [self _apxRightButton];
}
- (void)_apxRightButton {
  if (!_showsBookmarkButton && !_showsSearchResultsButton) {
    _field.rightView = nil;
    return;
  }
  _bookmark = [UIButton buttonWithType:UIButtonTypeSystem];
  [_bookmark setImage:[UIImage systemImageNamed:_showsBookmarkButton ? @"book" : @"chevron.down"]
                          ?: apx_glyph(ApxGlyphChevronDown, 15)
             forState:UIControlStateNormal];
  _bookmark.frame = CGRectMake(0, 0, 30, 30);
  _bookmark.accessibilityLabel = _showsBookmarkButton ? @"Bookmark" : @"Search results";
  [_bookmark addTarget:self action:@selector(_apxBookmarkTapped) forControlEvents:UIControlEventTouchUpInside];
  _field.rightView = _bookmark;
  _field.rightViewMode = UITextFieldViewModeUnlessEditing;
}
- (void)setScopeButtonTitles:(NSArray<NSString *> *)titles {
  _scopeButtonTitles = [titles copy];
  [_scopes removeFromSuperview];
  _scopes = nil;
  if (titles.count) {
    _scopes = [[UISegmentedControl alloc] initWithItems:titles];
    _scopes.selectedSegmentIndex = MIN(_selectedScopeButtonIndex, (NSInteger)titles.count - 1);
    [_scopes addTarget:self action:@selector(_apxScopeChanged) forControlEvents:UIControlEventValueChanged];
    if (_showsScopeBar) [self addSubview:_scopes];
  }
  apx_invalidate_content(self);
  [self setNeedsLayout];
}
- (void)setShowsScopeBar:(BOOL)shows {
  if (shows == _showsScopeBar) return;
  _showsScopeBar = shows;
  if (shows && _scopes) [self addSubview:_scopes];
  else [_scopes removeFromSuperview];
  apx_invalidate_content(self);
  [self setNeedsLayout];
}
- (void)setSelectedScopeButtonIndex:(NSInteger)index {
  _selectedScopeButtonIndex = index;
  _scopes.selectedSegmentIndex = index;
}
- (void)setEnabled:(BOOL)enabled {
  _enabled = enabled;
  _field.enabled = enabled;
  _cancelButton.enabled = enabled;
}
- (UIView *)inputAccessoryView { return _accessory; }
- (void)setInputAccessoryView:(UIView *)view {
  _accessory = view;
  _field.inputAccessoryView = view;
}
- (void)setBarTintColor:(UIColor *)color {
  _barTintColor = color;
  [self setNeedsLayout];
}
- (void)setBackgroundImage:(UIImage *)image {
  _backgroundImage = image;
  [self setNeedsLayout];
}
- (void)setSearchBarStyle:(UISearchBarStyle)style {
  _searchBarStyle = style;
  [self setNeedsLayout];
}
- (void)setImage:(UIImage *)image forSearchBarIcon:(UISearchBarIcon)icon state:(UIControlState)state {
  if (icon == UISearchBarIconSearch) ((UIImageView *)_field.leftView).image = image;
  else if (icon == UISearchBarIconBookmark || icon == UISearchBarIconResultsList)
    [_bookmark setImage:image forState:state];
  else apx_gap("-[UISearchBar setImage:forSearchBarIcon:state:]: the clear button's image");
}
- (void)setSearchFieldBackgroundImage:(UIImage *)image forState:(UIControlState)state {
  if (state == UIControlStateNormal)
    _field.background = image, _field.backgroundColor = image ? nil : UIColor.tertiarySystemFillColor;
}
#define FORWARD(type, get, set)              \
  -(type)get { return _field.get; } \
  -(void)set : (type)value { _field.get = value; }
FORWARD(UITextAutocapitalizationType, autocapitalizationType, setAutocapitalizationType)
FORWARD(UITextAutocorrectionType, autocorrectionType, setAutocorrectionType)
FORWARD(UITextSpellCheckingType, spellCheckingType, setSpellCheckingType)
FORWARD(UITextSmartQuotesType, smartQuotesType, setSmartQuotesType)
FORWARD(UITextSmartDashesType, smartDashesType, setSmartDashesType)
FORWARD(UITextSmartInsertDeleteType, smartInsertDeleteType, setSmartInsertDeleteType)
FORWARD(UITextContentType, textContentType, setTextContentType)
FORWARD(UIKeyboardType, keyboardType, setKeyboardType)
FORWARD(UIKeyboardAppearance, keyboardAppearance, setKeyboardAppearance)
FORWARD(UIReturnKeyType, returnKeyType, setReturnKeyType)
FORWARD(BOOL, enablesReturnKeyAutomatically, setEnablesReturnKeyAutomatically)
- (BOOL)isSecureTextEntry { return _field.isSecureTextEntry; }
- (void)setSecureTextEntry:(BOOL)secure { _field.secureTextEntry = secure; }

- (BOOL)canBecomeFirstResponder { return _enabled; }
- (BOOL)becomeFirstResponder { return [_field becomeFirstResponder]; }
- (BOOL)resignFirstResponder { return [_field resignFirstResponder]; }
- (BOOL)isFirstResponder { return _field.isFirstResponder; }

// ---- What happens in it ----

- (void)_apxTextChanged {
  id<UISearchBarDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(searchBar:textDidChange:)]) [d searchBar:self textDidChange:_field.text ?: @""];
  [_owner _apxSearchBarChanged:self];
}
- (void)_apxCancelTapped {
  id<UISearchBarDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(searchBarCancelButtonClicked:)]) [d searchBarCancelButtonClicked:self];
  [_owner _apxSearchBarCancelled:self];
}
- (void)_apxBookmarkTapped {
  id<UISearchBarDelegate> d = _delegate;
  if (_showsBookmarkButton) {
    if ([d respondsToSelector:@selector(searchBarBookmarkButtonClicked:)]) [d searchBarBookmarkButtonClicked:self];
  } else if ([d respondsToSelector:@selector(searchBarResultsListButtonClicked:)]) {
    [d searchBarResultsListButtonClicked:self];
  }
}
- (void)_apxScopeChanged {
  _selectedScopeButtonIndex = _scopes.selectedSegmentIndex;
  id<UISearchBarDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(searchBar:selectedScopeButtonIndexDidChange:)])
    [d searchBar:self selectedScopeButtonIndexDidChange:_selectedScopeButtonIndex];
  [_owner _apxSearchBarChanged:self];
}
- (BOOL)textFieldShouldBeginEditing:(UITextField *)field {
  id<UISearchBarDelegate> d = _delegate;
  return ![d respondsToSelector:@selector(searchBarShouldBeginEditing:)] || [d searchBarShouldBeginEditing:self];
}
- (void)textFieldDidBeginEditing:(UITextField *)field {
  id<UISearchBarDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(searchBarTextDidBeginEditing:)]) [d searchBarTextDidBeginEditing:self];
  [_owner _apxSearchBarBegan:self];
}
- (BOOL)textFieldShouldEndEditing:(UITextField *)field {
  id<UISearchBarDelegate> d = _delegate;
  return ![d respondsToSelector:@selector(searchBarShouldEndEditing:)] || [d searchBarShouldEndEditing:self];
}
- (void)textFieldDidEndEditing:(UITextField *)field {
  id<UISearchBarDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(searchBarTextDidEndEditing:)]) [d searchBarTextDidEndEditing:self];
}
- (BOOL)textField:(UITextField *)field shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)text {
  id<UISearchBarDelegate> d = _delegate;
  return ![d respondsToSelector:@selector(searchBar:shouldChangeTextInRange:replacementText:)] ||
         [d searchBar:self shouldChangeTextInRange:range replacementText:text];
}
- (BOOL)textFieldShouldReturn:(UITextField *)field {
  id<UISearchBarDelegate> d = _delegate;
  // With a search controller the keyboard goes and the search stays on.
  if ([d respondsToSelector:@selector(searchBarSearchButtonClicked:)]) [d searchBarSearchButtonClicked:self];
  if (_owner) [_field resignFirstResponder];
  return NO;
}

// ---- Layout ----

- (double)_apxHeight { return 56 + (_showsScopeBar && _scopes ? 44 : 0) + (_prompt.length ? 19 : 0); }
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, [self _apxHeight]); }
- (CGSize)sizeThatFits:(CGSize)size {
  return CGSizeMake(size.width > 0 && size.width < 1e6 ? size.width : self.superview.bounds.size.width,
                    [self _apxHeight]);
}
- (void)layoutSubviews {
  [super layoutSubviews];
  CGRect b = self.bounds;
  _backdrop.frame = b;
  BOOL plain = _searchBarStyle == UISearchBarStyleMinimal || [self.superview isKindOfClass:[UINavigationBar class]];
  UIColor *back = plain ? nil : (_barTintColor ?: UIColor.systemGroupedBackgroundColor);
  if (_backgroundImage) back = _backgroundImage.size.width > 1 ? [UIColor colorWithPatternImage:_backgroundImage] : nil;
  _backdrop.backgroundColor = back;
  UIEdgeInsets safe = self.safeAreaInsets;
  double scope = _showsScopeBar && _scopes ? 44 : 0, top = _prompt.length ? 19 : 0, side = 8;
  // Below the title of a navigation bar it keeps to the top; as the title itself it is in the middle.
  UINavigationBar *bar = [self.superview isKindOfClass:[UINavigationBar class]] ? (UINavigationBar *)self.superview : nil;
  for (UINavigationItem *i in bar.items) if (i.titleView == self) bar = nil;
  if (bar) side = apx_side_margin(b.size.width);
  _promptLabel.frame = CGRectMake(8, 4, b.size.width - 16, top ? 15 : 0);
  double row = b.size.height - scope - top, h = MIN(36, row), left = safe.left + side,
         right = b.size.width - safe.right - side;
  if (bar) row = MIN(row, 38);
  if (_showsCancelButton) {
    double w = _cancelButton.intrinsicContentSize.width;
    _cancelButton.frame = CGRectMake(right - w, top + (row - 36) / 2, w, 36);
    right -= w + 8;
  }
  _field.frame = CGRectMake(left, top + (row - h) / 2, MAX(0, right - left), h);
  _scopes.frame = CGRectMake(left, b.size.height - 38, b.size.width - safe.left - safe.right - 2 * side, 31);
}
@end
