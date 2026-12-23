#ifndef APX_UIBARITEM_H
#define APX_UIBARITEM_H
#import <UIKit/UIControl.h>
#import <UIKit/UIGeometry.h>
#import <UIKit/UIImage.h>
#import <UIKit/UIAppearance.h>
#import <UIKit/UIBarCommon.h>
#import <UIKit/UIMenu.h>
@interface UIBarItem : NSObject <NSCoding>
@property (nonatomic, getter=isEnabled) BOOL enabled;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIImage *image, *landscapeImagePhone, *largeContentSizeImage;
@property (nonatomic) UIEdgeInsets imageInsets, landscapeImagePhoneInsets;
@property (nonatomic) NSInteger tag;
@property (nonatomic, copy) NSString *accessibilityIdentifier;
- (void)setTitleTextAttributes:(NSDictionary<NSAttributedStringKey, id> *)attributes forState:(UIControlState)state;
- (NSDictionary<NSAttributedStringKey, id> *)titleTextAttributesForState:(UIControlState)state;
@end
@interface UIBarItem (UIAppearance) <UIAppearance>
@end
typedef NS_ENUM(NSInteger, UIBarButtonItemStyle) {
  UIBarButtonItemStylePlain, UIBarButtonItemStyleBordered, UIBarButtonItemStyleDone,
};
typedef NS_ENUM(NSInteger, UIBarButtonSystemItem) {
  UIBarButtonSystemItemDone, UIBarButtonSystemItemCancel, UIBarButtonSystemItemEdit, UIBarButtonSystemItemSave,
  UIBarButtonSystemItemAdd, UIBarButtonSystemItemFlexibleSpace, UIBarButtonSystemItemFixedSpace, UIBarButtonSystemItemCompose,
  UIBarButtonSystemItemReply, UIBarButtonSystemItemAction, UIBarButtonSystemItemOrganize, UIBarButtonSystemItemBookmarks,
  UIBarButtonSystemItemSearch, UIBarButtonSystemItemRefresh, UIBarButtonSystemItemStop, UIBarButtonSystemItemCamera,
  UIBarButtonSystemItemTrash, UIBarButtonSystemItemPlay, UIBarButtonSystemItemPause, UIBarButtonSystemItemRewind,
  UIBarButtonSystemItemFastForward, UIBarButtonSystemItemUndo, UIBarButtonSystemItemRedo, UIBarButtonSystemItemPageCurl,
  UIBarButtonSystemItemClose,
};
@interface UIBarButtonItem : UIBarItem
- (instancetype)init;
- (instancetype)initWithImage:(UIImage *)image style:(UIBarButtonItemStyle)style target:(id)target action:(SEL)action;
- (instancetype)initWithImage:(UIImage *)image landscapeImagePhone:(UIImage *)landscapeImagePhone
                        style:(UIBarButtonItemStyle)style target:(id)target action:(SEL)action;
- (instancetype)initWithTitle:(NSString *)title style:(UIBarButtonItemStyle)style target:(id)target action:(SEL)action;
- (instancetype)initWithBarButtonSystemItem:(UIBarButtonSystemItem)systemItem target:(id)target action:(SEL)action;
- (instancetype)initWithCustomView:(UIView *)customView;
- (instancetype)initWithBarButtonSystemItem:(UIBarButtonSystemItem)systemItem primaryAction:(UIAction *)primaryAction;
- (instancetype)initWithPrimaryAction:(UIAction *)primaryAction;
- (instancetype)initWithBarButtonSystemItem:(UIBarButtonSystemItem)systemItem menu:(UIMenu *)menu;
- (instancetype)initWithTitle:(NSString *)title menu:(UIMenu *)menu;
- (instancetype)initWithImage:(UIImage *)image menu:(UIMenu *)menu;
- (instancetype)initWithPrimaryAction:(UIAction *)primaryAction menu:(UIMenu *)menu;
+ (instancetype)fixedSpaceItemOfWidth:(CGFloat)width;
+ (instancetype)flexibleSpaceItem;
@property (nonatomic) UIBarButtonItemStyle style;
@property (nonatomic) CGFloat width;
@property (nonatomic, copy) NSSet<NSString *> *possibleTitles;
@property (nonatomic, strong) UIView *customView;
@property (nonatomic) SEL action;
@property (nonatomic, weak) id target;
@property (nonatomic, copy) UIAction *primaryAction;
@property (nonatomic, copy) UIMenu *menu;
@property (nonatomic, getter=isSelected) BOOL selected;
@property (nonatomic, getter=isHidden) BOOL hidden;
@property (nonatomic, strong) UIColor *tintColor;
- (void)setBackgroundImage:(UIImage *)image forState:(UIControlState)state barMetrics:(UIBarMetrics)barMetrics;
- (UIImage *)backgroundImageForState:(UIControlState)state barMetrics:(UIBarMetrics)barMetrics;
- (void)setBackgroundImage:(UIImage *)image forState:(UIControlState)state style:(UIBarButtonItemStyle)style
                barMetrics:(UIBarMetrics)barMetrics;
- (UIImage *)backgroundImageForState:(UIControlState)state style:(UIBarButtonItemStyle)style barMetrics:(UIBarMetrics)barMetrics;
- (void)setBackgroundVerticalPositionAdjustment:(CGFloat)adjustment forBarMetrics:(UIBarMetrics)barMetrics;
- (CGFloat)backgroundVerticalPositionAdjustmentForBarMetrics:(UIBarMetrics)barMetrics;
- (void)setTitlePositionAdjustment:(UIOffset)adjustment forBarMetrics:(UIBarMetrics)barMetrics;
- (UIOffset)titlePositionAdjustmentForBarMetrics:(UIBarMetrics)barMetrics;
- (void)setBackButtonBackgroundVerticalPositionAdjustment:(CGFloat)adjustment forBarMetrics:(UIBarMetrics)barMetrics;
- (CGFloat)backButtonBackgroundVerticalPositionAdjustmentForBarMetrics:(UIBarMetrics)barMetrics;
- (UIOffset)backButtonTitlePositionAdjustmentForBarMetrics:(UIBarMetrics)barMetrics;
- (UIImage *)backButtonBackgroundImageForState:(UIControlState)state barMetrics:(UIBarMetrics)barMetrics;
- (void)setBackButtonTitlePositionAdjustment:(UIOffset)adjustment forBarMetrics:(UIBarMetrics)barMetrics;
- (void)setBackButtonBackgroundImage:(UIImage *)image forState:(UIControlState)state barMetrics:(UIBarMetrics)barMetrics;
@end
@interface UIBarButtonItemGroup : NSObject
@property (nonatomic, readwrite, copy) NSArray<UIBarButtonItem *> *barButtonItems;
@property (nonatomic, readwrite, strong) UIBarButtonItem *representativeItem;
- (instancetype)initWithBarButtonItems:(NSArray<UIBarButtonItem *> *)barButtonItems
                    representativeItem:(UIBarButtonItem *)representativeItem;
@end
typedef NS_ENUM(NSInteger, UITabBarSystemItem) {
  UITabBarSystemItemMore, UITabBarSystemItemFavorites, UITabBarSystemItemFeatured, UITabBarSystemItemTopRated,
  UITabBarSystemItemRecents, UITabBarSystemItemContacts, UITabBarSystemItemHistory, UITabBarSystemItemBookmarks,
  UITabBarSystemItemSearch, UITabBarSystemItemDownloads, UITabBarSystemItemMostRecent, UITabBarSystemItemMostViewed,
};
@interface UITabBarItem : UIBarItem
- (instancetype)initWithTitle:(NSString *)title image:(UIImage *)image tag:(NSInteger)tag;
- (instancetype)initWithTitle:(NSString *)title image:(UIImage *)image selectedImage:(UIImage *)selectedImage;
- (instancetype)initWithTabBarSystemItem:(UITabBarSystemItem)systemItem tag:(NSInteger)tag;
@property (nonatomic, strong) UIImage *selectedImage;
@property (nonatomic, copy) NSString *badgeValue;
@property (nonatomic, copy) UIColor *badgeColor;
@property (nonatomic) UIOffset titlePositionAdjustment;
- (void)setFinishedSelectedImage:(UIImage *)selectedImage withFinishedUnselectedImage:(UIImage *)unselectedImage;
- (UIImage *)finishedSelectedImage;
- (UIImage *)finishedUnselectedImage;
@property (nonatomic, copy) id standardAppearance, scrollEdgeAppearance;
@end
#endif
