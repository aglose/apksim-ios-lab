#ifndef APX_UICOLLISIONBEHAVIOR_H
#define APX_UICOLLISIONBEHAVIOR_H
#import <UIKit/UIDynamicBehavior.h>
@class UICollisionBehavior;
typedef NS_OPTIONS(NSUInteger, UICollisionBehaviorMode) {
  UICollisionBehaviorModeItems = 1 << 0,
  UICollisionBehaviorModeBoundaries = 1 << 1,
  UICollisionBehaviorModeEverything = NSUIntegerMax
};
@protocol UICollisionBehaviorDelegate <NSObject>
@optional
- (void)collisionBehavior:(UICollisionBehavior *)behavior
      beganContactForItem:(id<UIDynamicItem>)item1
                 withItem:(id<UIDynamicItem>)item2
                  atPoint:(CGPoint)p;
- (void)collisionBehavior:(UICollisionBehavior *)behavior
      endedContactForItem:(id<UIDynamicItem>)item1
                 withItem:(id<UIDynamicItem>)item2;
- (void)collisionBehavior:(UICollisionBehavior *)behavior
      beganContactForItem:(id<UIDynamicItem>)item
   withBoundaryIdentifier:(id<NSCopying>)identifier
                  atPoint:(CGPoint)p;
- (void)collisionBehavior:(UICollisionBehavior *)behavior
      endedContactForItem:(id<UIDynamicItem>)item
   withBoundaryIdentifier:(id<NSCopying>)identifier;
@end
@interface UICollisionBehavior : UIDynamicBehavior
- (instancetype)initWithItems:(NSArray<id<UIDynamicItem>> *)items NS_DESIGNATED_INITIALIZER;
- (void)addItem:(id<UIDynamicItem>)item;
- (void)removeItem:(id<UIDynamicItem>)item;
@property(nonatomic, readonly, copy) NSArray<id<UIDynamicItem>> *items;
@property(nonatomic, readwrite) UICollisionBehaviorMode collisionMode;
@property(nonatomic, readwrite) BOOL translatesReferenceBoundsIntoBoundary;
- (void)setTranslatesReferenceBoundsIntoBoundaryWithInsets:(UIEdgeInsets)insets;
- (void)addBoundaryWithIdentifier:(id<NSCopying>)identifier forPath:(UIBezierPath *)bezierPath;
- (void)addBoundaryWithIdentifier:(id<NSCopying>)identifier fromPoint:(CGPoint)p1 toPoint:(CGPoint)p2;
- (UIBezierPath *)boundaryWithIdentifier:(id<NSCopying>)identifier;
- (void)removeBoundaryWithIdentifier:(id<NSCopying>)identifier;
@property(nonatomic, readonly, copy) NSArray<id<NSCopying>> *boundaryIdentifiers;
- (void)removeAllBoundaries;
@property(nonatomic, weak, readwrite) id<UICollisionBehaviorDelegate> collisionDelegate;
@end
#endif
