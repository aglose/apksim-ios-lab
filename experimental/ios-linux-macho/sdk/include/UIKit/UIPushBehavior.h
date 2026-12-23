#ifndef APX_UIPUSHBEHAVIOR_H
#define APX_UIPUSHBEHAVIOR_H
#import <UIKit/UIDynamicBehavior.h>
typedef NS_ENUM(NSInteger, UIPushBehaviorMode) { UIPushBehaviorModeContinuous, UIPushBehaviorModeInstantaneous };
@interface UIPushBehavior : UIDynamicBehavior
- (instancetype)initWithItems:(NSArray<id<UIDynamicItem>> *)items
                         mode:(UIPushBehaviorMode)mode NS_DESIGNATED_INITIALIZER;
- (void)addItem:(id<UIDynamicItem>)item;
- (void)removeItem:(id<UIDynamicItem>)item;
@property(nonatomic, readonly, copy) NSArray<id<UIDynamicItem>> *items;
- (UIOffset)targetOffsetFromCenterForItem:(id<UIDynamicItem>)item;
- (void)setTargetOffsetFromCenter:(UIOffset)o forItem:(id<UIDynamicItem>)item;
@property(nonatomic, readonly) UIPushBehaviorMode mode;
@property(nonatomic, readwrite) BOOL active;
@property(readwrite, nonatomic) CGFloat angle, magnitude;
@property(readwrite, nonatomic) CGVector pushDirection;
- (void)setAngle:(CGFloat)angle magnitude:(CGFloat)magnitude;
@end
#endif
