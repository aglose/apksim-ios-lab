#ifndef APX_NSURL_H
#define APX_NSURL_H
#include <Foundation/NSCharacterSet.h>
#include <Foundation/NSDictionary.h>
#include <Foundation/NSString.h>
@class NSNumber, NSError, NSData;
NS_ASSUME_NONNULL_BEGIN
typedef NSString *NSURLResourceKey;
FOUNDATION_EXPORT NSString *const NSURLFileScheme;
FOUNDATION_EXPORT NSURLResourceKey const NSURLNameKey, NSURLLocalizedNameKey, NSURLIsRegularFileKey, NSURLIsDirectoryKey,
    NSURLIsSymbolicLinkKey, NSURLIsPackageKey, NSURLIsHiddenKey, NSURLIsReadableKey, NSURLIsWritableKey,
    NSURLCreationDateKey, NSURLContentModificationDateKey, NSURLFileSizeKey, NSURLPathKey, NSURLParentDirectoryURLKey,
    NSURLIsExcludedFromBackupKey, NSURLTotalFileAllocatedSizeKey, NSURLFileAllocatedSizeKey, NSURLTypeIdentifierKey,
    NSURLVolumeAvailableCapacityKey, NSURLVolumeAvailableCapacityForImportantUsageKey, NSURLVolumeTotalCapacityKey,
    NSURLIsExecutableKey, NSURLContentAccessDateKey, NSURLAttributeModificationDateKey, NSURLIsVolumeKey,
    NSURLFileResourceTypeKey, NSURLContentTypeKey;
FOUNDATION_EXPORT NSString *const NSURLFileResourceTypeRegular, *const NSURLFileResourceTypeDirectory,
    *const NSURLFileResourceTypeSymbolicLink, *const NSURLFileResourceTypeUnknown;
typedef NS_OPTIONS(NSUInteger, NSURLBookmarkCreationOptions) {
  NSURLBookmarkCreationMinimalBookmark = 1UL << 9,
  NSURLBookmarkCreationSuitableForBookmarkFile = 1UL << 10,
};
typedef NS_OPTIONS(NSUInteger, NSURLBookmarkResolutionOptions) {
  NSURLBookmarkResolutionWithoutUI = 1UL << 8,
  NSURLBookmarkResolutionWithoutMounting = 1UL << 9,
};
@interface NSURL : NSObject <NSSecureCoding, NSCopying>
- (instancetype)initFileURLWithPath:(NSString *)path
                        isDirectory:(BOOL)isDir
                      relativeToURL:(nullable NSURL *)baseURL;
- (instancetype)initFileURLWithPath:(NSString *)path relativeToURL:(nullable NSURL *)baseURL;
- (instancetype)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir;
- (instancetype)initFileURLWithPath:(NSString *)path;
- (instancetype)initFileURLWithFileSystemRepresentation:(const char *)path
                                            isDirectory:(BOOL)isDir
                                          relativeToURL:(nullable NSURL *)baseURL;
+ (NSURL *)fileURLWithFileSystemRepresentation:(const char *)path
                                   isDirectory:(BOOL)isDir
                                 relativeToURL:(nullable NSURL *)baseURL;
+ (NSURL *)fileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir relativeToURL:(nullable NSURL *)baseURL;
+ (NSURL *)fileURLWithPath:(NSString *)path relativeToURL:(nullable NSURL *)baseURL;
+ (NSURL *)fileURLWithPath:(NSString *)path isDirectory:(BOOL)isDir;
+ (NSURL *)fileURLWithPath:(NSString *)path;
+ (NSURL *)fileURLWithPathComponents:(NSArray<NSString *> *)components;
- (nullable instancetype)initWithString:(NSString *)URLString;
- (nullable instancetype)initWithString:(NSString *)URLString relativeToURL:(nullable NSURL *)baseURL;
- (nullable instancetype)initWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters;
+ (nullable instancetype)URLWithString:(NSString *)URLString;
+ (nullable instancetype)URLWithString:(NSString *)URLString relativeToURL:(nullable NSURL *)baseURL;
+ (nullable instancetype)URLWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters;
@property(readonly, copy) NSString *absoluteString;
@property(readonly, copy) NSString *relativeString;
@property(nullable, readonly, copy) NSURL *baseURL;
@property(nullable, readonly, copy) NSURL *absoluteURL;
@property(nullable, readonly, copy) NSString *scheme;
@property(nullable, readonly, copy) NSString *resourceSpecifier;
@property(nullable, readonly, copy) NSString *host;
@property(nullable, readonly, copy) NSNumber *port;
@property(nullable, readonly, copy) NSString *user;
@property(nullable, readonly, copy) NSString *password;
@property(nullable, readonly, copy) NSString *path;
@property(nullable, readonly, copy) NSString *fragment;
@property(nullable, readonly, copy) NSString *parameterString;
@property(nullable, readonly, copy) NSString *query;
@property(nullable, readonly, copy) NSString *relativePath;
@property(readonly) BOOL hasDirectoryPath;
@property(readonly) const char *fileSystemRepresentation NS_RETURNS_INNER_POINTER;
- (BOOL)getFileSystemRepresentation:(char *)buffer maxLength:(NSUInteger)maxBufferLength;
@property(readonly, copy) NSData *dataRepresentation;
@property(readonly, getter=isFileURL) BOOL fileURL;
@property(nullable, readonly, copy) NSURL *standardizedURL;
@property(nullable, readonly, copy) NSURL *filePathURL;
- (BOOL)checkResourceIsReachableAndReturnError:(NSError **)error;
- (nullable NSURL *)fileReferenceURL;
- (BOOL)getResourceValue:(out id _Nullable *_Nonnull)value forKey:(NSURLResourceKey)key error:(out NSError **)error;
- (nullable NSDictionary<NSURLResourceKey, id> *)resourceValuesForKeys:(NSArray<NSURLResourceKey> *)keys
                                                                 error:(NSError **)error;
- (BOOL)setResourceValue:(nullable id)value forKey:(NSURLResourceKey)key error:(NSError **)error;
- (BOOL)setResourceValues:(NSDictionary<NSURLResourceKey, id> *)keyedValues error:(NSError **)error;
- (void)removeCachedResourceValueForKey:(NSURLResourceKey)key;
- (void)removeAllCachedResourceValues;
- (nullable NSData *)bookmarkDataWithOptions:(NSURLBookmarkCreationOptions)options
              includingResourceValuesForKeys:(nullable NSArray<NSURLResourceKey> *)keys
                               relativeToURL:(nullable NSURL *)relativeURL
                                       error:(NSError **)error;
- (nullable instancetype)initByResolvingBookmarkData:(NSData *)bookmarkData
                                             options:(NSURLBookmarkResolutionOptions)options
                                       relativeToURL:(nullable NSURL *)relativeURL
                                 bookmarkDataIsStale:(BOOL *_Nullable)isStale
                                               error:(NSError **)error;
+ (nullable instancetype)URLByResolvingBookmarkData:(NSData *)bookmarkData
                                            options:(NSURLBookmarkResolutionOptions)options
                                      relativeToURL:(nullable NSURL *)relativeURL
                                bookmarkDataIsStale:(BOOL *_Nullable)isStale
                                              error:(NSError **)error;
- (BOOL)startAccessingSecurityScopedResource;
- (void)stopAccessingSecurityScopedResource;
@end
@interface NSURL (NSURLPathUtilities)
@property(nullable, readonly, copy) NSArray<NSString *> *pathComponents;
@property(nullable, readonly, copy) NSString *lastPathComponent;
@property(nullable, readonly, copy) NSString *pathExtension;
- (nullable NSURL *)URLByAppendingPathComponent:(NSString *)pathComponent;
- (nullable NSURL *)URLByAppendingPathComponent:(NSString *)pathComponent isDirectory:(BOOL)isDirectory;
@property(nullable, readonly, copy) NSURL *URLByDeletingLastPathComponent;
- (nullable NSURL *)URLByAppendingPathExtension:(NSString *)pathExtension;
@property(nullable, readonly, copy) NSURL *URLByDeletingPathExtension;
@property(nullable, readonly, copy) NSURL *URLByStandardizingPath;
@property(nullable, readonly, copy) NSURL *URLByResolvingSymlinksInPath;
@end
@interface NSString (NSURLUtilities)
- (nullable NSString *)stringByAddingPercentEncodingWithAllowedCharacters:(NSCharacterSet *)allowedCharacters;
@property(nullable, readonly, copy) NSString *stringByRemovingPercentEncoding;
- (nullable NSString *)stringByAddingPercentEscapesUsingEncoding:(NSStringEncoding)enc;
- (nullable NSString *)stringByReplacingPercentEscapesUsingEncoding:(NSStringEncoding)enc;
@end
@interface NSURLQueryItem : NSObject <NSSecureCoding, NSCopying>
- (instancetype)initWithName:(NSString *)name value:(nullable NSString *)value NS_DESIGNATED_INITIALIZER;
+ (instancetype)queryItemWithName:(NSString *)name value:(nullable NSString *)value;
@property(readonly) NSString *name;
@property(nullable, readonly) NSString *value;
@end
@interface NSURLComponents : NSObject <NSCopying>
- (instancetype)init;
- (nullable instancetype)initWithURL:(NSURL *)url resolvingAgainstBaseURL:(BOOL)resolve;
+ (nullable instancetype)componentsWithURL:(NSURL *)url resolvingAgainstBaseURL:(BOOL)resolve;
- (nullable instancetype)initWithString:(NSString *)URLString;
+ (nullable instancetype)componentsWithString:(NSString *)URLString;
- (nullable instancetype)initWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters;
+ (nullable instancetype)componentsWithString:(NSString *)URLString encodingInvalidCharacters:(BOOL)encodingInvalidCharacters;
@property(nullable, readonly, copy) NSURL *URL;
- (nullable NSURL *)URLRelativeToURL:(nullable NSURL *)baseURL;
@property(nullable, readonly, copy) NSString *string;
@property(nullable, copy) NSString *scheme;
@property(nullable, copy) NSString *user, *password, *host;
@property(nullable, copy) NSNumber *port;
@property(nullable, copy) NSString *path, *query, *fragment;
@property(nullable, copy) NSString *percentEncodedUser, *percentEncodedPassword, *percentEncodedHost, *encodedHost,
    *percentEncodedPath, *percentEncodedQuery, *percentEncodedFragment;
@property(readonly) NSRange rangeOfScheme, rangeOfUser, rangeOfPassword, rangeOfHost, rangeOfPort, rangeOfPath,
    rangeOfQuery, rangeOfFragment;
@property(nullable, copy) NSArray<NSURLQueryItem *> *queryItems;
@property(nullable, copy) NSArray<NSURLQueryItem *> *percentEncodedQueryItems;
@end
NS_ASSUME_NONNULL_END
#endif
