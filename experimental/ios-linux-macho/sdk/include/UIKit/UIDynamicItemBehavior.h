#ifndef APX_UIDYNAMICITEMBEHAVIOR_H
#define APX_UIDYNAMICITEMBEHAVIOR_H
#import <UIKit/UIDynamicBehavior.h>
@interface UIDynamicItemBehavior : UIDynamicBehavior
- (instancetype)initWithItems:(NSArray<id<UIDynamicItem>> *)items NS_DESIGNATED_INITIALIZER;
- (void)addItem:(id<UIDynamicItem>)item;
- (void)removeItem:(id<UIDynamicItem>)item;
@property(nonatomic, readonly, copy) NSArray<id<UIDynamicItem>> *items;
@property(readwrite, nonatomic) CGFloat elasticity, friction, density, resistance, angularResistance;
@property(readwrite, nonatomic, getter=isAnchored) BOOL anchored;
@property(readwrite, nonatomic) BOOL allowsRotation;
- (void)addLinearVelocity:(CGPoint)velocity forItem:(id<UIDynamicItem>)item;
- (CGPoint)linearVelocityForItem:(id<UIDynamicItem>)item;
- (void)addAngularVelocity:(CGFloat)velocity forItem:(id<UIDynamicItem>)item;
- (CGFloat)angularVelocityForItem:(id<UIDynamicItem>)item;
@end
#endif
