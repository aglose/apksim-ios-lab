#ifndef APX_NSDATAASSET_H
#define APX_NSDATAASSET_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
typedef NSString *NSDataAssetName NS_TYPED_EXTENSIBLE_ENUM;
@interface NSDataAsset : NSObject <NSCopying>
- (instancetype)initWithName:(NSDataAssetName)name;
- (instancetype)initWithName:(NSDataAssetName)name bundle:(NSBundle *)bundle;
@property(nonatomic, readonly, copy) NSDataAssetName name;
@property(nonatomic, readonly, copy) NSData *data;
@property(nonatomic, readonly, copy) NSString *typeIdentifier;
@end
#endif
