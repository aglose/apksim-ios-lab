#import "UIKitCore_Private.h"
#include <pthread.h>
#include <string.h>

#define CATEGORY(name, value) UIContentSizeCategory const UIContentSizeCategory##name = @"UICTContentSizeCategory" value
CATEGORY(ExtraSmall, "XS");
CATEGORY(Small, "S");
CATEGORY(Medium, "M");
CATEGORY(Large, "L");
CATEGORY(ExtraLarge, "XL");
CATEGORY(ExtraExtraLarge, "XXL");
CATEGORY(ExtraExtraExtraLarge, "XXXL");
CATEGORY(AccessibilityMedium, "AccessibilityM");
CATEGORY(AccessibilityLarge, "AccessibilityL");
CATEGORY(AccessibilityExtraLarge, "AccessibilityXL");
CATEGORY(AccessibilityExtraExtraLarge, "AccessibilityXXL");
CATEGORY(AccessibilityExtraExtraExtraLarge, "AccessibilityXXXL");
UIContentSizeCategory const UIContentSizeCategoryUnspecified = @"_UICTContentSizeCategoryUnspecified";
NSNotificationName const UIContentSizeCategoryDidChangeNotification = @"UIContentSizeCategoryDidChangeNotification";
NSString *const UIContentSizeCategoryNewValueKey = @"UIContentSizeCategoryNewValueKey";

static NSInteger rank(NSString *category) {
  static NSArray *all;
  if (!all) {
    all = @[
      UIContentSizeCategoryExtraSmall, UIContentSizeCategorySmall, UIContentSizeCategoryMedium,
      UIContentSizeCategoryLarge, UIContentSizeCategoryExtraLarge, UIContentSizeCategoryExtraExtraLarge,
      UIContentSizeCategoryExtraExtraExtraLarge, UIContentSizeCategoryAccessibilityMedium,
      UIContentSizeCategoryAccessibilityLarge, UIContentSizeCategoryAccessibilityExtraLarge,
      UIContentSizeCategoryAccessibilityExtraExtraLarge, UIContentSizeCategoryAccessibilityExtraExtraExtraLarge
    ];
  }
  NSUInteger i = category ? [all indexOfObject:category] : NSNotFound;
  return i == NSNotFound ? -1 : (NSInteger)i;
}
BOOL UIContentSizeCategoryIsAccessibilityCategory(UIContentSizeCategory category) { return rank(category) >= 7; }
NSComparisonResult UIContentSizeCategoryCompareToCategory(UIContentSizeCategory a, UIContentSizeCategory b) {
  NSInteger x = rank(a), y = rank(b);
  if (x < 0 || y < 0) {
    [NSException raise:NSInvalidArgumentException format:@"Cannot compare the content size categories %@ and %@", a, b];
  }
  return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
}

typedef struct {
  NSInteger idiom, style, direction, gamut, contrast, level, legibility, active, horizontal, vertical, force;
  CGFloat scale;
} Values;
static const Values kUnspecified = {-1, 0, -1, -1, -1, -1, -1, -1, 0, 0, 0, 0};

// Mutable while a trait block runs; never after it was handed out.
@interface UITraitCollection () <UIMutableTraits> {
 @package
  Values _v;
  NSString *_category;
}
@end

// Every thread has a current one of its own.
static void releaseTraits(void *t) { (void)(__bridge_transfer id)t; }
static pthread_key_t currentKey(void) {
  static pthread_key_t key;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ pthread_key_create(&key, releaseTraits); });
  return key;
}
UITraitCollection *ApxSwapTraits(UITraitCollection *t) {
  UITraitCollection *before = (__bridge_transfer id)pthread_getspecific(currentKey());
  pthread_setspecific(currentKey(), (__bridge_retained void *)t);
  return before;
}

@implementation UITraitCollection
#define TRAIT(type, name, Name, field, argument)                           \
  -(type)name {                                                            \
    return (type)_v.field;                                                 \
  }                                                                        \
  -(void)set##Name : (type)value {                                         \
    _v.field = value;                                                      \
  }                                                                        \
  +(UITraitCollection *)traitCollectionWith##argument : (type)value {      \
    UITraitCollection *t = [UITraitCollection new];                        \
    t->_v.field = value;                                                   \
    return t;                                                              \
  }
TRAIT(UIUserInterfaceIdiom, userInterfaceIdiom, UserInterfaceIdiom, idiom, UserInterfaceIdiom)
TRAIT(UIUserInterfaceStyle, userInterfaceStyle, UserInterfaceStyle, style, UserInterfaceStyle)
TRAIT(UITraitEnvironmentLayoutDirection, layoutDirection, LayoutDirection, direction, LayoutDirection)
TRAIT(CGFloat, displayScale, DisplayScale, scale, DisplayScale)
TRAIT(UIUserInterfaceSizeClass, horizontalSizeClass, HorizontalSizeClass, horizontal, HorizontalSizeClass)
TRAIT(UIUserInterfaceSizeClass, verticalSizeClass, VerticalSizeClass, vertical, VerticalSizeClass)
TRAIT(UIForceTouchCapability, forceTouchCapability, ForceTouchCapability, force, ForceTouchCapability)
TRAIT(UIDisplayGamut, displayGamut, DisplayGamut, gamut, DisplayGamut)
TRAIT(UIAccessibilityContrast, accessibilityContrast, AccessibilityContrast, contrast, AccessibilityContrast)
TRAIT(UIUserInterfaceLevel, userInterfaceLevel, UserInterfaceLevel, level, UserInterfaceLevel)
TRAIT(UILegibilityWeight, legibilityWeight, LegibilityWeight, legibility, LegibilityWeight)
TRAIT(UIUserInterfaceActiveAppearance, activeAppearance, ActiveAppearance, active, ActiveAppearance)
- (UIContentSizeCategory)preferredContentSizeCategory {
  return _category ?: UIContentSizeCategoryUnspecified;
}
- (void)setPreferredContentSizeCategory:(UIContentSizeCategory)category {
  _category = [category isEqualToString:UIContentSizeCategoryUnspecified] ? nil : [category copy];
}
+ (UITraitCollection *)traitCollectionWithPreferredContentSizeCategory:(UIContentSizeCategory)category {
  UITraitCollection *t = [UITraitCollection new];
  t.preferredContentSizeCategory = category;
  return t;
}
- (instancetype)init {
  if ((self = [super init])) _v = kUnspecified;
  return self;
}
+ (BOOL)supportsSecureCoding {
  return YES;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  if ((self = [self init])) {
    _v.style = [coder decodeIntegerForKey:@"style"];
    _v.horizontal = [coder decodeIntegerForKey:@"horizontal"];
    _v.vertical = [coder decodeIntegerForKey:@"vertical"];
    _v.scale = [coder decodeDoubleForKey:@"scale"];
    _category = [[coder decodeObjectOfClass:[NSString class] forKey:@"category"] copy];
  }
  return self;
}
- (void)encodeWithCoder:(NSCoder *)coder {
  [coder encodeInteger:_v.style forKey:@"style"];
  [coder encodeInteger:_v.horizontal forKey:@"horizontal"];
  [coder encodeInteger:_v.vertical forKey:@"vertical"];
  [coder encodeDouble:_v.scale forKey:@"scale"];
  [coder encodeObject:_category forKey:@"category"];
}
- (id)copyWithZone:(NSZone *)zone {
  return self;
}
- (UITraitCollection *)_apxMutable {
  UITraitCollection *t = [UITraitCollection new];
  t->_v = _v;
  t->_category = _category;
  return t;
}
+ (UITraitCollection *)traitCollectionWithTraits:(void (^)(id<UIMutableTraits>))mutations {
  UITraitCollection *t = [UITraitCollection new];
  if (mutations) mutations(t);
  return t;
}
- (UITraitCollection *)traitCollectionByModifyingTraits:(void (^)(id<UIMutableTraits>))mutations {
  UITraitCollection *t = [self _apxMutable];
  if (mutations) mutations(t);
  return t;
}
+ (UITraitCollection *)traitCollectionWithTraitsFromCollections:(NSArray<UITraitCollection *> *)list {
  UITraitCollection *t = [UITraitCollection new];
  const Values *none = &kUnspecified;
  for (UITraitCollection *o in list) {
#define TAKE(field) \
  if (o->_v.field != none->field) t->_v.field = o->_v.field
    TAKE(idiom);
    TAKE(style);
    TAKE(direction);
    TAKE(gamut);
    TAKE(contrast);
    TAKE(level);
    TAKE(legibility);
    TAKE(active);
    TAKE(horizontal);
    TAKE(vertical);
    TAKE(force);
    TAKE(scale);
    if (o->_category) t->_category = o->_category;
  }
  return t;
}
- (BOOL)containsTraitsInCollection:(UITraitCollection *)o {
  if (!o) return YES;
#define HAS(field) \
  if (o->_v.field != kUnspecified.field && o->_v.field != _v.field) return NO
  HAS(idiom);
  HAS(style);
  HAS(direction);
  HAS(gamut);
  HAS(contrast);
  HAS(level);
  HAS(legibility);
  HAS(active);
  HAS(horizontal);
  HAS(vertical);
  HAS(force);
  HAS(scale);
  return !o->_category || [o->_category isEqualToString:_category];
}
- (BOOL)isEqual:(id)other {
  if (other == self) return YES;
  if (![other isKindOfClass:[UITraitCollection class]]) return NO;
  UITraitCollection *o = other;
  return memcmp(&o->_v, &_v, sizeof _v) == 0 && (o->_category == _category || [o->_category isEqualToString:_category]);
}
- (NSUInteger)hash {
  return _v.style * 31 + _v.horizontal * 7 + _v.vertical * 3 + (NSUInteger)_v.scale + _category.hash;
}
- (BOOL)hasDifferentColorAppearanceComparedToTraitCollection:(UITraitCollection *)o {
  if (!o) return YES;
  return o->_v.style != _v.style || o->_v.contrast != _v.contrast || o->_v.level != _v.level ||
         o->_v.gamut != _v.gamut || o->_v.active != _v.active;
}
+ (UITraitCollection *)currentTraitCollection {
  return (__bridge id)pthread_getspecific(currentKey()) ?: ApxMainTraits();
}
+ (void)setCurrentTraitCollection:(UITraitCollection *)t {
  ApxSwapTraits(t);
}
- (void)performAsCurrentTraitCollection:(NS_NOESCAPE void (^)(void))actions {
  UITraitCollection *before = ApxSwapTraits(self);
  actions();
  ApxSwapTraits(before);
}
- (NSString *)description {
  static NSString *const styles[] = {@"Unspecified", @"Light", @"Dark"}, *const sizes[] = {@"Unspecified", @"Compact",
                                                                                           @"Regular"};
  return [NSString stringWithFormat:@"<UITraitCollection: %p; UserInterfaceIdiom = %@, DisplayScale = %g, "
                                    @"HorizontalSizeClass = %@, VerticalSizeClass = %@, UserInterfaceStyle = %@, "
                                    @"PreferredContentSizeCategory = %@>",
                                    self,
                                    _v.idiom == 0   ? @"Phone"
                                    : _v.idiom == 1 ? @"Pad"
                                                    : @"Unspecified",
                                    _v.scale, sizes[_v.horizontal], sizes[_v.vertical], styles[_v.style],
                                    [self.preferredContentSizeCategory
                                        stringByReplacingOccurrencesOfString:@"UICTContentSizeCategory"
                                                                  withString:@""]];
}
@end

#define DEFINITION(name) \
  @implementation name  \
  @end
DEFINITION(UITraitUserInterfaceStyle)
DEFINITION(UITraitHorizontalSizeClass)
DEFINITION(UITraitVerticalSizeClass)
DEFINITION(UITraitPreferredContentSizeCategory)
DEFINITION(UITraitLayoutDirection)
DEFINITION(UITraitDisplayScale)
DEFINITION(UITraitUserInterfaceLevel)
DEFINITION(UITraitLegibilityWeight)
DEFINITION(UITraitAccessibilityContrast)
