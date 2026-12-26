// The search field's tokens: they stand before the text, and the delete key takes the last one when the caret is at the start.
#import "Bars_Private.h"
#import "TextEditing_Private.h"

@interface UITextField (ApxTokens)
- (BOOL)_apxShows:(UITextFieldViewMode)mode;
- (BOOL)_apxShowsClear;
- (void)_apxTellChanged;
- (void)_apxClearTokens;
@end

@implementation UISearchToken {
 @package
  UIImage *_icon;
  NSString *_text;
}
+ (UISearchToken *)tokenWithIcon:(UIImage *)icon text:(NSString *)text {
  UISearchToken *t = [super new];
  t->_icon = icon;
  t->_text = [text copy] ?: @"";
  return t;
}
@end

@implementation UISearchTextField {
  NSArray<UISearchToken *> *_tokens;
  UIView *_row;  // of the chips, which it clips
  NSArray<UIView *> *_chips;
  UIColor *_tokenColor;
  BOOL _keepsTokens;
}
- (NSArray<UISearchToken *> *)tokens { return _tokens ?: @[]; }
- (void)setTokens:(NSArray<UISearchToken *> *)tokens {
  if ([self.tokens isEqualToArray:tokens ?: @[]]) return;
  _tokens = [tokens copy];
  [_chips makeObjectsPerformSelector:@selector(removeFromSuperview)];
  if (!_row) {
    _row = [[UIView alloc] initWithFrame:CGRectZero];
    _row.clipsToBounds = YES;
    _row.userInteractionEnabled = NO;
    [self addSubview:_row];
  }
  NSMutableArray *chips = [NSMutableArray new];
  for (UISearchToken *t in _tokens) {
    UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
    chip.userInteractionEnabled = NO;
    [chip setTitle:t->_text forState:UIControlStateNormal];
    [chip setImage:t->_icon forState:UIControlStateNormal];
    chip.titleLabel.font = [UIFont systemFontOfSize:15];
    chip.tintColor = UIColor.whiteColor;
    chip.backgroundColor = self.tokenBackgroundColor;
    chip.layer.cornerRadius = 5;
    [_row addSubview:chip];
    [chips addObject:chip];
  }
  _chips = chips;
  [self setNeedsLayout];
  [self setNeedsDisplay];
}
- (void)insertToken:(UISearchToken *)token atIndex:(NSInteger)index {
  NSMutableArray *all = [self.tokens mutableCopy];
  [all insertObject:token atIndex:(NSUInteger)index];
  self.tokens = all;
}
- (void)removeTokenAtIndex:(NSInteger)index {
  NSMutableArray *all = [self.tokens mutableCopy];
  [all removeObjectAtIndex:(NSUInteger)index];
  self.tokens = all;
}
- (void)replaceTextualPortionOfRange:(UITextRange *)range withToken:(UISearchToken *)token atIndex:(NSUInteger)index {
  [self insertToken:token atIndex:(NSInteger)index];
  [self replaceRange:range withText:@""];
}
// The positions of this field are those of the text alone.
- (UITextRange *)textualRange { return [self textRangeFromPosition:self.beginningOfDocument toPosition:self.endOfDocument]; }
- (UITextPosition *)positionOfTokenAtIndex:(NSInteger)index {
  apx_gap("-[UISearchTextField positionOfTokenAtIndex:]: tokens have no position in the text");
  return self.beginningOfDocument;
}
- (NSArray<UISearchToken *> *)tokensInRange:(UITextRange *)range {
  apx_gap("-[UISearchTextField tokensInRange:]: tokens have no position in the text");
  return @[];
}
- (UIColor *)tokenBackgroundColor { return _tokenColor ?: UIColor.systemBlueColor; }
- (void)setTokenBackgroundColor:(UIColor *)color {
  _tokenColor = color;
  for (UIView *chip in _chips) chip.backgroundColor = self.tokenBackgroundColor;
}
- (BOOL)allowsDeletingTokens { return !_keepsTokens; }
- (void)setAllowsDeletingTokens:(BOOL)allows { _keepsTokens = !allows; }

// ---- What the user does ----

- (void)deleteBackward {
  UITextRange *at = self.selectedTextRange;
  if (_tokens.count && !_keepsTokens && (!at || (at.empty && ![self offsetFromPosition:self.beginningOfDocument toPosition:at.start]))) {
    [self removeTokenAtIndex:(NSInteger)_tokens.count - 1];
    [self _apxTellChanged];
  } else {
    [super deleteBackward];
  }
}
- (BOOL)_apxShowsClear {
  return [super _apxShowsClear] || (_tokens.count && !_keepsTokens && self.enabled && [self _apxShows:self.clearButtonMode]);
}
- (void)_apxClearTokens {
  if (!_keepsTokens) self.tokens = @[];
}

- (NSString *)accessibilityValue {
  NSString *text = [super accessibilityValue];
  if (!_tokens.count) return text;
  NSMutableArray *all = [NSMutableArray new];
  for (UISearchToken *t in _tokens) [all addObject:t->_text];
  if (text.length) [all addObject:text];
  return [all componentsJoinedByString:@", "];
}

// ---- Layout ----

- (double)_apxChipWidth:(UIView *)chip { return MIN(ceil([chip sizeThatFits:CGSizeZero].width) + 12, self.bounds.size.width / 2); }
- (double)_apxChipsWidth {
  double w = 0;
  for (UIView *chip in _chips) w += [self _apxChipWidth:chip] + 4;
  return w;
}
// UNDOCUMENTED: what becomes of tokens that do not fit. The text keeps a third of the field, and the last tokens, which the delete key takes,
// stay in sight: the others are cut off at the start.
- (CGRect)_apxBesideChips:(CGRect)r {
  double w = MIN([self _apxChipsWidth], floor(r.size.width * 2 / 3));
  return CGRectMake(r.origin.x + (apx_right_to_left(self) ? 0 : w), r.origin.y, r.size.width - w, r.size.height);
}
- (CGRect)textRectForBounds:(CGRect)bounds { return [self _apxBesideChips:[super textRectForBounds:bounds]]; }
- (CGRect)editingRectForBounds:(CGRect)bounds { return [self _apxBesideChips:[super editingRectForBounds:bounds]]; }
- (void)drawPlaceholderInRect:(CGRect)rect {
  if (!_tokens.count) [super drawPlaceholderInRect:rect];
}
- (void)layoutSubviews {
  [super layoutSubviews];
  CGRect r = [super textRectForBounds:self.bounds];
  BOOL rtl = apx_right_to_left(self);
  double room = r.size.width - [self _apxBesideChips:r].size.width, x = room - [self _apxChipsWidth];
  _row.frame = CGRectMake(rtl ? CGRectGetMaxX(r) - room : r.origin.x, CGRectGetMidY(r) - 12, room, 24);
  _row.hidden = !_chips.count;
  for (UIView *chip in _chips) {
    double w = [self _apxChipWidth:chip];
    chip.frame = CGRectMake(rtl ? room - x - w : x, 0, w, 24);
    x += w + 4;
  }
}
@end
