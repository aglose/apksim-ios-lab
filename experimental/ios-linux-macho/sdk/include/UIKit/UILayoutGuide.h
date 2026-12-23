#ifndef APX_UILAYOUTGUIDE_H
#define APX_UILAYOUTGUIDE_H
#import <UIKit/UIGeometry.h>
#import <UIKit/NSLayoutConstraint.h>
#import <UIKit/NSLayoutAnchor.h>
@class UIView;
@interface UILayoutGuide : NSObject <NSCoding>
@property (nonatomic, readonly) CGRect layoutFrame;
@property (nonatomic, weak) UIView *owningView;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, readonly, strong) NSLayoutXAxisAnchor *leadingAnchor, *trailingAnchor, *leftAnchor, *rightAnchor, *centerXAnchor;
@property (nonatomic, readonly, strong) NSLayoutYAxisAnchor *topAnchor, *bottomAnchor, *centerYAnchor;
@property (nonatomic, readonly, strong) NSLayoutDimension *widthAnchor, *heightAnchor;
- (NSArray<NSLayoutConstraint *> *)constraintsAffectingLayoutForAxis:(UILayoutConstraintAxis)axis;
@property (nonatomic, readonly) BOOL hasAmbiguousLayout;
@end
@interface UITrackingLayoutGuide : UILayoutGuide
- (void)setConstraints:(NSArray<NSLayoutConstraint *> *)constraints activeWhenNearEdge:(NSDirectionalRectEdge)edge;
- (void)setConstraints:(NSArray<NSLayoutConstraint *> *)constraints activeWhenAwayFromEdge:(NSDirectionalRectEdge)edge;
- (void)removeAllTrackedConstraints;
@end
@interface UIKeyboardLayoutGuide : UITrackingLayoutGuide
@property (nonatomic) BOOL followsUndockedKeyboard;
@property (nonatomic) BOOL usesBottomSafeArea;
@end
// The deprecated -[UIViewController topLayoutGuide].
@protocol UILayoutSupport <NSObject>
@property (nonatomic, readonly) CGFloat length;
@property (nonatomic, readonly, strong) NSLayoutYAxisAnchor *topAnchor, *bottomAnchor;
@property (nonatomic, readonly, strong) NSLayoutDimension *heightAnchor;
@end
#endif
