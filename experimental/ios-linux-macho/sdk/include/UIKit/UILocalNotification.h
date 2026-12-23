#ifndef APX_UILOCALNOTIFICATION_H
#define APX_UILOCALNOTIFICATION_H
#import <Foundation/Foundation.h>
#import <UIKit/UIUserNotificationSettings.h>
@class CLRegion;
UIKIT_EXTERN NSString *const UILocalNotificationDefaultSoundName;
@interface UILocalNotification : NSObject <NSCopying, NSCoding>
@property (nonatomic, copy) NSDate *fireDate;
@property (nonatomic, copy) NSTimeZone *timeZone;
@property (nonatomic) NSCalendarUnit repeatInterval;
@property (nonatomic, copy) NSCalendar *repeatCalendar;
@property (nonatomic, copy) CLRegion *region;
@property (nonatomic) BOOL regionTriggersOnce;
@property (nonatomic, copy) NSString *alertBody, *alertAction, *alertLaunchImage, *alertTitle, *soundName, *category;
@property (nonatomic) BOOL hasAction;
@property (nonatomic) NSInteger applicationIconBadgeNumber;
@property (nonatomic, copy) NSDictionary *userInfo;
@end
@interface UIApplication (UILocalNotifications)
- (void)presentLocalNotificationNow:(UILocalNotification *)notification;
- (void)scheduleLocalNotification:(UILocalNotification *)notification;
- (void)cancelLocalNotification:(UILocalNotification *)notification;
- (void)cancelAllLocalNotifications;
@property (nonatomic, copy) NSArray<UILocalNotification *> *scheduledLocalNotifications;
@end
#endif
