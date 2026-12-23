#ifndef APX_UIACCELEROMETER_H
#define APX_UIACCELEROMETER_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@class UIAccelerometer;
typedef double UIAccelerationValue;
@interface UIAcceleration : NSObject
@property (nonatomic, readonly) NSTimeInterval timestamp;
@property (nonatomic, readonly) UIAccelerationValue x, y, z;
@end
@protocol UIAccelerometerDelegate <NSObject>
@optional
- (void)accelerometer:(UIAccelerometer *)accelerometer didAccelerate:(UIAcceleration *)acceleration;
@end
@interface UIAccelerometer : NSObject
+ (UIAccelerometer *)sharedAccelerometer;
@property (nonatomic) NSTimeInterval updateInterval;
@property (nonatomic, weak) id<UIAccelerometerDelegate> delegate;
@end
#endif
