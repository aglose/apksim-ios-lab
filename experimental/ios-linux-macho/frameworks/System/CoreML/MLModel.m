#import "ML_Private.h"

static NSString *const kStored = @"apksim.mlmodel";  // in a compiled model's folder: the model as it came
enum { kMostNested = 8 };
static id fail(NSError **error, MLModelError code, NSString *what) {
  if (error) *error = ApxMLError(code, what);
  return nil;
}

// ---- Making ----
static ApxMLRun make(ApxPB m, MLModelDescription **description, NSDictionary *parameters, int depth, NSString **wrong);
static ApxMLRun pipeline(ApxPB m, MLModelDescription *d, NSDictionary *parameters, int depth, NSString **wrong) {
  NSMutableArray *runs = [NSMutableArray array], *all = [NSMutableArray array];
  NSArray *labels = nil;
  for (ApxPBField f; ApxPBNext(&m, &f);) {
    if (f.field != 1 || f.wire != 2) continue;
    MLModelDescription *each;
    ApxMLRun run = make(f.bytes, &each, parameters, depth + 1, wrong);
    if (!run) return nil;
    [runs addObject:run], [all addObject:each];
    if (each.classLabels) labels = each.classLabels;
  }
  if (!runs.count) *wrong = @"The pipeline is empty";
  if (!runs.count) return nil;
  [d _apxLabels:labels updatable:d.isUpdatable];
  return ^ApxMLFeatures *(ApxMLFeatures *in, NSString **why) {
    NSMutableDictionary *pool = [in mutableCopy];
    for (NSUInteger i = 0; i < runs.count; i++) {
      for (MLFeatureDescription *f in [all[i] _apxInputs])
        if (!pool[f.name] && !f.optional) {
          *why = [f.name stringByAppendingString:@" is made by no model of the pipeline"];
          return nil;
        }
      ApxMLFeatures *out = ((ApxMLRun)runs[i])(pool, why);
      if (!out) return nil;
      [pool addEntriesFromDictionary:out];
    }
    return pool;
  };
}
static ApxMLRun make(ApxPB m, MLModelDescription **description, NSDictionary *parameters, int depth, NSString **wrong) {
  ApxPB about, sub = {0};
  uint32_t kind = 0;
  *wrong = @"The file is not a model";
  if (depth > kMostNested || !ApxPBHas(m, 2, &about) || ApxPBInt(m, 1, 0) < 1) return nil;
  for (ApxPB all = m, *at = &all; at; at = NULL)
    for (ApxPBField f; ApxPBNext(at, &f);) if (f.field >= 200 && f.wire == 2) kind = f.field, sub = f.bytes;
  MLModelDescription *d = *description = [[MLModelDescription alloc] initApxMessage:about];
  [d _apxLabels:kind >= 400 && kind < 500 ? ApxMLLabels(sub) : nil updatable:ApxPBInt(m, 10, 0) != 0];
  if (kind == 404 && d.isUpdatable) [d _apxParameter:MLParameterKey.numberOfNeighbors message:ApxPBSub(sub, 3)];
  *wrong = nil;
  ApxMLRun run;
  if (kind == 200 || kind == 201) run = pipeline(ApxPBSub(sub, 1), d, parameters, depth, wrong);
  else if (kind == 202) run = pipeline(sub, d, parameters, depth, wrong);
  else if (kind == 303 || kind == 403 || kind == 500) run = ApxMLMakeNetwork(kind, sub, d, wrong);
  else run = ApxMLMakeSimple(kind, sub, d, parameters, wrong);
  if (!run && !*wrong) {
    if (kind) apx_gap([NSString stringWithFormat:@"CoreML: a model of kind %u does not run (502: a program; 610: non-maximum suppression; 2000 and up: Apple's own)", kind].UTF8String);
    *wrong = [NSString stringWithFormat:@"This Core ML does not run models of the kind %u", kind];
  }
  return run;
}

@implementation MLModelConfiguration
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
  if ((self = [super init])) _computeUnits = MLComputeUnitsAll;
  return self;
}
- (id)copyWithZone:(NSZone *)z {
  MLModelConfiguration *c = [[self.class allocWithZone:z] init];
  for (NSString *k in @[ @"modelDisplayName", @"computeUnits", @"allowLowPrecisionAccumulationOnGPU", @"preferredMetalDevice", @"parameters", @"functionName" ]) [c setValue:[self valueForKey:k] forKey:k];
  return c;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if (!(self = [self init])) return nil;
  _modelDisplayName = [c decodeObjectOfClass:NSString.class forKey:@"name"];
  _functionName = [c decodeObjectOfClass:NSString.class forKey:@"function"];
  _computeUnits = [c decodeIntegerForKey:@"units"];
  _allowLowPrecisionAccumulationOnGPU = [c decodeBoolForKey:@"low"];
  _parameters = [c decodeObjectOfClasses:[NSSet setWithObjects:NSDictionary.class, MLParameterKey.class, NSNumber.class, NSString.class, nil] forKey:@"parameters"];
  return self;
}
- (void)encodeWithCoder:(NSCoder *)c {
  [c encodeObject:_modelDisplayName forKey:@"name"];
  [c encodeObject:_functionName forKey:@"function"];
  [c encodeInteger:_computeUnits forKey:@"units"];
  [c encodeBool:_allowLowPrecisionAccumulationOnGPU forKey:@"low"];
  [c encodeObject:_parameters forKey:@"parameters"];
}
@end
@implementation MLPredictionOptions
- (instancetype)init {
  if ((self = [super init])) _outputBackings = @{};
  return self;
}
@end
@implementation MLCPUComputeDevice
@end
NSArray<id<MLComputeDeviceProtocol>> *MLAllComputeDevices(void) { return @[ [MLCPUComputeDevice new] ]; }

// ---- Models ----
@interface MLModelAsset () {
@public
  NSData *_data;
}
@end
@interface MLModel ()
- (instancetype)initApx:(NSData *)data configuration:(MLModelConfiguration *)configuration error:(NSError **)error;
@end
static NSData *compiled(NSURL *url, NSError **error) {
  NSData *d = url.isFileURL ? [NSData dataWithContentsOfURL:[url URLByAppendingPathComponent:kStored] options:NSDataReadingMappedIfSafe error:NULL] : nil;
  if (d) return d;
  BOOL folder = NO;
  if (![NSFileManager.defaultManager fileExistsAtPath:url.path isDirectory:&folder]) return fail(error, MLModelErrorIO, [NSString stringWithFormat:@"There is no model at %@", url.path]);
  if (!folder) return fail(error, MLModelErrorIO, @"A model has to be compiled before it is loaded: MLModel's compileModelAtURL:");
  apx_gap("CoreML: a model that Xcode compiled is of a layout that is not public: only one that the app compiles itself (compileModelAtURL:) loads");
  return fail(error, MLModelErrorIO, @"This compiled model is of a layout that is not known here");
}
@implementation MLModelAsset
+ (instancetype)_apx:(NSData *)d {
  MLModelAsset *a = d ? [self new] : nil;
  if (a) a->_data = d;
  return a;
}
+ (instancetype)modelAssetWithSpecificationData:(NSData *)d error:(NSError **)error { return [[MLModel alloc] initApx:d configuration:[MLModelConfiguration new] error:error] ? [self _apx:[d copy]] : nil; }
+ (instancetype)modelAssetWithURL:(NSURL *)url error:(NSError **)error { return [self _apx:compiled(url, error)]; }
@end

@implementation MLModel {
  ApxMLRun _run;
  NSData *_data;  // what the messages point into
}
+ (NSArray<id<MLComputeDeviceProtocol>> *)availableComputeDevices { return MLAllComputeDevices(); }
- (instancetype)initApx:(NSData *)data configuration:(MLModelConfiguration *)configuration error:(NSError **)error {
  if (!(self = [super init])) return nil;
  NSString *wrong;
  MLModelDescription *d;
  _data = data;
  _configuration = [configuration copy];
  _run = make((ApxPB){data.bytes, (const uint8_t *)data.bytes + data.length}, &d, configuration.parameters, 0, &wrong);
  _modelDescription = d;
  return _run ? self : fail(error, MLModelErrorGeneric, wrong ?: @"The file is not a model");
}
+ (instancetype)modelWithContentsOfURL:(NSURL *)url error:(NSError **)error { return [self modelWithContentsOfURL:url configuration:[MLModelConfiguration new] error:error]; }
+ (instancetype)modelWithContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)configuration error:(NSError **)error {
  NSData *d = compiled(url, error);
  return d ? [[self alloc] initApx:d configuration:configuration error:error] : nil;
}
static void later(void (^work)(void)) { dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), work); }
+ (void)loadContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)c completionHandler:(void (^)(MLModel *, NSError *))handler {
  later(^{
    NSError *e;
    MLModel *m = [self modelWithContentsOfURL:url configuration:c error:&e];
    handler(m, m ? nil : e);
  });
}
+ (void)loadModelAsset:(MLModelAsset *)asset configuration:(MLModelConfiguration *)c completionHandler:(void (^)(MLModel *, NSError *))handler {
  later(^{
    NSError *e;
    MLModel *m = [[self alloc] initApx:asset->_data configuration:c error:&e];
    handler(m, m ? nil : e);
  });
}
+ (NSURL *)compileModelAtURL:(NSURL *)url error:(NSError **)error {
  NSError *io;
  if ([url.pathExtension.lowercaseString isEqual:@"mlpackage"]) {
    apx_gap("CoreML: a model package holds a program, which does not run");
    return fail(error, MLModelErrorIO, @"This Core ML does not compile model packages");
  }
  NSData *d = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:&io];
  if (!d) return fail(error, MLModelErrorIO, io.localizedDescription ?: @"The model cannot be read");
  if (![[MLModel alloc] initApx:d configuration:[MLModelConfiguration new] error:error]) return nil;
  NSURL *folder = [[[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:NSUUID.UUID.UUIDString]
      URLByAppendingPathComponent:[url.lastPathComponent.stringByDeletingPathExtension stringByAppendingPathExtension:@"mlmodelc"] isDirectory:YES];
  if (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&io] || ![d writeToURL:[folder URLByAppendingPathComponent:kStored] options:0 error:&io])
    return fail(error, MLModelErrorIO, io.localizedDescription ?: @"The model cannot be written");
  return folder;
}
+ (void)compileModelAtURL:(NSURL *)url completionHandler:(void (^)(NSURL *, NSError *))handler {
  later(^{
    NSError *e;
    NSURL *u = [self compileModelAtURL:url error:&e];
    handler(u, u ? nil : e);
  });
}

// ---- Predictions ----
- (id<MLFeatureProvider>)predictionFromFeatures:(id<MLFeatureProvider>)input error:(NSError **)error { return [self predictionFromFeatures:input options:[MLPredictionOptions new] error:error]; }
- (id<MLFeatureProvider>)predictionFromFeatures:(id<MLFeatureProvider>)input options:(MLPredictionOptions *)options error:(NSError **)error {
  NSMutableDictionary *in = [NSMutableDictionary dictionary], *out = [NSMutableDictionary dictionary];
  for (MLFeatureDescription *f in _modelDescription._apxInputs) {
    MLFeatureValue *v = [input featureValueForName:f.name];
    if (v.type == MLFeatureTypeInt64 && f.type == MLFeatureTypeDouble && !v.undefined) v = [MLFeatureValue featureValueWithDouble:(double)v.int64Value];
    if (!v && f.optional) continue;
    NSString *wrong = v ? [f _apxWrong:v] : [NSString stringWithFormat:@"The feature %@ is missing", f.name];
    if (wrong) return fail(error, MLModelErrorFeatureType, wrong);
    in[f.name] = v;
  }
  NSString *wrong;
  ApxMLFeatures *made = _run(in, &wrong);
  if (!made) return fail(error, MLModelErrorGeneric, wrong ?: @"The model does not run");
  for (MLFeatureDescription *f in _modelDescription._apxOutputs) {
    MLFeatureValue *v = made[f.name];
    if (!v) return fail(error, MLModelErrorGeneric, [NSString stringWithFormat:@"The model does not make its output %@", f.name]);
    id own = options.outputBackings[f.name];
    if ([own isKindOfClass:MLMultiArray.class] && [[own shape] isEqual:v.multiArrayValue.shape]) {
      [v.multiArrayValue transferToMultiArray:own];
      v = [MLFeatureValue featureValueWithMultiArray:own];
    }
    out[f.name] = v;
  }
  return [[MLDictionaryFeatureProvider alloc] initWithDictionary:out error:error];
}
- (void)predictionFromFeatures:(id<MLFeatureProvider>)input completionHandler:(void (^)(id<MLFeatureProvider>, NSError *))handler {
  [self predictionFromFeatures:input options:[MLPredictionOptions new] completionHandler:handler];
}
- (void)predictionFromFeatures:(id<MLFeatureProvider>)input options:(MLPredictionOptions *)options completionHandler:(void (^)(id<MLFeatureProvider>, NSError *))handler {
  later(^{
    NSError *e;
    id<MLFeatureProvider> out = [self predictionFromFeatures:input options:options error:&e];
    handler(out, out ? nil : e);
  });
}
- (id<MLBatchProvider>)predictionsFromBatch:(id<MLBatchProvider>)batch error:(NSError **)error { return [self predictionsFromBatch:batch options:[MLPredictionOptions new] error:error]; }
- (id<MLBatchProvider>)predictionsFromBatch:(id<MLBatchProvider>)batch options:(MLPredictionOptions *)options error:(NSError **)error {
  NSMutableArray *all = [NSMutableArray array];
  for (NSInteger i = 0; i < batch.count; i++) {
    id<MLFeatureProvider> out = [self predictionFromFeatures:[batch featuresAtIndex:i] options:options error:error];
    if (!out) return nil;
    [all addObject:out];
  }
  return [[MLArrayBatchProvider alloc] initWithFeatureProviderArray:all];
}
- (id)parameterValueForKey:(MLParameterKey *)key error:(NSError **)error {
  id v = _configuration.parameters[key] ?: [_modelDescription.parameterDescriptionsByKey[key] defaultValue];
  return v ?: fail(error, MLModelErrorParameters, [NSString stringWithFormat:@"The model has no parameter %@", key]);
}
@end
