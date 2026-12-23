// Content configurations of table and collection cells, and the view that shows them.
#import "Controls_Private.h"

@implementation UIViewConfigurationState
- (id)copyWithZone:(NSZone *)zone {
  UIViewConfigurationState *s = [[[self class] alloc] init];
  s.disabled = _disabled, s.highlighted = _highlighted, s.selected = _selected, s.focused = _focused;
  return s;
}
- (BOOL)isEqual:(id)other {
  if (self == other) return YES;
  if (![other isKindOfClass:[UIViewConfigurationState class]]) return NO;
  UIViewConfigurationState *s = other;
  return s.disabled == _disabled && s.highlighted == _highlighted && s.selected == _selected && s.focused == _focused;
}
- (NSUInteger)hash { return _disabled | _highlighted << 1 | _selected << 2 | _focused << 3; }
@end
@implementation UICellConfigurationState
- (id)copyWithZone:(NSZone *)zone {
  UICellConfigurationState *s = [super copyWithZone:zone];
  s.editing = _editing, s.expanded = _expanded, s.swiped = _swiped, s.reordering = _reordering;
  return s;
}
- (BOOL)isEqual:(id)other {
  if (![super isEqual:other]) return NO;
  if (![other isKindOfClass:[UICellConfigurationState class]]) return NO;
  UICellConfigurationState *s = other;
  return s.editing == _editing && s.expanded == _expanded && s.swiped == _swiped && s.reordering == _reordering;
}
@end

@implementation UIListContentTextProperties
- (id)copyWithZone:(NSZone *)zone {
  UIListContentTextProperties *p = [[[self class] alloc] init];
  p.font = _font, p.color = _color, p.alignment = _alignment, p.lineBreakMode = _lineBreakMode;
  p.numberOfLines = _numberOfLines, p.adjustsFontSizeToFitWidth = _adjustsFontSizeToFitWidth;
  p.minimumScaleFactor = _minimumScaleFactor, p.transform = _transform;
  p.adjustsFontForContentSizeCategory = _adjustsFontForContentSizeCategory;
  return p;
}
- (void)_apxApplyTo:(UILabel *)label text:(NSString *)text rich:(NSAttributedString *)rich {
  label.numberOfLines = _numberOfLines;
  label.lineBreakMode = _lineBreakMode;
  label.adjustsFontSizeToFitWidth = _adjustsFontSizeToFitWidth;
  label.minimumScaleFactor = _minimumScaleFactor;
  // 0 natural, 1 centre, 2 justified
  label.textAlignment = _alignment == 1   ? NSTextAlignmentCenter
                        : _alignment == 2 ? NSTextAlignmentJustified
                                          : NSTextAlignmentNatural;
  if (_transform == 1) text = text.uppercaseString;
  else if (_transform == 2) text = text.lowercaseString;
  else if (_transform == 3) text = text.capitalizedString;
  if (rich) label.attributedText = nil;
  label.font = _font;
  label.textColor = _color;
  if (rich) label.attributedText = rich;
  else label.text = text;
}
@end
@implementation UIListContentImageProperties
- (id)copyWithZone:(NSZone *)zone {
  UIListContentImageProperties *p = [[[self class] alloc] init];
  p.preferredSymbolConfiguration = _preferredSymbolConfiguration, p.tintColor = _tintColor;
  p.cornerRadius = _cornerRadius, p.maximumSize = _maximumSize, p.reservedLayoutSize = _reservedLayoutSize;
  return p;
}
@end

@implementation UIListContentConfiguration
@synthesize text = _text, secondaryText = _secondaryText;
static UIListContentConfiguration *make(double size, UIFontWeight weight, UIColor *color, double size2,
                                        UIColor *color2) {
  UIListContentConfiguration *c = [[UIListContentConfiguration alloc] init];
  c->_textProperties = [[UIListContentTextProperties alloc] init];
  c->_secondaryTextProperties = [[UIListContentTextProperties alloc] init];
  c->_imageProperties = [[UIListContentImageProperties alloc] init];
  c->_textProperties.font = [UIFont systemFontOfSize:size weight:weight];
  c->_textProperties.color = color;
  c->_secondaryTextProperties.font = [UIFont systemFontOfSize:size2];
  c->_secondaryTextProperties.color = color2;
  c->_directionalLayoutMargins = NSDirectionalEdgeInsetsMake(11, 0, 11, 8);
  c->_imageToTextPadding = 16;
  c->_textToSecondaryTextHorizontalPadding = 8;
  c->_textToSecondaryTextVerticalPadding = 3;
  for (UIListContentTextProperties *p in @[ c->_textProperties, c->_secondaryTextProperties ]) {
    p.lineBreakMode = NSLineBreakByTruncatingTail;
    p.adjustsFontForContentSizeCategory = YES;
  }
  return c;
}
+ (instancetype)cellConfiguration {
  return make(17, UIFontWeightRegular, UIColor.labelColor, 12, UIColor.labelColor);
}
+ (instancetype)subtitleCellConfiguration {
  return make(17, UIFontWeightRegular, UIColor.labelColor, 12, UIColor.labelColor);
}
+ (instancetype)valueCellConfiguration {
  UIListContentConfiguration *c = make(17, UIFontWeightRegular, UIColor.labelColor, 17, UIColor.secondaryLabelColor);
  c.prefersSideBySideTextAndSecondaryText = YES;
  return c;
}
+ (instancetype)plainHeaderConfiguration {
  UIListContentConfiguration *c = make(17, UIFontWeightSemibold, UIColor.labelColor, 12, UIColor.secondaryLabelColor);
  c.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(4, 0, 4, 8);
  return c;
}
+ (instancetype)plainFooterConfiguration {
  UIListContentConfiguration *c =
      make(17, UIFontWeightRegular, UIColor.secondaryLabelColor, 12, UIColor.secondaryLabelColor);
  c.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(4, 0, 4, 8);
  return c;
}
+ (instancetype)groupedHeaderConfiguration {
  UIListContentConfiguration *c =
      make(13, UIFontWeightRegular, UIColor.secondaryLabelColor, 13, UIColor.secondaryLabelColor);
  c.textProperties.transform = 1;
  c.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(17, 0, 5, 8);
  return c;
}
+ (instancetype)groupedFooterConfiguration {
  UIListContentConfiguration *c =
      make(13, UIFontWeightRegular, UIColor.secondaryLabelColor, 13, UIColor.secondaryLabelColor);
  c.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(8, 0, 11, 8);
  return c;
}
+ (instancetype)sidebarCellConfiguration { return [self cellConfiguration]; }
+ (instancetype)sidebarHeaderConfiguration { return [self plainHeaderConfiguration]; }
- (instancetype)init {
  if ((self = [super init])) _directionalLayoutMargins = NSDirectionalEdgeInsetsMake(11, 0, 11, 8);
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  UIListContentConfiguration *c = [[[self class] alloc] init];
  c->_textProperties = [_textProperties copy], c->_secondaryTextProperties = [_secondaryTextProperties copy];
  c->_imageProperties = [_imageProperties copy];
  c->_image = _image, c->_text = _text, c->_secondaryText = _secondaryText;
  c->_attributedText = _attributedText, c->_secondaryAttributedText = _secondaryAttributedText;
  c->_directionalLayoutMargins = _directionalLayoutMargins;
  c->_prefersSideBySideTextAndSecondaryText = _prefersSideBySideTextAndSecondaryText;
  c->_imageToTextPadding = _imageToTextPadding;
  c->_textToSecondaryTextHorizontalPadding = _textToSecondaryTextHorizontalPadding;
  c->_textToSecondaryTextVerticalPadding = _textToSecondaryTextVerticalPadding;
  return c;
}
- (void)setText:(NSString *)text {
  _text = [text copy];
  _attributedText = nil;
}
- (NSString *)text { return _text ?: _attributedText.string; }
- (void)setAttributedText:(NSAttributedString *)text {
  _attributedText = [text copy];
  _text = nil;
}
- (void)setSecondaryText:(NSString *)text {
  _secondaryText = [text copy];
  _secondaryAttributedText = nil;
}
- (NSString *)secondaryText { return _secondaryText ?: _secondaryAttributedText.string; }
- (void)setSecondaryAttributedText:(NSAttributedString *)text {
  _secondaryAttributedText = [text copy];
  _secondaryText = nil;
}
- (__kindof UIView<UIContentView> *)makeContentView {
  return [[UIListContentView alloc] initWithConfiguration:self];
}
- (instancetype)updatedConfigurationForState:(id<UIConfigurationState>)state {
  UIListContentConfiguration *c = [self copy];
  if ([(id)state isKindOfClass:[UIViewConfigurationState class]] && ((UIViewConfigurationState *)state).disabled)
    c.textProperties.color = c.secondaryTextProperties.color = UIColor.tertiaryLabelColor;
  return c;
}
@end

@implementation UIListContentView {
  UILabel *_first, *_second;
  UIImageView *_picture;
}
- (instancetype)initWithConfiguration:(UIListContentConfiguration *)configuration {
  if ((self = [super initWithFrame:CGRectZero])) {
    self.preservesSuperviewLayoutMargins = YES;
    self.configuration = configuration;
  }
  return self;
}
- (UILabel *)_apxLabel:(UILabel *)label shown:(BOOL)shown {
  if (!label && shown) [self addSubview:label = [[UILabel alloc] initWithFrame:CGRectZero]];
  label.hidden = !shown;
  return label;
}
- (void)setConfiguration:(UIListContentConfiguration *)c {
  if (c && ![c isKindOfClass:[UIListContentConfiguration class]])
    [NSException raise:NSInvalidArgumentException
                format:@"Unsupported configuration for UIListContentView: %@", c];
  _configuration = c = [c copy];
  _first = [self _apxLabel:_first shown:c.text.length > 0];
  _second = [self _apxLabel:_second shown:c.secondaryText.length > 0];
  [c.textProperties _apxApplyTo:_first text:c.text rich:c.attributedText];
  [c.secondaryTextProperties _apxApplyTo:_second text:c.secondaryText rich:c.secondaryAttributedText];
  if (c.image && !_picture) {
    _picture = [[UIImageView alloc] initWithFrame:CGRectZero];
    _picture.contentMode = UIViewContentModeScaleAspectFit;
    _picture.clipsToBounds = YES;
    [self addSubview:_picture];
  }
  _picture.hidden = !c.image;
  _picture.image = c.image;
  _picture.layer.cornerRadius = c.imageProperties.cornerRadius;
  if (c.imageProperties.tintColor) _picture.tintColor = c.imageProperties.tintColor;
  [self invalidateIntrinsicContentSize];
  [self setNeedsLayout];
}
- (CGSize)_apxPictureSize {
  CGSize s = _configuration.image.size, most = _configuration.imageProperties.maximumSize;
  if (s.width <= 0 || s.height <= 0) return CGSizeZero;
  double k = 1;
  if (most.width > 0) k = MIN(k, most.width / s.width);
  if (most.height > 0) k = MIN(k, most.height / s.height);
  return CGSizeMake(s.width * k, s.height * k);
}
// Places everything for a width and answers the height. The leading edge follows the cell's layout margins.
- (double)_apxPlace:(double)width height:(double)height move:(BOOL)move {
  UIListContentConfiguration *c = _configuration;
  NSDirectionalEdgeInsets m = c.directionalLayoutMargins, own = self.directionalLayoutMargins;
  double left = MAX(m.leading, own.leading), right = MAX(m.trailing, 0), x = left;
  CGSize picture = [self _apxPictureSize];
  double room = MAX(picture.width, c.imageProperties.reservedLayoutSize.width);
  if (c.image) x += MAX(room, 0) + c.imageToTextPadding;
  double w = MAX(0, width - x - right);
  BOOL one = _first && !_first.hidden, two = _second && !_second.hidden;
  CGSize a = one ? [_first sizeThatFits:CGSizeMake(w, 0)] : CGSizeZero;
  CGSize b = two ? [_second sizeThatFits:CGSizeMake(w, 0)] : CGSizeZero;
  double gap = c.textToSecondaryTextHorizontalPadding, vertical = one && two ? c.textToSecondaryTextVerticalPadding : 0;
  BOOL beside = c.prefersSideBySideTextAndSecondaryText && one && two && a.width + gap + b.width <= w;
  double text = beside ? MAX(a.height, b.height) : a.height + b.height + vertical;
  double need = MAX(text, MAX(picture.height, c.imageProperties.reservedLayoutSize.height)) + m.top + m.bottom;
  if (!move) return need;
  double middle = m.top + (height - m.top - m.bottom) / 2, y = middle - text / 2;
  BOOL rtl = apx_right_to_left(self);
  CGRect (^at)(double, double, double, double) = ^(double fx, double fy, double fw, double fh) {
    return CGRectMake(rtl ? width - fx - fw : fx, apx_pixel(fy), fw, fh);
  };
  _picture.frame = at(left + (room - picture.width) / 2, middle - picture.height / 2, picture.width, picture.height);
  if (beside) {
    _first.frame = at(x, middle - a.height / 2, MIN(a.width, w), a.height);
    _second.frame = at(x + w - b.width, middle - b.height / 2, b.width, b.height);
  } else {
    _first.frame = at(x, y, w, a.height);
    _second.frame = at(x, y + a.height + vertical, w, b.height);
  }
  return need;
}
- (void)layoutSubviews {
  [super layoutSubviews];
  CGSize s = self.bounds.size;
  [self _apxPlace:s.width height:s.height move:YES];
}
- (CGSize)_apxSizeForWidth:(CGFloat)width {
  double wide = width > 0 ? width : 1e6;
  return CGSizeMake(UIViewNoIntrinsicMetric, apx_ceil([self _apxPlace:wide height:0 move:NO]));
}
- (BOOL)_apxSizeDependsOnWidth { return YES; }
- (CGSize)intrinsicContentSize { return [self _apxSizeForWidth:0]; }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self _apxSizeForWidth:size.width].height); }
@end

@implementation UIContextualAction
+ (instancetype)contextualActionWithStyle:(UIContextualActionStyle)style title:(NSString *)title
                                  handler:(UIContextualActionHandler)handler {
  UIContextualAction *a = [[self alloc] init];
  a->_style = style, a->_title = [title copy], a->_handler = [handler copy];
  return a;
}
- (UIColor *)backgroundColor {
  return _backgroundColor ?: _style == UIContextualActionStyleDestructive ? UIColor.systemRedColor
                                                                          : UIColor.systemGrayColor;
}
@end
@implementation UISwipeActionsConfiguration
+ (instancetype)configurationWithActions:(NSArray<UIContextualAction *> *)actions {
  UISwipeActionsConfiguration *c = [[self alloc] init];
  c->_actions = [actions copy];
  c->_performsFirstActionWithFullSwipe = YES;
  return c;
}
@end
