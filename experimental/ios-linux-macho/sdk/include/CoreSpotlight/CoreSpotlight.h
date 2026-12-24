#pragma once
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const CSSearchableItemActionType, *const CSSearchableItemActivityIdentifier;
@interface CSSearchableItemAttributeSet : NSObject
- (instancetype)initWithItemContentType:(NSString *)type;
- (instancetype)initWithContentType:(id)type;
@property (copy, nullable) NSString *title, *displayName, *contentDescription;
@property (copy, nullable) NSArray<NSString *> *keywords;
@property (copy, nullable) NSData *thumbnailData;
@property (copy, nullable) NSURL *contentURL, *thumbnailURL;
@end
@interface CSSearchableItem : NSObject
- (instancetype)initWithUniqueIdentifier:(nullable NSString *)identifier domainIdentifier:(nullable NSString *)domain
                           attributeSet:(CSSearchableItemAttributeSet *)attributes;
@property (copy) NSString *uniqueIdentifier;
@property (nullable, copy) NSString *domainIdentifier;
@property (strong) CSSearchableItemAttributeSet *attributeSet;
@property (nullable, copy) NSDate *expirationDate;
@end
typedef void (^ApxIndexCompletion)(NSError *_Nullable);
@interface CSSearchableIndex : NSObject
+ (instancetype)defaultSearchableIndex;
+ (BOOL)isIndexingAvailable;
- (void)indexSearchableItems:(NSArray<CSSearchableItem *> *)items completionHandler:(nullable ApxIndexCompletion)done;
- (void)deleteSearchableItemsWithIdentifiers:(NSArray<NSString *> *)identifiers completionHandler:(nullable ApxIndexCompletion)done;
- (void)deleteSearchableItemsWithDomainIdentifiers:(NSArray<NSString *> *)domains completionHandler:(nullable ApxIndexCompletion)done;
- (void)deleteAllSearchableItemsWithCompletionHandler:(nullable ApxIndexCompletion)done;
@end
NS_ASSUME_NONNULL_END
