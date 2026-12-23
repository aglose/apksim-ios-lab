#import <Foundation/NSItemProvider.h>
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include "apx.h"

NSString *const NSItemProviderErrorDomain = @"NSItemProviderErrorDomain";

@implementation NSItemProvider {
  id _object;
  NSString *_type;  // of an item given with its type
}
- (instancetype)initWithObject:(id)object { return [self initWithItem:object typeIdentifier:nil]; }
- (instancetype)initWithItem:(id)item typeIdentifier:(NSString *)type {
  if ((self = [super init])) {
    _object = item;
    _type = [type copy];
  }
  return self;
}
- (instancetype)initWithContentsOfURL:(NSURL *)url {
  if (!url) return nil;
  if ((self = [self initWithItem:url
                  typeIdentifier:([UTType typeWithFilenameExtension:url.pathExtension] ?: UTTypeData).identifier]))
    _suggestedName = url.lastPathComponent;
  return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
- (NSArray *)registeredTypeIdentifiers {
  if (_type) return @[ _type ];
  if ([_object isKindOfClass:[NSString class]]) return @[ @"public.utf8-plain-text" ];
  if ([_object isKindOfClass:[NSAttributedString class]]) return @[ @"public.utf8-plain-text" ];
  if ([_object isKindOfClass:[NSURL class]])
    return [_object isFileURL] ? @[ @"public.file-url", @"public.url" ] : @[ @"public.url" ];
  if ([_object isKindOfClass:[UIImage class]]) return @[ @"public.png", @"public.jpeg" ];
  if ([[_object class] respondsToSelector:@selector(writableTypeIdentifiersForItemProvider)])
    return [[_object class] writableTypeIdentifiersForItemProvider];
  return @[];
}
- (BOOL)hasItemConformingToTypeIdentifier:(NSString *)identifier {
  UTType *wanted = [UTType typeWithIdentifier:identifier];
  for (NSString *one in self.registeredTypeIdentifiers)
    if ([one isEqual:identifier] || (wanted && [[UTType typeWithIdentifier:one] conformsToType:wanted])) return YES;
  return NO;
}
// Strings, links and images; and any class that reads data of a type offered here.
- (NSString *)_apxTypeReadBy:(Class)type {
  if (![type respondsToSelector:@selector(readableTypeIdentifiersForItemProvider)]) return nil;
  for (NSString *one in [type readableTypeIdentifiersForItemProvider])
    if ([self hasItemConformingToTypeIdentifier:one]) return one;
  return nil;
}
- (BOOL)canLoadObjectOfClass:(Class)type {
  if ([_object isKindOfClass:type]) return YES;
  if (type == [UIImage class]) return [self hasItemConformingToTypeIdentifier:@"public.image"];
  if (type == [NSString class]) return [self hasItemConformingToTypeIdentifier:@"public.plain-text"];
  return [self _apxTypeReadBy:type] != nil;
}
static NSError *failure(NSInteger code, NSString *why) {
  return [NSError errorWithDomain:NSItemProviderErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : why}];
}
static NSProgress *finished(void) {
  NSProgress *p = [NSProgress progressWithTotalUnitCount:1];
  p.completedUnitCount = 1;
  return p;
}
- (NSProgress *)loadObjectOfClass:(Class)type completionHandler:(void (^)(__kindof id<NSItemProviderReading>, NSError *))completion {
  id object = _object;
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    if ([object isKindOfClass:type]) {
      completion(object, nil);
      return;
    }
    NSString *read = type == [UIImage class] || type == [NSString class] ? self.registeredTypeIdentifiers.firstObject
                                                                         : [self _apxTypeReadBy:type];
    NSData *data = read && [self canLoadObjectOfClass:type] ? [self _apxDataOf:read] : nil;
    NSError *error = nil;
    id made = !data                      ? nil
              : type == [UIImage class]  ? [UIImage imageWithData:data]
              : type == [NSString class] ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                                         : [type objectWithItemProviderData:data typeIdentifier:read error:&error];
    completion(made, made ? nil : error ?: failure(NSItemProviderItemUnavailableError, @"Cannot load an object of this class."));
  });
  return finished();
}
- (NSData *)_apxDataOf:(NSString *)type {
  if ([_object isKindOfClass:[NSData class]]) return _object;
  if ([_object isKindOfClass:[NSURL class]]) {
    BOOL link = !_type || [[UTType typeWithIdentifier:_type] conformsToType:UTTypeURL];  // or it names a file of _type
    return link || ![_object isFileURL] ? [[_object absoluteString] dataUsingEncoding:NSUTF8StringEncoding]
                                        : [NSData dataWithContentsOfURL:_object];
  }
  if ([_object isKindOfClass:[NSAttributedString class]])
    return [[_object string] dataUsingEncoding:NSUTF8StringEncoding];
  if ([_object isKindOfClass:[NSString class]]) return [_object dataUsingEncoding:NSUTF8StringEncoding];
  if ([_object isKindOfClass:[UIImage class]])
    return [type isEqual:@"public.jpeg"] ? UIImageJPEGRepresentation(_object, 0.9) : UIImagePNGRepresentation(_object);
  return nil;
}
- (NSProgress *)loadDataRepresentationForTypeIdentifier:(NSString *)type
                                      completionHandler:(void (^)(NSData *, NSError *))completion {
  void (^answer)(NSData *, NSError *) = ^(NSData *data, NSError *error) {
    completion(data, data ? nil : error ?: failure(NSItemProviderItemUnavailableError, @"Cannot load representation of this type."));
  };
  BOOL has = [self hasItemConformingToTypeIdentifier:type], ours = NO;
  for (Class c in @[ [NSData class], [NSURL class], [NSString class], [NSAttributedString class], [UIImage class] ])
    ours |= [_object isKindOfClass:c];
  if (has && !ours && [_object respondsToSelector:@selector(loadDataWithTypeIdentifier:forItemProviderCompletionHandler:)])
    return [_object loadDataWithTypeIdentifier:type forItemProviderCompletionHandler:answer];
  dispatch_async(dispatch_get_global_queue(0, 0), ^{ answer(has ? [self _apxDataOf:type] : nil, nil); });
  return finished();
}
- (void)loadItemForTypeIdentifier:(NSString *)type
                          options:(NSDictionary *)options
                completionHandler:(void (^)(id, NSError *))completion {
  if (!completion) return;
  id object = [self hasItemConformingToTypeIdentifier:type] ? _object : nil;
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    completion(object,
               object ? nil : failure(NSItemProviderItemUnavailableError, @"Cannot load representation of this type."));
  });
}
@end
