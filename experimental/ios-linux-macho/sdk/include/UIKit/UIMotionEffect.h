#ifndef APX_UIMOTIONEFFECT_H
#define APX_UIMOTIONEFFECT_H
#import <Foundation/Foundation.h>
#import <UIKit/UIGeometry.h>
@interface UIMotionEffect : NSObject <NSCopying>
- (NSDictionary<NSString *, id> *)keyPathsAndRelativeValuesForViewerOffset:(UIOffset)viewerOffset;
@end
typedef NS_ENUM(NSInteger, UIInterpolatingMotionEffectType) {
  UIInterpolatingMotionEffectTypeTiltAlongHorizontalAxis, UIInterpolatingMotionEffectTypeTiltAlongVerticalAxis
};
@interface UIInterpolatingMotionEffect : UIMotionEffect
- (instancetype)initWithKeyPath:(NSString *)keyPath type:(UIInterpolatingMotionEffectType)type;
@property(readonly, nonatomic) NSString *keyPath;
@property(readonly, nonatomic) UIInterpolatingMotionEffectType type;
@property(strong, nonatomic) id minimumRelativeValue;
@property(strong, nonatomic) id maximumRelativeValue;
@end
@interface UIMotionEffectGroup : UIMotionEffect
@property(copy, nonatomic) NSArray<__kindof UIMotionEffect *> *motionEffects;
@end
#endif
