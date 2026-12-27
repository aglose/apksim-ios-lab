// Names from before iOS 6 to 10 that iOS keeps for the apps that use them.
#import "Controls_Private.h"

NSString *const UITextAttributeFont = @"NSFont", *const UITextAttributeTextColor = @"NSColor";
NSString *const UITextAttributeTextShadowColor = @"UITextAttributeTextShadowColor";
NSString *const UITextAttributeTextShadowOffset = @"UITextAttributeTextShadowOffset";
NSNotificationName const UITextInputCurrentInputModeDidChangeNotification =
    @"UITextInputCurrentInputModeDidChangeNotification";

@implementation UIButton (ApxDeprecated)
- (UIFont *)font { return self.titleLabel.font; }
- (void)setFont:(UIFont *)font { self.titleLabel.font = font; }
- (NSLineBreakMode)lineBreakMode { return self.titleLabel.lineBreakMode; }
- (void)setLineBreakMode:(NSLineBreakMode)mode { self.titleLabel.lineBreakMode = mode; }
- (CGSize)titleShadowOffset { return self.titleLabel.shadowOffset; }
- (void)setTitleShadowOffset:(CGSize)offset { self.titleLabel.shadowOffset = offset; }
@end

@implementation UITabBar (ApxDeprecated)
- (UIColor *)selectedImageTintColor { return self.tintColor; }
- (void)setSelectedImageTintColor:(UIColor *)color { self.tintColor = color; }
@end

@implementation UITableViewCell (UITableViewCellDeprecated)
- (NSString *)text { return self.textLabel.text; }
- (void)setText:(NSString *)text { self.textLabel.text = text; }
- (UIFont *)font { return self.textLabel.font; }
- (void)setFont:(UIFont *)font { self.textLabel.font = font; }
- (NSTextAlignment)textAlignment { return self.textLabel.textAlignment; }
- (void)setTextAlignment:(NSTextAlignment)alignment { self.textLabel.textAlignment = alignment; }
- (UIColor *)textColor { return self.textLabel.textColor; }
- (void)setTextColor:(UIColor *)color { self.textLabel.textColor = color; }
- (UIColor *)selectedTextColor { return self.textLabel.highlightedTextColor; }
- (void)setSelectedTextColor:(UIColor *)color { self.textLabel.highlightedTextColor = color; }
- (UIImage *)image { return self.imageView.image; }
- (void)setImage:(UIImage *)image {
  self.imageView.image = image;
  [self setNeedsLayout];
}
- (UIImage *)selectedImage { return self.imageView.highlightedImage; }
- (void)setSelectedImage:(UIImage *)image { self.imageView.highlightedImage = image; }
- (NSLineBreakMode)lineBreakMode { return self.textLabel.lineBreakMode; }
- (void)setLineBreakMode:(NSLineBreakMode)mode { self.textLabel.lineBreakMode = mode; }
@end

// ---- The accelerometer before CoreMotion ----
@implementation UIAcceleration
@end
@implementation UIAccelerometer
+ (UIAccelerometer *)sharedAccelerometer {
  static UIAccelerometer *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    shared = [UIAccelerometer new];
    shared->_updateInterval = 0.1;
  });
  return shared;
}
- (void)setDelegate:(id<UIAccelerometerDelegate>)delegate {
  _delegate = delegate;
  if (delegate) apx_gap("UIAccelerometer: there is no accelerometer; the delegate hears nothing");
}
@end

// ---- The keyboard's language ----
// Apps refuse what is typed while there is none, or while it is "emoji".
@implementation UITextInputMode
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithCoder:(NSCoder *)coder { return [super init]; }
- (void)encodeWithCoder:(NSCoder *)coder {}
+ (UITextInputMode *)currentInputMode {
  static UITextInputMode *mode;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ mode = [UITextInputMode new]; });
  return mode;
}
+ (NSArray<UITextInputMode *> *)activeInputModes { return @[ [self currentInputMode] ]; }
- (NSString *)primaryLanguage {
  NSString *first = NSLocale.preferredLanguages.firstObject ?: @"en";
  if ([first containsString:@"-"]) return first;
  NSString *region = [NSLocale.currentLocale objectForKey:NSLocaleCountryCode] ?: @"US";
  return [NSString stringWithFormat:@"%@-%@", first, region];
}
@end

// ---- Popovers of the iPad ----
@implementation UIPopoverController {
  UIViewController *_content;
}
@synthesize contentViewController = _content;
- (instancetype)initWithContentViewController:(UIViewController *)content {
  if (UIDevice.currentDevice.userInterfaceIdiom != UIUserInterfaceIdiomPad)
    [NSException raise:NSInvalidArgumentException
                format:@"-[UIPopoverController initWithContentViewController:] called when not running under "
                       @"UIUserInterfaceIdiomPad."];
  apx_gap("UIPopoverController: a popover on the iPad");
  if ((self = [super init])) _content = content;
  return self;
}
- (void)setContentViewController:(UIViewController *)content animated:(BOOL)animated { _content = content; }
- (void)setPopoverContentSize:(CGSize)size animated:(BOOL)animated { _popoverContentSize = size; }
- (void)presentPopoverFromRect:(CGRect)rect inView:(UIView *)view
      permittedArrowDirections:(UIPopoverArrowDirection)directions animated:(BOOL)animated {}
- (void)presentPopoverFromBarButtonItem:(UIBarButtonItem *)item
               permittedArrowDirections:(UIPopoverArrowDirection)directions
                               animated:(BOOL)animated {
}
- (void)dismissPopoverAnimated:(BOOL)animated {}
@end
@implementation UIStoryboardPopoverSegue
@end
