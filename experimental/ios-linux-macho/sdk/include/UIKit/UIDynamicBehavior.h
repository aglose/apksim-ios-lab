#ifndef APX_UIDYNAMICBEHAVIOR_H
#define APX_UIDYNAMICBEHAVIOR_H
#import <UIKit/UIGeometry.h>
#import <UIKit/UIInterface.h>
#import <UIKit/UIKitDefines.h>
@class UIBezierPath, UIDynamicAnimator;
typedef NS_ENUM(NSUInteger, UIDynamicItemCollisionBoundsType) {
  UIDynamicItemCollisionBoundsTypeRectangle,
  UIDynamicItemCollisionBoundsTypeEllipse,
  UIDynamicItemCollisionBoundsTypePath
};
@protocol UIDynamicItem <NSObject>
@property(nonatomic, readwrite) CGPoint center;
@property(nonatomic, readonly) CGRect bounds;
@property(nonatomic, readwrite) CGAffineTransform transform;
@optional
@property(nonatomic, readonly) UIDynamicItemCollisionBoundsType collisionBoundsType;
@property(nonatomic, readonly) UIBezierPath *collisionBoundingPath;
@end
@interface UIDynamicBehavior : NSObject
- (void)addChildBehavior:(UIDynamicBehavior *)behavior;
- (void)removeChildBehavior:(UIDynamicBehavior *)behavior;
@property(nonatomic, readonly, copy) NSArray<__kindof UIDynamicBehavior *> *childBehaviors;
@property(nonatomic, copy) void (^action)(void);
- (void)willMoveToAnimator:(UIDynamicAnimator *)dynamicAnimator;
@property(nonatomic, readonly) UIDynamicAnimator *dynamicAnimator;
@end
#endif
