#ifndef APX_UIPANGESTURERECOGNIZER_H
#define APX_UIPANGESTURERECOGNIZER_H
#import <UIKit/UIGestureRecognizer.h>
typedef NS_OPTIONS(NSInteger, UIScrollTypeMask) {
  UIScrollTypeMaskDiscrete = 1 << 0, UIScrollTypeMaskContinuous = 1 << 1, UIScrollTypeMaskAll = 3
};
@interface UIPanGestureRecognizer : UIGestureRecognizer
@property(nonatomic) NSUInteger minimumNumberOfTouches;
@property(nonatomic) NSUInteger maximumNumberOfTouches;
- (CGPoint)translationInView:(UIView *)view;
- (void)setTranslation:(CGPoint)translation inView:(UIView *)view;
- (CGPoint)velocityInView:(UIView *)view;
@property(nonatomic) UIScrollTypeMask allowedScrollTypesMask;
@end
#endif
