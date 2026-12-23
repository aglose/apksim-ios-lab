#ifndef APX_UIPAGECONTROL_H
#define APX_UIPAGECONTROL_H
#import <UIKit/UIControl.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIImage.h>
typedef NS_ENUM(NSInteger, UIPageControlBackgroundStyle) {
  UIPageControlBackgroundStyleAutomatic, UIPageControlBackgroundStyleProminent, UIPageControlBackgroundStyleMinimal,
};
typedef NS_ENUM(NSInteger, UIPageControlInteractionState) {
  UIPageControlInteractionStateNone, UIPageControlInteractionStateDiscrete, UIPageControlInteractionStateContinuous,
};
@interface UIPageControl : UIControl
@property (nonatomic) NSInteger numberOfPages, currentPage;
@property (nonatomic) BOOL hidesForSinglePage;
@property (nonatomic, strong) UIColor *pageIndicatorTintColor, *currentPageIndicatorTintColor;
@property (nonatomic) UIPageControlBackgroundStyle backgroundStyle;
@property (nonatomic) BOOL allowsContinuousInteraction;
@property (nonatomic, strong) UIImage *preferredIndicatorImage;
@property (nonatomic) BOOL defersCurrentPageDisplay;
@property (nonatomic, readonly) UIPageControlInteractionState interactionState;
- (UIImage *)indicatorImageForPage:(NSInteger)page;
- (void)setIndicatorImage:(UIImage *)image forPage:(NSInteger)page;
- (void)updateCurrentPageDisplay;
- (CGSize)sizeForNumberOfPages:(NSInteger)pageCount;
@end
#endif
