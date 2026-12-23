#import "Controls_Private.h"

@implementation UISlider {
  UIImageView *_minTrack, *_maxTrack, *_thumb, *_minIcon, *_maxIcon;
  NSMutableDictionary<NSNumber *, UIImage *> *_images[3];
  double _grab;  // where in the thumb the finger is
}
- (void)_apxSetUp {
  _maximumValue = 1;
  _continuous = YES;
  _minTrack = [[UIImageView alloc] initWithFrame:CGRectZero];
  _maxTrack = [[UIImageView alloc] initWithFrame:CGRectZero];
  _thumb = [[UIImageView alloc] initWithFrame:CGRectZero];
  for (UIView *v in @[ _maxTrack, _minTrack, _thumb ]) [self addSubview:v];
  for (int i = 0; i < 3; i++) _images[i] = [NSMutableDictionary dictionary];
}
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) [self _apxSetUp];
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    [self _apxSetUp];
    if ([c containsValueForKey:@"UIMaxValue"]) _maximumValue = [c decodeFloatForKey:@"UIMaxValue"];
    _minimumValue = [c decodeFloatForKey:@"UIMinValue"];
    self.value = [c decodeFloatForKey:@"UIValue"];
    if ([c containsValueForKey:@"UIContinuous"]) _continuous = [c decodeBoolForKey:@"UIContinuous"];
  }
  return self;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 34); }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width > 0 && size.width < 1e6 ? size.width : 118, 34); }
- (UIEdgeInsets)alignmentRectInsets { return UIEdgeInsetsMake(1, 2, 2, 2); }

- (void)setValue:(float)value { [self setValue:value animated:NO]; }
- (void)setValue:(float)value animated:(BOOL)animated {
  _value = MIN(_maximumValue, MAX(_minimumValue, value));
  [self setNeedsLayout];
  if (animated && self.window) [UIView animateWithDuration:0.2 animations:^{ [self layoutIfNeeded]; }];
}
- (void)setMinimumValue:(float)value {
  _minimumValue = value;
  if (_maximumValue < value) _maximumValue = value;
  self.value = _value;
}
- (void)setMaximumValue:(float)value {
  _maximumValue = value;
  if (_minimumValue > value) _minimumValue = value;
  self.value = _value;
}
#define LOOK(type, setter, ivar) \
  -(void)setter : (type)value {  \
    ivar = value;                \
    [self setNeedsLayout];       \
  }
LOOK(UIColor *, setMinimumTrackTintColor, _minimumTrackTintColor)
LOOK(UIColor *, setMaximumTrackTintColor, _maximumTrackTintColor)
LOOK(UIColor *, setThumbTintColor, _thumbTintColor)
LOOK(UIImage *, setMinimumValueImage, _minimumValueImage)
LOOK(UIImage *, setMaximumValueImage, _maximumValueImage)
- (void)setEnabled:(BOOL)enabled {
  [super setEnabled:enabled];
  self.alpha = enabled ? 1 : 0.5;
}
- (void)tintColorDidChange {
  [super tintColorDidChange];
  [self setNeedsLayout];
}
- (void)_apxSet:(UIImage *)image state:(UIControlState)state kind:(int)kind {
  if (image) _images[kind][@(state)] = image;
  else [_images[kind] removeObjectForKey:@(state)];
  [self setNeedsLayout];
}
- (void)setThumbImage:(UIImage *)image forState:(UIControlState)state { [self _apxSet:image state:state kind:0]; }
- (void)setMinimumTrackImage:(UIImage *)image forState:(UIControlState)state {
  [self _apxSet:image state:state kind:1];
}
- (void)setMaximumTrackImage:(UIImage *)image forState:(UIControlState)state {
  [self _apxSet:image state:state kind:2];
}
- (UIImage *)thumbImageForState:(UIControlState)state { return _images[0][@(state)]; }
- (UIImage *)minimumTrackImageForState:(UIControlState)state { return _images[1][@(state)]; }
- (UIImage *)maximumTrackImageForState:(UIControlState)state { return _images[2][@(state)]; }
- (UIImage *)_apxCurrent:(int)kind { return _images[kind][@(self.state)] ?: _images[kind][@(UIControlStateNormal)]; }
- (UIImage *)currentThumbImage { return [self _apxCurrent:0]; }
- (UIImage *)currentMinimumTrackImage { return [self _apxCurrent:1]; }
- (UIImage *)currentMaximumTrackImage { return [self _apxCurrent:2]; }

- (CGRect)minimumValueImageRectForBounds:(CGRect)b {
  CGSize s = _minimumValueImage.size;
  return CGRectMake(b.origin.x, CGRectGetMidY(b) - s.height / 2, s.width, s.height);
}
- (CGRect)maximumValueImageRectForBounds:(CGRect)b {
  CGSize s = _maximumValueImage.size;
  return CGRectMake(CGRectGetMaxX(b) - s.width, CGRectGetMidY(b) - s.height / 2, s.width, s.height);
}
- (CGRect)trackRectForBounds:(CGRect)b {
  double left = _minimumValueImage ? _minimumValueImage.size.width + 16 : 2,
         right = _maximumValueImage ? _maximumValueImage.size.width + 16 : 2;
  double h = self.currentMinimumTrackImage ? self.currentMinimumTrackImage.size.height : 4;
  return CGRectMake(b.origin.x + left, CGRectGetMidY(b) - h / 2, MAX(0, b.size.width - left - right), h);
}
- (CGRect)thumbRectForBounds:(CGRect)b trackRect:(CGRect)track value:(float)value {
  CGSize s = self.currentThumbImage ? self.currentThumbImage.size : CGSizeMake(28, 28);
  double span = _maximumValue - _minimumValue, at = span > 0 ? (value - _minimumValue) / span : 0;
  if (apx_right_to_left(self)) at = 1 - at;
  return CGRectMake(track.origin.x - 1 + at * (track.size.width + 2 - s.width), CGRectGetMidY(track) - s.height / 2,
                    s.width, s.height);
}
- (void)layoutSubviews {
  [super layoutSubviews];
  CGRect b = self.bounds, track = [self trackRectForBounds:b],
         thumb = [self thumbRectForBounds:b trackRect:track value:_value];
  UIImage *min = self.currentMinimumTrackImage, *max = self.currentMaximumTrackImage, *knob = self.currentThumbImage;
  double mid = CGRectGetMidX(thumb);
  BOOL rtl = apx_right_to_left(self);
  _maxTrack.frame = track;
  _minTrack.frame = rtl ? CGRectMake(mid, track.origin.y, CGRectGetMaxX(track) - mid, track.size.height)
                        : CGRectMake(track.origin.x, track.origin.y, MAX(0, mid - track.origin.x), track.size.height);
  _minTrack.image = min, _maxTrack.image = max;
  _minTrack.layer.cornerRadius = min ? 0 : 2;
  _maxTrack.layer.cornerRadius = max ? 0 : 2;
  _minTrack.backgroundColor = min ? nil : (_minimumTrackTintColor ?: self.tintColor);
  _maxTrack.backgroundColor = max ? nil : (_maximumTrackTintColor ?: UIColor.systemFillColor);
  _thumb.frame = thumb;
  _thumb.image = knob;
  _thumb.backgroundColor = knob ? nil : (_thumbTintColor ?: UIColor.whiteColor);
  _thumb.layer.cornerRadius = knob ? 0 : thumb.size.height / 2;
  _thumb.layer.shadowOpacity = knob ? 0 : 0.2;
  _thumb.layer.shadowRadius = 3;
  _thumb.layer.shadowOffset = CGSizeMake(0, 2);
  if (_minimumValueImage && !_minIcon) [self addSubview:_minIcon = [[UIImageView alloc] initWithFrame:CGRectZero]];
  if (_maximumValueImage && !_maxIcon) [self addSubview:_maxIcon = [[UIImageView alloc] initWithFrame:CGRectZero]];
  _minIcon.image = _minimumValueImage, _maxIcon.image = _maximumValueImage;
  _minIcon.frame = [self minimumValueImageRectForBounds:b];
  _maxIcon.frame = [self maximumValueImageRectForBounds:b];
}

// Only the thumb can be taken; the track does nothing, as on iOS.
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
  CGPoint p = [touch locationInView:self];
  CGRect b = self.bounds, thumb = [self thumbRectForBounds:b trackRect:[self trackRectForBounds:b] value:_value];
  if (!CGRectContainsPoint(CGRectInset(thumb, -10, -10), p)) return NO;
  _grab = p.x - CGRectGetMidX(thumb);
  return YES;
}
// Moving the thumb quickly is the slider's too, when a view around it recognises swipes.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
  if (g.view != self && self.tracking && g.numberOfTouches == 1 &&
      [g isKindOfClass:[UISwipeGestureRecognizer class]]) {
    UISwipeGestureRecognizerDirection across =
        UISwipeGestureRecognizerDirectionLeft | UISwipeGestureRecognizerDirectionRight;
    if (((UISwipeGestureRecognizer *)g).direction & across) return NO;
  }
  return [super gestureRecognizerShouldBegin:g];
}
- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
  CGRect b = self.bounds, track = [self trackRectForBounds:b],
         thumb = [self thumbRectForBounds:b trackRect:track value:_value];
  double room = track.size.width + 2 - thumb.size.width;
  double at =
      room > 0 ? ([touch locationInView:self].x - _grab - (track.origin.x - 1) - thumb.size.width / 2) / room : 0;
  at = MAX(0, MIN(1, at));
  if (apx_right_to_left(self)) at = 1 - at;
  float value = _minimumValue + at * (_maximumValue - _minimumValue);
  if (value == _value) return YES;
  self.value = value;
  if (_continuous) apx_send_value_changed(self);
  return YES;
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
  if (!_continuous) apx_send_value_changed(self);
}
- (BOOL)isAccessibilityElement { return YES; }
- (UIAccessibilityTraits)accessibilityTraits { return [super accessibilityTraits] | UIAccessibilityTraitAdjustable; }
- (NSString *)accessibilityValue {
  double span = _maximumValue - _minimumValue;
  return [NSString stringWithFormat:@"%d%%", (int)lround(span > 0 ? (_value - _minimumValue) / span * 100 : 0)];
}
- (void)_apxStep:(int)direction {
  self.value = _value + direction * (_maximumValue - _minimumValue) / 10;
  apx_send_value_changed(self);
}
- (void)accessibilityIncrement { [self _apxStep:1]; }
- (void)accessibilityDecrement { [self _apxStep:-1]; }
@end
