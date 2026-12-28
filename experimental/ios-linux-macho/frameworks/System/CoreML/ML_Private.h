// Core ML on the processor alone. A model is the published format (https://apple.github.io/coremltools/mlmodel/), a message of Protocol Buffers; "compiled"
// it is a folder that holds the same bytes. The layout that Apple's compiler writes is not public, so a .mlmodelc of Xcode's does not load.
#ifndef APX_ML_PRIVATE_H
#define APX_ML_PRIVATE_H
#import <CoreML/CoreML.h>
#import "apx.h"

NSError *ApxMLError(MLModelError code, NSString *what);

// ---- Protocol Buffers (https://protobuf.dev/programming-guides/encoding/), read where they lie ----
typedef struct { const uint8_t *at, *end; } ApxPB;
typedef struct { uint32_t field; int wire; uint64_t number; ApxPB bytes; } ApxPBField;  // number: also the bits of a fixed one
BOOL ApxPBNext(ApxPB *m, ApxPBField *f);                  // NO at the end, and at what is no field
BOOL ApxPBHas(ApxPB m, uint32_t field, ApxPB *sub);       // the last one of this number; sub may be NULL
ApxPB ApxPBSub(ApxPB m, uint32_t field);                  // the same, or an empty message
int64_t ApxPBInt(ApxPB m, uint32_t field, int64_t none);
double ApxPBReal(ApxPB m, uint32_t field, double none);  // float or double
NSString *ApxPBText(ApxPB m, uint32_t field);             // nil when it is not there
NSArray<NSString *> *ApxPBTexts(ApxPB m, uint32_t field);
NSData *ApxPBFloats(ApxPB m, uint32_t field);   // of a repeated float
NSData *ApxPBDoubles(ApxPB m, uint32_t field);  // of a repeated double, as double
NSData *ApxPBInts(ApxPB m, uint32_t field);     // of a repeated integer, as int64_t
NSArray<NSNumber *> *ApxPBNumbers(ApxPB m, uint32_t field);

// ---- Values ----
int ApxMLSize(MLMultiArrayDataType type);  // 0: no type
double ApxMLGet(const void *at, MLMultiArrayDataType type);
void ApxMLPut(void *at, MLMultiArrayDataType type, double value);
void ApxMLEach(MLMultiArray *a, void (NS_NOESCAPE ^visit)(NSInteger index, void *at));  // in row-major order, whatever the strides
MLFeatureValue *ApxMLValue(id any);  // what a provider's dictionary may hold, or nil
NSArray *ApxMLLabels(ApxPB m);       // the class labels of a classifier (fields 100 and 101), or nil

@interface MLModelDescription ()
- (instancetype)initApxMessage:(ApxPB)m;
- (void)_apxLabels:(NSArray *)labels updatable:(BOOL)updatable;
- (void)_apxParameter:(MLParameterKey *)key message:(ApxPB)m;  // an Int64Parameter
@property (readonly, nonatomic) NSArray<MLFeatureDescription *> *_apxInputs, *_apxOutputs;  // in the model's order
@end
@interface MLImageConstraint () {
@public
  int64_t _space;  // of ImageFeatureType.ColorSpace
}
@end
@interface MLFeatureDescription ()
- (instancetype)initApx:(NSString *)name kind:(MLFeatureType)type;
- (NSString *)_apxWrong:(MLFeatureValue *)value;  // why it is not allowed, or nil
@end

// ---- Models: what runs one, made from its message, or nil and what is wrong ----
typedef NSDictionary<NSString *, MLFeatureValue *> ApxMLFeatures;
typedef ApxMLFeatures *(^ApxMLRun)(ApxMLFeatures *in, NSString **wrong);
// The kinds are the field numbers of the Model message.
ApxMLRun ApxMLMakeSimple(uint32_t kind, ApxPB m, MLModelDescription *d, NSDictionary<MLParameterKey *, id> *parameters, NSString **wrong);
ApxMLRun ApxMLMakeNetwork(uint32_t kind, ApxPB m, MLModelDescription *d, NSString **wrong);
// The outputs of a classifier with these probabilities, one for each label.
ApxMLFeatures *ApxMLClassified(MLModelDescription *d, NSArray *labels, const double *p);
MLFeatureValue *ApxMLOut(MLFeatureDescription *f, const double *v, NSInteger n);  // as the description wants it
#endif
