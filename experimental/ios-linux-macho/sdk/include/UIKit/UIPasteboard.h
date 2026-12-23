#ifndef APX_UIPASTEBOARD_H
#define APX_UIPASTEBOARD_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@class UIColor, UIImage;
typedef NSString *UIPasteboardName NS_TYPED_EXTENSIBLE_ENUM;
typedef NSString *UIPasteboardOption NS_TYPED_ENUM;
UIKIT_EXTERN UIPasteboardName const UIPasteboardNameGeneral;
@interface UIPasteboard : NSObject
@property(class, nonatomic, readonly) UIPasteboard *generalPasteboard;
+ (UIPasteboard *)pasteboardWithName:(UIPasteboardName)pasteboardName create:(BOOL)create;
+ (UIPasteboard *)pasteboardWithUniqueName;
+ (void)removePasteboardWithName:(UIPasteboardName)pasteboardName;
@property(readonly, nonatomic) UIPasteboardName name;
@property(readonly, getter=isPersistent, nonatomic) BOOL persistent;
- (void)setPersistent:(BOOL)persistent;
@property(readonly, nonatomic) NSInteger changeCount;
@property(nonatomic, readonly) NSArray<NSString *> *pasteboardTypes;
- (BOOL)containsPasteboardTypes:(NSArray<NSString *> *)pasteboardTypes;
- (NSData *)dataForPasteboardType:(NSString *)pasteboardType;
- (id)valueForPasteboardType:(NSString *)pasteboardType;
- (void)setValue:(id)value forPasteboardType:(NSString *)pasteboardType;
- (void)setData:(NSData *)data forPasteboardType:(NSString *)pasteboardType;
@property(readonly, nonatomic) NSInteger numberOfItems;
@property(nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *items;
- (void)addItems:(NSArray<NSDictionary<NSString *, id> *> *)items;
- (void)setItems:(NSArray<NSDictionary<NSString *, id> *> *)items
         options:(NSDictionary<UIPasteboardOption, id> *)options;
@property(nonatomic, copy) NSString *string;
@property(nonatomic, copy) NSArray<NSString *> *strings;
@property(nonatomic, copy) NSURL *URL;
@property(nonatomic, copy) NSArray<NSURL *> *URLs;
@property(nonatomic, copy) UIImage *image;
@property(nonatomic, copy) NSArray<UIImage *> *images;
@property(nonatomic, copy) UIColor *color;
@property(nonatomic, copy) NSArray<UIColor *> *colors;
@property(nonatomic, readonly) BOOL hasStrings, hasURLs, hasImages, hasColors;
@end
UIKIT_EXTERN NSNotificationName const UIPasteboardChangedNotification, UIPasteboardRemovedNotification;
UIKIT_EXTERN NSString *const UIPasteboardChangedTypesAddedKey, *const UIPasteboardChangedTypesRemovedKey;
UIKIT_EXTERN UIPasteboardOption const UIPasteboardOptionExpirationDate, UIPasteboardOptionLocalOnly;
UIKIT_EXTERN NSString *const UIPasteboardTypeAutomatic;
#endif
