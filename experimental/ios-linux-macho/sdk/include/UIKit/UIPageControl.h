#ifndef APX_UIPAGECONTROL_H
#define APX_UIPAGECONTROL_H
#import <UIKit/UIControl.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIImage.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, UIPageControlBackgroundStyle) {
  UIPageControlBackgroundStyleAutomatic, UIPageControlBackgroundStyleProminent, UIPageControlBackgroundStyleMinimal,
} NS_SWIFT_NAME(UIPageControl.BackgroundStyle);
typedef NS_ENUM(NSInteger, UIPageControlInteractionState) {
  UIPageControlInteractionStateNone, UIPageControlInteractionStateDiscrete, UIPageControlInteractionStateContinuous,
} NS_SWIFT_NAME(UIPageControl.InteractionState);
NS_SWIFT_UI_ACTOR
@interface UIPageControl : UIControl
@property (nonatomic) NSInteger numberOfPages;
@property (nonatomic) NSInteger currentPage;
@property (nonatomic) BOOL hidesForSinglePage;
@property(nonatomic, strong, nullable) UIColor *pageIndicatorTintColor;
@property(nonatomic, strong, nullable) UIColor *currentPageIndicatorTintColor;
@property (nonatomic) UIPageControlBackgroundStyle backgroundStyle;
@property (nonatomic) BOOL allowsContinuousInteraction;
@property(nonatomic, strong, nullable) UIImage *preferredIndicatorImage;
@property (nonatomic) BOOL defersCurrentPageDisplay;
@property (nonatomic, readonly) UIPageControlInteractionState interactionState;
- (nullable UIImage *)indicatorImageForPage:(NSInteger)page;
- (void)setIndicatorImage:(nullable UIImage *)image forPage:(NSInteger)page;
- (void)updateCurrentPageDisplay;
- (CGSize)sizeForNumberOfPages:(NSInteger)pageCount;
@end
NS_ASSUME_NONNULL_END
#endif
