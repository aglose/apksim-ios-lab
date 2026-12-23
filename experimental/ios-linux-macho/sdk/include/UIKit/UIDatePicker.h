#ifndef APX_UIDATEPICKER_H
#define APX_UIDATEPICKER_H
#import <UIKit/UIControl.h>
typedef NS_ENUM(NSInteger, UIDatePickerMode) {
  UIDatePickerModeTime, UIDatePickerModeDate, UIDatePickerModeDateAndTime, UIDatePickerModeCountDownTimer,
  UIDatePickerModeYearAndMonth = 4269,
};
typedef NS_ENUM(NSInteger, UIDatePickerStyle) {
  UIDatePickerStyleAutomatic, UIDatePickerStyleWheels, UIDatePickerStyleCompact, UIDatePickerStyleInline,
};
@interface UIDatePicker : UIControl <NSCoding>
@property (nonatomic) UIDatePickerMode datePickerMode;
@property (nonatomic, strong) NSLocale *locale;
@property (nonatomic, copy) NSCalendar *calendar;
@property (nonatomic, strong) NSTimeZone *timeZone;
@property (nonatomic, strong) NSDate *date;
@property (nonatomic, strong) NSDate *minimumDate, *maximumDate;
@property (nonatomic) NSTimeInterval countDownDuration;
@property (nonatomic) NSInteger minuteInterval;
- (void)setDate:(NSDate *)date animated:(BOOL)animated;
@property (nonatomic, readonly) UIDatePickerStyle datePickerStyle;
@property (nonatomic) UIDatePickerStyle preferredDatePickerStyle;
@property (nonatomic) BOOL roundsToMinuteInterval;
@end
#endif
