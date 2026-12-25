// Tracks that are alternatives to each other. What is chosen is remembered; nothing is heard, and subtitles are not drawn.
#import "AVPlayer_Private.h"

@implementation AVMediaSelectionOption {
 @package
  AVAssetTrack *_track;
}
- (instancetype)_initApxWithTrack:(AVAssetTrack *)track {
  if ((self = [super init])) _track = track;
  return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
- (BOOL)isEqual:(id)other { return [other isKindOfClass:AVMediaSelectionOption.class] && ((AVMediaSelectionOption *)other)->_track == _track; }
- (NSUInteger)hash { return _track.hash; }
- (AVMediaType)mediaType { return _track.mediaType; }
- (NSArray *)mediaSubTypes {
  CMFormatDescriptionRef d = (__bridge CMFormatDescriptionRef)_track.formatDescriptions.firstObject;
  return d ? @[ @(CMFormatDescriptionGetMediaSubType(d)) ] : @[];
}
- (BOOL)hasMediaCharacteristic:(AVMediaCharacteristic)c { return [_track hasMediaCharacteristic:c]; }
- (BOOL)isPlayable { return _track.isPlayable; }
// Files name languages by the three letters of ISO 639-2, locales by two. The others keep their three.
static NSString *shorter(NSString *code) {
  static const char pairs[][6] = {
    "araar", "bulbg", "catca", "cescs", "danda", "deude", "ellel", "engen", "estet", "fasfa", "finfi", "frafr", "hebhe", "hinhi", "hrvhr", "hunhu", "indid",
    "itait", "jpnja", "korko", "litlt", "lavlv", "msams", "nldnl", "norno", "nobnb", "polpl", "porpt", "ronro", "rusru", "slksk", "slvsl", "spaes", "srpsr",
    "swesv", "thath", "turtr", "ukruk", "vievi", "zhozh",
  };
  for (size_t i = 0; i < sizeof pairs / sizeof *pairs; i++) if (!strncmp(pairs[i], code.UTF8String ?: "", 3)) return @(pairs[i] + 3);
  return code;
}
- (NSString *)extendedLanguageTag { return _track.extendedLanguageTag ?: shorter(_track.languageCode); }
- (NSLocale *)locale { return self.extendedLanguageTag ? [NSLocale localeWithLocaleIdentifier:self.extendedLanguageTag] : nil; }
- (NSArray *)commonMetadata { return _track.commonMetadata; }
- (NSString *)displayName { return [self displayNameWithLocale:NSLocale.currentLocale]; }
- (NSString *)displayNameWithLocale:(NSLocale *)locale {  // UNDOCUMENTED: what one without a language is called
  NSString *tag = self.extendedLanguageTag;
  return (tag ? [locale localizedStringForLocaleIdentifier:tag] : nil) ?: @"Unknown language";
}
- (AVMediaSelectionOption *)associatedMediaSelectionOptionInMediaSelectionGroup:(AVMediaSelectionGroup *)group { return nil; }
@end

@implementation AVMediaSelectionGroup
- (instancetype)_initApxWithTracks:(NSArray<AVAssetTrack *> *)tracks empty:(BOOL)empty {
  if ((self = [super init])) {
    NSMutableArray *all = [NSMutableArray array];
    for (AVAssetTrack *t in tracks) {
      AVMediaSelectionOption *o = [[AVMediaSelectionOption alloc] _initApxWithTrack:t];
      [all addObject:o];
      if (!_defaultOption && t.isEnabled) _defaultOption = o;
    }
    _options = all;
    _allowsEmptySelection = empty;
    if (!empty && !_defaultOption) _defaultOption = all.firstObject;
  }
  return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
static NSArray *filter(NSArray *all, BOOL (^fits)(AVMediaSelectionOption *)) {
  return [all objectsAtIndexes:[all indexesOfObjectsPassingTest:^BOOL(id o, NSUInteger i, BOOL *stop) { return fits(o); }]];
}
static NSString *scriptOf(NSLocale *l) {  // nil: not known. Chinese is written in two ways, and the country says in which.
  if (l.scriptCode || ![shorter(l.languageCode) isEqual:@"zh"] || !l.countryCode) return l.scriptCode;
  return [@[ @"TW", @"HK", @"MO" ] containsObject:l.countryCode] ? @"Hant" : [@[ @"CN", @"SG" ] containsObject:l.countryCode] ? @"Hans" : nil;
}
static BOOL speaks(AVMediaSelectionOption *o, NSString *language) {
  NSLocale *own = o.locale, *wanted = [NSLocale localeWithLocaleIdentifier:language];
  if (!own.languageCode || !wanted.languageCode) return NO;
  NSString *script = scriptOf(own), *other = scriptOf(wanted);
  if (script && other && ![script isEqual:other]) return NO;
  return [shorter(own.languageCode) isEqual:shorter(wanted.languageCode)] && (!own.countryCode || !wanted.countryCode || [own.countryCode isEqual:wanted.countryCode]);
}
static int fit(AVMediaSelectionOption *o, NSString *language) {  // 0: exactly this one, 1: its country or its script, 2: the language
  NSLocale *own = o.locale, *wanted = [NSLocale localeWithLocaleIdentifier:language];
  if ([[language stringByReplacingOccurrencesOfString:@"_" withString:@"-"] caseInsensitiveCompare:o.extendedLanguageTag] == NSOrderedSame) return 0;
  return (own.countryCode && [own.countryCode isEqual:wanted.countryCode]) || (scriptOf(own) && [scriptOf(own) isEqual:scriptOf(wanted)]) ? 1 : 2;
}
+ (NSArray *)playableMediaSelectionOptionsFromArray:(NSArray *)all { return filter(all, ^(AVMediaSelectionOption *o) { return o.playable; }); }
+ (NSArray *)mediaSelectionOptionsFromArray:(NSArray *)all withLocale:(NSLocale *)locale {
  return filter(all, ^(AVMediaSelectionOption *o) { return speaks(o, locale.localeIdentifier); });
}
+ (NSArray *)mediaSelectionOptionsFromArray:(NSArray *)all filteredAndSortedAccordingToPreferredLanguages:(NSArray *)languages {
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *language in languages)
    for (int how = 0; how < 3; how++)
      for (AVMediaSelectionOption *o in all) if (speaks(o, language) && fit(o, language) == how && ![out containsObject:o]) [out addObject:o];
  return out;
}
static BOOL hasAll(AVMediaSelectionOption *o, NSArray *characteristics) {
  for (NSString *c in characteristics) if (![o hasMediaCharacteristic:c]) return NO;
  return YES;
}
static BOOL hasOne(AVMediaSelectionOption *o, NSArray *characteristics) {
  for (NSString *c in characteristics) if ([o hasMediaCharacteristic:c]) return YES;
  return NO;
}
+ (NSArray *)mediaSelectionOptionsFromArray:(NSArray *)all withMediaCharacteristics:(NSArray *)characteristics {
  return filter(all, ^(AVMediaSelectionOption *o) { return hasAll(o, characteristics); });
}
+ (NSArray *)mediaSelectionOptionsFromArray:(NSArray *)all withoutMediaCharacteristics:(NSArray *)characteristics {
  return filter(all, ^(AVMediaSelectionOption *o) { return (BOOL)!hasOne(o, characteristics); });
}
@end

@interface AVMediaSelection () {
 @package
  NSMutableDictionary<NSNumber *, id> *_chosen;  // by the group's tracks: an option, or NSNull
}
@end
@implementation AVMediaSelection
- (instancetype)_initApxWithAsset:(AVAsset *)asset {
  if ((self = [super init])) {
    _asset = asset;
    _chosen = [NSMutableDictionary dictionary];
  }
  return self;
}
- (id)_apxCopyAs:(Class)kind {
  AVMediaSelection *s = [[kind alloc] _initApxWithAsset:_asset];
  [s->_chosen setDictionary:_chosen];
  return s;
}
- (id)copyWithZone:(NSZone *)zone { return [self _apxCopyAs:AVMediaSelection.class]; }
- (id)mutableCopyWithZone:(NSZone *)zone { return [self _apxCopyAs:AVMutableMediaSelection.class]; }
static NSNumber *nameOf(AVMediaSelectionGroup *group) { return @(group.options.firstObject.hash); }
- (AVMediaSelectionOption *)selectedMediaOptionInMediaSelectionGroup:(AVMediaSelectionGroup *)group {
  id chosen = _chosen[nameOf(group)];
  return chosen ? (chosen == NSNull.null ? nil : chosen) : group.defaultOption;
}
- (BOOL)mediaSelectionCriteriaCanBeAppliedAutomaticallyToMediaSelectionGroup:(AVMediaSelectionGroup *)group { return !_chosen[nameOf(group)]; }
@end
@implementation AVMutableMediaSelection
- (void)selectMediaOption:(AVMediaSelectionOption *)option inMediaSelectionGroup:(AVMediaSelectionGroup *)group {
  if (option ? ![group.options containsObject:option] : !group.allowsEmptySelection) return;
  _chosen[nameOf(group)] = option ?: (id)NSNull.null;
}
- (void)_apxForgetGroup:(AVMediaSelectionGroup *)group { [_chosen removeObjectForKey:nameOf(group)]; }
@end

@implementation AVAsset (AVAssetMediaSelection)
// UNDOCUMENTED: which tracks make a group. Here: sounds that the file calls alternatives, when there are several, and all subtitles.
- (AVMediaSelectionGroup *)mediaSelectionGroupForMediaCharacteristic:(AVMediaCharacteristic)c {
  BOOL audible = [c isEqual:AVMediaCharacteristicAudible], legible = [c isEqual:AVMediaCharacteristicLegible];
  NSMutableArray *all = [NSMutableArray array];
  int number = 0;
  for (AVAssetTrack *t in audible || legible ? self.tracks : @[]) {
    if (![t hasMediaCharacteristic:c]) continue;
    if (audible && (!t._apxGroup || (number && t._apxGroup != number))) continue;
    number = t._apxGroup;
    [all addObject:t];
  }
  if (all.count < (audible ? 2 : 1)) return nil;
  if (legible) apx_gap("AVFoundation: subtitles (they can be chosen, but are not drawn)");
  return [[AVMediaSelectionGroup alloc] _initApxWithTracks:all empty:legible];
}
- (void)loadMediaSelectionGroupForMediaCharacteristic:(AVMediaCharacteristic)c completionHandler:(void (^)(AVMediaSelectionGroup *, NSError *))handler {
  [self _apxLoad:^{
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
      if (self->_state == AVKeyValueStatusLoaded) handler([self mediaSelectionGroupForMediaCharacteristic:c], nil);
      else handler(nil, self->_error);
    });
  }];
}
- (NSArray *)availableMediaCharacteristicsWithMediaSelectionOptions {
  NSMutableArray *all = [NSMutableArray array];
  for (AVMediaCharacteristic c in @[ AVMediaCharacteristicAudible, AVMediaCharacteristicLegible ])
    if ([self mediaSelectionGroupForMediaCharacteristic:c]) [all addObject:c];
  return all;
}
- (AVMediaSelection *)preferredMediaSelection { return [[AVMediaSelection alloc] _initApxWithAsset:self]; }
@end
