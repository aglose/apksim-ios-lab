#import "Controls_Private.h"
#import <UIKit/UISymbolContentTransition.h>

@implementation UIBackgroundConfiguration {
  UIColor *_cellFill;  // of a list's cell that is neither chosen nor touched
}
- (BOOL)isEqual:(id)other { return apx_same_properties(self, other); }
- (NSUInteger)hash { return _backgroundColor.hash; }
+ (instancetype)clearConfiguration {
  UIBackgroundConfiguration *b = [[self alloc] init];
  b.backgroundColor = UIColor.clearColor;
  return b;
}
+ (instancetype)_apxColor:(UIColor *)color radius:(CGFloat)radius {
  UIBackgroundConfiguration *b = [[self alloc] init];
  b.backgroundColor = color;
  b.cornerRadius = radius;
  return b;
}
+ (instancetype)_apxCell:(UIColor *)color {
  UIBackgroundConfiguration *b = [self _apxColor:color radius:0];
  b->_cellFill = color;
  return b;
}
+ (instancetype)listPlainCellConfiguration { return [self _apxCell:UIColor.systemBackgroundColor]; }
+ (instancetype)listGroupedCellConfiguration { return [self _apxCell:UIColor.secondarySystemGroupedBackgroundColor]; }
// A color that the app has set stays.
- (instancetype)updatedConfigurationForState:(id<UIConfigurationState>)state {
  UIBackgroundConfiguration *b = [self copy];
  UIColor *chosen = UIColor.systemGray4Color;
  if (!_cellFill || (![_backgroundColor isEqual:_cellFill] && ![_backgroundColor isEqual:chosen])) return b;
  UICellConfigurationState *cell = [(id)state isKindOfClass:[UICellConfigurationState class]] ? (id)state : nil;
  b.backgroundColor = cell.selected || cell.highlighted ? chosen : _cellFill;
  return b;
}
+ (instancetype)listPlainHeaderFooterConfiguration { return [self _apxColor:UIColor.systemBackgroundColor radius:0]; }
+ (instancetype)listGroupedHeaderFooterConfiguration { return [self clearConfiguration]; }
- (id)copyWithZone:(NSZone *)zone {
  UIBackgroundConfiguration *b = [[[self class] alloc] init];
  b.customView = _customView, b.cornerRadius = _cornerRadius, b.backgroundInsets = _backgroundInsets;
  b.backgroundColor = _backgroundColor, b.backgroundColorTransformer = _backgroundColorTransformer;
  b.visualEffect = _visualEffect, b.image = _image, b.strokeColor = _strokeColor, b.strokeWidth = _strokeWidth;
  b.strokeOutset = _strokeOutset, b.imageContentMode = _imageContentMode;
  b->_cellFill = _cellFill;
  return b;
}
@end

// Told apart from an app's own, which may have been the custom view of a background before.
@interface _ApxBackgroundImageView : UIImageView
@end
@implementation _ApxBackgroundImageView
@end
@interface _ApxBackgroundEffectView : UIVisualEffectView
@end
@implementation _ApxBackgroundEffectView
@end
void apx_fill_background(UIView *fill, UIBackgroundConfiguration *c, UIColor *color) {
  fill.backgroundColor = color;
  UIView *custom = c.customView;
  UIVisualEffectView *effect = nil;
  UIImageView *picture = nil;
  for (UIView *v in fill.subviews) {  // a button comes here at each touch
    if (v == custom) continue;
    if (c.visualEffect && !effect && [v isMemberOfClass:[_ApxBackgroundEffectView class]] && ((UIVisualEffectView *)v).effect == c.visualEffect)
      effect = (UIVisualEffectView *)v;
    else if (c.image && !picture && [v isMemberOfClass:[_ApxBackgroundImageView class]]) picture = (UIImageView *)v;
    else [v removeFromSuperview];
  }
  if (c.visualEffect && !effect) effect = [[_ApxBackgroundEffectView alloc] initWithEffect:c.visualEffect];
  if (c.image && !picture) picture = [[_ApxBackgroundImageView alloc] initWithFrame:fill.bounds];
  picture.image = c.image;
  picture.contentMode = c.imageContentMode;
  UIView *all[] = {effect, picture, custom};
  for (int i = 0; i < 3; i++) {
    if (!all[i]) continue;
    all[i].translatesAutoresizingMaskIntoConstraints = YES;
    all[i].frame = fill.bounds;
    all[i].autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    if (all[i].superview != fill) [fill addSubview:all[i]];
    else [fill bringSubviewToFront:all[i]];
  }
  fill.clipsToBounds = effect || picture || custom;
}

typedef NS_ENUM(NSInteger, ButtonLook) { LookPlain, LookTinted, LookGray, LookFilled };

@implementation UIButtonConfiguration {
  ButtonLook _look;
  BOOL _ownInsets;
}
- (BOOL)isEqual:(id)other {
  return apx_same_properties(self, other) && ((UIButtonConfiguration *)other)->_look == _look;
}
- (NSUInteger)hash { return self.title.hash ^ _look; }
+ (instancetype)_apxLook:(ButtonLook)look {
  UIButtonConfiguration *c = [[self alloc] init];
  c->_look = look;
  c->_background = [[UIBackgroundConfiguration alloc] init];
  c->_background.cornerRadius = 5.95;
  c->_imagePlacement = NSDirectionalRectEdgeLeading;
  c->_titlePadding = 1;
  c->_automaticallyUpdateForSelection = YES;
  c->_titleLineBreakMode = c->_subtitleLineBreakMode = NSLineBreakByWordWrapping;
  [c setDefaultContentInsets];
  return c;
}
+ (instancetype)plainButtonConfiguration { return [self _apxLook:LookPlain]; }
+ (instancetype)tintedButtonConfiguration { return [self _apxLook:LookTinted]; }
+ (instancetype)grayButtonConfiguration { return [self _apxLook:LookGray]; }
+ (instancetype)filledButtonConfiguration { return [self _apxLook:LookFilled]; }
+ (instancetype)borderlessButtonConfiguration { return [self _apxLook:LookPlain]; }
+ (instancetype)borderedButtonConfiguration { return [self _apxLook:LookGray]; }
+ (instancetype)borderedTintedButtonConfiguration { return [self _apxLook:LookTinted]; }
+ (instancetype)borderedProminentButtonConfiguration { return [self _apxLook:LookFilled]; }

// The keys of nibs, and the look by its name: what the numbers of the looks in nibs are, is not known.
static NSString *const lookNames[] = {@"plain", @"tinted", @"gray", @"filled"};
+ (instancetype)_apxLookNamed:(NSString *)name {
  for (int i = 0; i < 4; i++) if ([name isEqual:lookNames[i]]) return [self _apxLook:i];
  return [self _apxLook:LookPlain];
}
- (void)encodeWithCoder:(NSCoder *)c {
#define OBJECT(v, key) \
  if (v) [c encodeObject:v forKey:@"UIButtonConfiguration" key]
  [c encodeObject:lookNames[_look] forKey:@"apx.look"];
  OBJECT(_attributedTitle ?: (id)_title, "Title");
  OBJECT(_attributedSubtitle ?: (id)_subtitle, "Subtitle");
  OBJECT(_image, "Image");
  OBJECT(_baseForegroundColor, "BaseForegroundColor");
  OBJECT(_baseBackgroundColor, "BaseBackgroundColor");
  OBJECT(_background, "Background");
  OBJECT(_preferredSymbolConfigurationForImage, "PreferredSymbolConfigurationForImage");
#undef OBJECT
  [c encodeInteger:_cornerStyle forKey:@"UIButtonConfigurationCornerStyle"];
  [c encodeInteger:_buttonSize forKey:@"UIButtonConfigurationButtonSize"];
  [c encodeInteger:_imagePlacement forKey:@"UIButtonConfigurationImagePlacement"];
  [c encodeDouble:_imagePadding forKey:@"UIButtonConfigurationImagePadding"];
  [c encodeDouble:_titlePadding forKey:@"UIButtonConfigurationTitlePadding"];
  [c encodeInteger:_titleAlignment forKey:@"UIButtonConfigurationTitleAlignment"];
  [c encodeBool:_showsActivityIndicator forKey:@"UIButtonConfigurationShowsActivityIndicator"];
  if (_ownInsets)
    [c encodeUIEdgeInsets:UIEdgeInsetsMake(_contentInsets.top, _contentInsets.leading, _contentInsets.bottom, _contentInsets.trailing)
                   forKey:@"UIButtonConfigurationContentInsets"];
}

- (id)copyWithZone:(NSZone *)zone {
  UIButtonConfiguration *c = [[[self class] alloc] init];
  c->_look = _look, c->_ownInsets = _ownInsets, c->_background = [_background copy], c->_cornerStyle = _cornerStyle;
  c->_buttonSize = _buttonSize, c->_baseForegroundColor = _baseForegroundColor,
  c->_baseBackgroundColor = _baseBackgroundColor;
  c->_image = _image, c->_imageColorTransformer = _imageColorTransformer;
  c->_preferredSymbolConfigurationForImage = _preferredSymbolConfigurationForImage;
  c->_showsActivityIndicator = _showsActivityIndicator, c->_title = _title, c->_subtitle = _subtitle;
  c->_attributedTitle = _attributedTitle, c->_attributedSubtitle = _attributedSubtitle;
  c->_titleTextAttributesTransformer = _titleTextAttributesTransformer;
  c->_subtitleTextAttributesTransformer = _subtitleTextAttributesTransformer;
  c->_titleLineBreakMode = _titleLineBreakMode, c->_subtitleLineBreakMode = _subtitleLineBreakMode;
  c->_contentInsets = _contentInsets, c->_imagePlacement = _imagePlacement, c->_imagePadding = _imagePadding;
  c->_titlePadding = _titlePadding, c->_titleAlignment = _titleAlignment;
  c->_automaticallyUpdateForSelection = _automaticallyUpdateForSelection;
  c->_symbolContentTransition = _symbolContentTransition;
  return c;
}

- (void)setTitle:(NSString *)title {
  _title = [title copy];
  _attributedTitle = nil;
}
- (void)setAttributedTitle:(NSAttributedString *)title {
  _attributedTitle = [title copy];
  _title = title.string;
}
- (void)setSubtitle:(NSString *)subtitle {
  _subtitle = [subtitle copy];
  _attributedSubtitle = nil;
}
- (void)setAttributedSubtitle:(NSAttributedString *)subtitle {
  _attributedSubtitle = [subtitle copy];
  _subtitle = subtitle.string;
}
- (void)setButtonSize:(UIButtonConfigurationSize)size {
  _buttonSize = size;
  if (!_ownInsets) [self setDefaultContentInsets];
}
- (void)setContentInsets:(NSDirectionalEdgeInsets)insets {
  _contentInsets = insets;
  _ownInsets = YES;
}
- (void)setDefaultContentInsets {
  _ownInsets = NO;
  switch (_buttonSize) {
    case UIButtonConfigurationSizeMedium: _contentInsets = NSDirectionalEdgeInsetsMake(7, 12, 7, 12); break;
    case UIButtonConfigurationSizeSmall: _contentInsets = NSDirectionalEdgeInsetsMake(5, 10, 5, 10); break;
    case UIButtonConfigurationSizeMini: _contentInsets = NSDirectionalEdgeInsetsMake(5, 10, 5, 10); break;
    case UIButtonConfigurationSizeLarge: _contentInsets = NSDirectionalEdgeInsetsMake(15, 20, 15, 20); break;
  }
}

- (instancetype)updatedConfigurationForButton:(UIButton *)button {
  UIButtonConfiguration *c = [self copy];
  if (_look == LookPlain && _automaticallyUpdateForSelection && button.selected) c->_look = LookTinted;
  return c;
}

// ---- For UIButton ----

- (UIFont *)_apxTitleFont {
  BOOL small = _buttonSize == UIButtonConfigurationSizeSmall || _buttonSize == UIButtonConfigurationSizeMini;
  UIFontTextStyle style = small ? UIFontTextStyleSubheadline : UIFontTextStyleBody;
  UIFont *font = [UIFont preferredFontForTextStyle:style];
  return _buttonSize == UIButtonConfigurationSizeLarge
             ? [UIFont systemFontOfSize:font.pointSize weight:UIFontWeightSemibold]
             : font;
}
- (UIColor *)_apxForegroundForButton:(UIButton *)button {
  if (!button.enabled) return UIColor.tertiaryLabelColor;
  UIColor *color = _baseForegroundColor ?: _look == LookFilled ? UIColor.whiteColor : button.tintColor;
  return button.highlighted && _look != LookFilled ? [color colorWithAlphaComponent:0.75] : color;
}
- (UIColor *)_apxBackgroundForButton:(UIButton *)button {
  UIColor *color = _background.backgroundColor;
  if (!color) {
    UIColor *base = _baseBackgroundColor;
    switch (_look) {
      case LookPlain: color = base ?: UIColor.clearColor; break;
      case LookTinted:
        color = [base ?: button.tintColor colorWithAlphaComponent:button.highlighted ? 0.25 : 0.18];
        break;
      case LookGray:
        color = base ?: button.highlighted ? UIColor.systemFillColor : UIColor.secondarySystemFillColor;
        break;
      case LookFilled:
        color = base ?: button.tintColor;
        if (button.highlighted) color = [color colorWithAlphaComponent:0.75];
        break;
    }
    if (!button.enabled && _look != LookPlain) color = UIColor.tertiarySystemFillColor;
  }
  return _background.backgroundColorTransformer ? _background.backgroundColorTransformer(color) : color;
}
- (CGFloat)_apxCornerRadiusForSize:(CGSize)size {
  CGFloat most = MIN(size.width, size.height) / 2;
  switch (_cornerStyle) {
    case UIButtonConfigurationCornerStyleFixed: return MIN(_background.cornerRadius, most);
    case UIButtonConfigurationCornerStyleCapsule: return most;
    case UIButtonConfigurationCornerStyleSmall: return MIN(4, most);
    case UIButtonConfigurationCornerStyleMedium: return MIN(8, most);
    case UIButtonConfigurationCornerStyleLarge: return MIN(14, most);
    case UIButtonConfigurationCornerStyleDynamic: break;
  }
  CGFloat r = _background.cornerRadius;
  return MIN(_buttonSize == UIButtonConfigurationSizeLarge && r == 5.95 ? 8.75 : r, most);
}
@end
