// What a model says of itself, from its ModelDescription message.
#import <objc/runtime.h>
#import "ML_Private.h"

MLModelMetadataKey const MLModelDescriptionKey = @"MLModelDescriptionKey", MLModelVersionStringKey = @"MLModelVersionStringKey", MLModelAuthorKey = @"MLModelAuthorKey",
                         MLModelLicenseKey = @"MLModelLicenseKey", MLModelCreatorDefinedKey = @"MLModelCreatorDefinedKey";  // UNDOCUMENTED: the texts

static NSSet *plain(void) {
  return [NSSet setWithObjects:NSArray.class, NSDictionary.class, NSSet.class, NSNumber.class, NSString.class, NSValue.class, MLImageSize.class, MLImageSizeConstraint.class, MLImageConstraint.class,
                               MLMultiArrayShapeConstraint.class, MLMultiArrayConstraint.class, MLDictionaryConstraint.class, MLFeatureDescription.class, MLSequenceConstraint.class, MLNumericConstraint.class,
                               MLParameterKey.class, MLParameterDescription.class, nil];
}
// Sets what came out of an archive, unless it is not of the class that the variable has.
static BOOL set(id o, NSString *key, id v) {
  Ivar i = class_getInstanceVariable([o class], [@"_" stringByAppendingString:key].UTF8String);
  const char *type = i ? ivar_getTypeEncoding(i) : "";
  NSString *name = *type == '@' && type[1] == '"' ? [[NSString alloc] initWithBytes:type + 2 length:strcspn(type + 2, "\"<") encoding:NSUTF8StringEncoding] : nil;
  if (*type == '@' ? name.length && ![v isKindOfClass:NSClassFromString(name)] : [v isKindOfClass:NSNumber.class] == (*type == '{') || ![v isKindOfClass:NSValue.class]) return NO;
  [o setValue:v forKey:[@"_" stringByAppendingString:key]];
  return YES;
}
// Coding by key-value coding: all of these classes are plain values.
#define CODING(...)                                                                         \
  +(BOOL)supportsSecureCoding { return YES; }                                               \
  -(instancetype)initWithCoder : (NSCoder *)c {                                             \
    if ((self = [super init]))                                                              \
      for (NSString *k in @[ __VA_ARGS__ ]) {                                               \
        id v = [c decodeObjectOfClasses:plain() forKey:k];                                  \
        if (v && !set(self, k, v)) return nil;                                              \
      }                                                                                     \
    return self;                                                                            \
  }                                                                                         \
  -(void)encodeWithCoder : (NSCoder *)c {                                                   \
    for (NSString *k in @[ __VA_ARGS__ ]) [c encodeObject:[self valueForKey:k] forKey:k];   \
  }

static NSRange range(ApxPB m) {  // of a SizeRange: a negative upper bound is none
  int64_t low = MAX(ApxPBInt(m, 1, 0), 0), high = ApxPBInt(m, 2, 0);
  return NSMakeRange((NSUInteger)low, high < 0 ? (NSUInteger)(NSIntegerMax - low) : (NSUInteger)MAX(high - low, 0) + 1);
}
static BOOL within(NSRange r, NSInteger v) { return v >= 0 && NSLocationInRange((NSUInteger)v, r); }

@implementation MLImageSize
CODING(@"pixelsWide", @"pixelsHigh")
- (instancetype)initApx:(NSInteger)w high:(NSInteger)h {
  if ((self = [super init])) _pixelsWide = w, _pixelsHigh = h;
  return self;
}
@end
@implementation MLImageSizeConstraint
CODING(@"type", @"pixelsWideRange", @"pixelsHighRange", @"enumeratedImageSizes")
- (instancetype)initApx:(ApxPB)m wide:(NSInteger)w high:(NSInteger)h {
  if (!(self = [super init])) return nil;
  ApxPB sub;
  NSMutableArray *sizes = [NSMutableArray array];
  _pixelsWideRange = NSMakeRange((NSUInteger)w, 1), _pixelsHighRange = NSMakeRange((NSUInteger)h, 1);
  if (ApxPBHas(m, 31, &sub)) {
    _type = MLImageSizeConstraintTypeRange;
    _pixelsWideRange = range(ApxPBSub(sub, 1)), _pixelsHighRange = range(ApxPBSub(sub, 2));
  } else if (ApxPBHas(m, 21, &sub)) {
    _type = MLImageSizeConstraintTypeEnumerated;
    for (ApxPBField f; ApxPBNext(&sub, &f);) if (f.field == 1) [sizes addObject:[[MLImageSize alloc] initApx:ApxPBInt(f.bytes, 1, 0) high:ApxPBInt(f.bytes, 2, 0)]];
  }
  _enumeratedImageSizes = sizes;
  return self;
}
- (BOOL)_apxTakes:(NSInteger)w high:(NSInteger)h wide:(NSInteger)usual high:(NSInteger)usualHigh {
  if (w == usual && h == usualHigh) return YES;
  if (_type == MLImageSizeConstraintTypeRange) return within(_pixelsWideRange, w) && within(_pixelsHighRange, h);
  for (MLImageSize *s in _enumeratedImageSizes) if (s.pixelsWide == w && s.pixelsHigh == h) return YES;
  return NO;
}
@end
@implementation MLImageConstraint
CODING(@"pixelsWide", @"pixelsHigh", @"pixelFormatType", @"sizeConstraint")
- (instancetype)initApx:(ApxPB)m {
  if (!(self = [super init])) return nil;
  _pixelsWide = MAX(ApxPBInt(m, 1, 0), 0), _pixelsHigh = MAX(ApxPBInt(m, 2, 0), 0);
  _space = ApxPBInt(m, 3, 0);
  _pixelFormatType = _space == 10 ? kCVPixelFormatType_OneComponent8 : _space == 40 ? kCVPixelFormatType_OneComponent16Half : kCVPixelFormatType_32BGRA;
  _sizeConstraint = [[MLImageSizeConstraint alloc] initApx:m wide:_pixelsWide high:_pixelsHigh];
  return self;
}
@end
@implementation MLMultiArrayShapeConstraint
CODING(@"type", @"sizeRangeForDimension", @"enumeratedShapes")
- (instancetype)initApx:(ApxPB)m shape:(NSArray<NSNumber *> *)shape {
  if (!(self = [super init])) return nil;
  ApxPB sub;
  NSMutableArray *all = [NSMutableArray array];
  if (ApxPBHas(m, 31, &sub)) {
    _type = MLMultiArrayShapeConstraintTypeRange;
    for (ApxPBField f; ApxPBNext(&sub, &f);) if (f.field == 1) [all addObject:[NSValue valueWithRange:range(f.bytes)]];
    _enumeratedShapes = @[];
    _sizeRangeForDimension = all;
    return self;
  }
  if (ApxPBHas(m, 21, &sub)) {
    _type = MLMultiArrayShapeConstraintTypeEnumerated;
    for (ApxPBField f; ApxPBNext(&sub, &f);) if (f.field == 1) [all addObject:ApxPBNumbers(f.bytes, 1)];
  }
  _enumeratedShapes = all;
  NSMutableArray *ranges = [NSMutableArray array];
  for (NSNumber *d in shape) [ranges addObject:[NSValue valueWithRange:NSMakeRange(d.unsignedIntegerValue, 1)]];
  _sizeRangeForDimension = ranges;
  return self;
}
- (BOOL)_apxTakes:(NSArray<NSNumber *> *)shape usual:(NSArray<NSNumber *> *)usual {
  if (!usual.count && _type == MLMultiArrayShapeConstraintTypeUnspecified) return YES;
  if ([shape isEqual:usual] || [_enumeratedShapes containsObject:shape]) return YES;
  if (_type != MLMultiArrayShapeConstraintTypeRange || shape.count != _sizeRangeForDimension.count) return NO;
  for (NSUInteger i = 0; i < shape.count; i++) if (!within(_sizeRangeForDimension[i].rangeValue, shape[i].integerValue)) return NO;
  return YES;
}
@end
@implementation MLMultiArrayConstraint
CODING(@"shape", @"dataType", @"shapeConstraint")
- (instancetype)initApx:(ApxPB)m {
  if (!(self = [super init])) return nil;
  _shape = ApxPBNumbers(m, 1);
  _dataType = ApxPBInt(m, 2, MLMultiArrayDataTypeDouble);
  if (!ApxMLSize(_dataType)) _dataType = MLMultiArrayDataTypeDouble;
  _shapeConstraint = [[MLMultiArrayShapeConstraint alloc] initApx:m shape:_shape];
  return self;
}
@end
@implementation MLDictionaryConstraint
CODING(@"keyType")
- (instancetype)initApx:(ApxPB)m {
  if ((self = [super init])) _keyType = ApxPBHas(m, 1, NULL) ? MLFeatureTypeInt64 : MLFeatureTypeString;
  return self;
}
@end
@implementation MLSequenceConstraint
CODING(@"valueDescription", @"countRange")
- (id)copyWithZone:(NSZone *)z { return self; }
- (instancetype)initApx:(ApxPB)m {
  if (!(self = [super init])) return nil;
  _valueDescription = [[MLFeatureDescription alloc] initApx:@"" kind:ApxPBHas(m, 1, NULL) ? MLFeatureTypeInt64 : MLFeatureTypeString];
  ApxPB sub;
  _countRange = ApxPBHas(m, 101, &sub) ? range(sub) : NSMakeRange(0, NSIntegerMax);
  return self;
}
@end
@implementation MLNumericConstraint
CODING(@"minNumber", @"maxNumber", @"enumeratedNumbers")
- (instancetype)initApx:(ApxPB)m {  // of an Int64Parameter
  if (!(self = [super init])) return nil;
  ApxPB sub;
  _minNumber = @0, _maxNumber = @(INT64_MAX);
  if (ApxPBHas(m, 10, &sub)) _minNumber = @(ApxPBInt(sub, 1, 0)), _maxNumber = @(ApxPBInt(sub, 2, 0));
  if (ApxPBHas(m, 11, &sub)) {
    _enumeratedNumbers = [NSSet setWithArray:ApxPBNumbers(sub, 1)];
    _minNumber = [_enumeratedNumbers valueForKeyPath:@"@min.self"] ?: @0, _maxNumber = [_enumeratedNumbers valueForKeyPath:@"@max.self"] ?: @0;
  }
  return self;
}
@end

@implementation MLFeatureDescription
CODING(@"name", @"type", @"optional", @"multiArrayConstraint", @"imageConstraint", @"dictionaryConstraint", @"sequenceConstraint")
- (id)copyWithZone:(NSZone *)z { return self; }
- (instancetype)initApx:(NSString *)name kind:(MLFeatureType)type {
  if ((self = [super init])) _name = name, _type = type;
  return self;
}
- (instancetype)initApxMessage:(ApxPB)m {
  if (!(self = [self initApx:ApxPBText(m, 1) ?: @"" kind:MLFeatureTypeInvalid])) return nil;
  ApxPB type = ApxPBSub(m, 3), sub;
  _optional = ApxPBInt(type, 1000, 0) != 0;
  static const MLFeatureType kinds[] = {0, MLFeatureTypeInt64, MLFeatureTypeDouble, MLFeatureTypeString, MLFeatureTypeImage, MLFeatureTypeMultiArray, MLFeatureTypeDictionary, MLFeatureTypeSequence};
  for (uint32_t i = 1; i <= 7; i++) {
    if (!ApxPBHas(type, i, &sub)) continue;
    _type = kinds[i];
    if (i == 4) _imageConstraint = [[MLImageConstraint alloc] initApx:sub];
    if (i == 5) _multiArrayConstraint = [[MLMultiArrayConstraint alloc] initApx:sub];
    if (i == 6) _dictionaryConstraint = [[MLDictionaryConstraint alloc] initApx:sub];
    if (i == 7) _sequenceConstraint = [[MLSequenceConstraint alloc] initApx:sub];
  }
  return self;
}
- (NSString *)_apxWrong:(MLFeatureValue *)v {
  if (v.type != _type) return [NSString stringWithFormat:@"%@ is of another type than the model wants", _name];
  if (v.undefined) return _optional ? nil : [_name stringByAppendingString:@" has no value"];
  if (_type == MLFeatureTypeImage) {
    CVPixelBufferRef b = v.imageBufferValue;
    NSInteger w = (NSInteger)CVPixelBufferGetWidth(b), h = (NSInteger)CVPixelBufferGetHeight(b);
    if (![_imageConstraint.sizeConstraint _apxTakes:w high:h wide:_imageConstraint.pixelsWide high:_imageConstraint.pixelsHigh])
      return [NSString stringWithFormat:@"The image %@ is %ld × %ld and the model wants %ld × %ld", _name, (long)w, (long)h, (long)_imageConstraint.pixelsWide, (long)_imageConstraint.pixelsHigh];
  }
  if (_type == MLFeatureTypeMultiArray && ![_multiArrayConstraint.shapeConstraint _apxTakes:v.multiArrayValue.shape usual:_multiArrayConstraint.shape])
    return [NSString stringWithFormat:@"The array %@ is of the shape %@ and the model wants %@", _name, [v.multiArrayValue.shape componentsJoinedByString:@" × "], [_multiArrayConstraint.shape componentsJoinedByString:@" × "]];
  if (_type == MLFeatureTypeDictionary) {
    BOOL texts = _dictionaryConstraint.keyType == MLFeatureTypeString;
    for (id k in v.dictionaryValue) if ([k isKindOfClass:NSString.class] != texts) return [NSString stringWithFormat:@"The keys of %@ are to be %@", _name, texts ? @"texts" : @"numbers"];
  }
  if (_type == MLFeatureTypeSequence) {
    MLSequence *s = v.sequenceValue;
    if (s.type != _sequenceConstraint.valueDescription.type || !NSLocationInRange(MAX(s.stringValues.count, s.int64Values.count), _sequenceConstraint.countRange))
      return [NSString stringWithFormat:@"The sequence %@ is of another kind or length than the model wants", _name];
  }
  return nil;
}
- (BOOL)isAllowedValue:(MLFeatureValue *)v {
  if ([self _apxWrong:v]) return NO;
  if (v.undefined) return YES;
  return (_type != MLFeatureTypeMultiArray || v.multiArrayValue.dataType == _multiArrayConstraint.dataType) &&
         (_type != MLFeatureTypeImage || CVPixelBufferGetPixelFormatType(v.imageBufferValue) == _imageConstraint.pixelFormatType);
}
- (NSString *)description { return [NSString stringWithFormat:@"%@ : %ld%@", _name, (long)_type, _optional ? @" (optional)" : @""]; }
@end

@implementation MLKey {
@protected
  NSString *_name, *_scope;
}
@synthesize name = _name, scope = _scope;
CODING(@"name", @"scope")
- (instancetype)initApx:(NSString *)name scope:(NSString *)scope {
  if ((self = [super init])) _name = name, _scope = [scope copy];
  return self;
}
- (id)copyWithZone:(NSZone *)z { return self; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:MLKey.class] && [((MLKey *)o)->_name isEqual:_name] && (((MLKey *)o)->_scope == _scope || [((MLKey *)o)->_scope isEqual:_scope]); }
- (NSUInteger)hash { return _name.hash ^ _scope.hash; }
- (NSString *)description { return _scope ? [NSString stringWithFormat:@"%@.%@", _scope, _name] : _name; }
@end
@implementation MLParameterKey
#define KEY(name) + (MLParameterKey *)name { return [[MLParameterKey alloc] initApx:@#name scope:nil]; }
KEY(learningRate) KEY(momentum) KEY(miniBatchSize) KEY(beta1) KEY(beta2) KEY(eps) KEY(epochs) KEY(shuffle) KEY(seed) KEY(numberOfNeighbors) KEY(linkedModelFileName) KEY(linkedModelSearchPath) KEY(weights) KEY(biases)
- (MLParameterKey *)scopedTo:(NSString *)scope { return [[MLParameterKey alloc] initApx:self.name scope:scope]; }
@end
@implementation MLParameterDescription
CODING(@"key", @"defaultValue", @"numericConstraint")
- (instancetype)initApx:(MLParameterKey *)key message:(ApxPB)m {
  if ((self = [super init])) _key = key, _defaultValue = @(ApxPBInt(m, 1, 0)), _numericConstraint = [[MLNumericConstraint alloc] initApx:m];
  return self;
}
@end

@implementation MLModelDescription
@synthesize _apxInputs = _inputs, _apxOutputs = _outputs;
CODING(@"inputDescriptionsByName", @"outputDescriptionsByName", @"trainingInputDescriptionsByName", @"predictedFeatureName", @"predictedProbabilitiesName", @"metadata", @"classLabels", @"isUpdatable")
static NSArray *features(ApxPB m, uint32_t field) {
  NSMutableArray *all = [NSMutableArray array];
  for (ApxPBField f; ApxPBNext(&m, &f);) if (f.field == field && f.wire == 2) [all addObject:[[MLFeatureDescription alloc] initApxMessage:f.bytes]];
  return all;
}
static NSDictionary *named(NSArray<MLFeatureDescription *> *all) { return [NSDictionary dictionaryWithObjects:all forKeys:[all valueForKey:@"name"]]; }
- (instancetype)initApxMessage:(ApxPB)m {
  if (!(self = [super init])) return nil;
  _inputs = features(m, 1), _outputs = features(m, 10);
  _inputDescriptionsByName = named(_inputs), _outputDescriptionsByName = named(_outputs), _trainingInputDescriptionsByName = named(features(m, 50));
  _predictedFeatureName = ApxPBText(m, 11), _predictedProbabilitiesName = ApxPBText(m, 12);
  if (!_predictedFeatureName.length) _predictedFeatureName = nil;
  if (!_predictedProbabilitiesName.length) _predictedProbabilitiesName = nil;
  ApxPB meta = ApxPBSub(m, 100);
  NSMutableDictionary *own = [NSMutableDictionary dictionary];
  for (ApxPB all = meta, *at = &all; at; at = NULL)
    for (ApxPBField f; ApxPBNext(at, &f);) if (f.field == 100) own[ApxPBText(f.bytes, 1) ?: @""] = ApxPBText(f.bytes, 2) ?: @"";
  _metadata = @{MLModelDescriptionKey : ApxPBText(meta, 1) ?: @"", MLModelVersionStringKey : ApxPBText(meta, 2) ?: @"", MLModelAuthorKey : ApxPBText(meta, 3) ?: @"",
                MLModelLicenseKey : ApxPBText(meta, 4) ?: @"", MLModelCreatorDefinedKey : own};
  _parameterDescriptionsByKey = @{};
  return self;
}
- (void)_apxLabels:(NSArray *)labels updatable:(BOOL)updatable { _classLabels = [labels copy], _isUpdatable = updatable; }
- (void)_apxParameter:(MLParameterKey *)key message:(ApxPB)m { _parameterDescriptionsByKey = @{key : [[MLParameterDescription alloc] initApx:key message:m]}; }
- (NSString *)description { return [NSString stringWithFormat:@"inputs: %@ outputs: %@ predictedFeatureName: %@", _inputs, _outputs, _predictedFeatureName]; }
@end
