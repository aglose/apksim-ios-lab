// Neural networks (https://apple.github.io/coremltools/mlmodel/Format/NeuralNetwork.html), layer by layer on the processor, in 32-bit floats. A layer that is
// not here refuses the model when it is compiled: none is left out in silence.
#import "ML_Private.h"

enum { kMostRank = 6, kMostNumbers = 1 << 28 };
@interface ApxTensor : NSObject {
@public
  int rank;
  NSInteger dims[kMostRank], count;
  float *v;
}
@end
@implementation ApxTensor
- (void)dealloc { free(v); }
@end
typedef NSArray<ApxTensor *> *(^Step)(NSArray *in, NSUInteger outs, NSString **why);  // NSNull for an input that is not there

static id refuse(NSString **wrong, NSString *what) {
  if (wrong && !*wrong) *wrong = what;
  return nil;
}
static ApxTensor *tensor(int rank, const NSInteger *dims, NSString **why) {
  NSInteger n = 1;
  if (rank < 0 || rank > kMostRank) return refuse(why, @"An array of the network has too many dimensions");
  for (int i = 0; i < rank; i++) if (dims[i] < 1 || __builtin_mul_overflow(n, dims[i], &n) || n > kMostNumbers) return refuse(why, @"An array of the network has no size, or is too large");
  ApxTensor *t = [ApxTensor new];
  t->rank = rank, t->count = n;
  memcpy(t->dims, dims, sizeof(NSInteger) * (size_t)rank);
  return (t->v = calloc((size_t)n, sizeof(float))) ? t : refuse(why, @"There is not enough memory for the network");
}
static ApxTensor *like(ApxTensor *x, NSString **why) { return tensor(x->rank, x->dims, why); }
static ApxTensor *shaped(ApxTensor *x, int rank, const NSInteger *dims, NSString **why) {  // the same numbers in another shape
  ApxTensor *y = tensor(rank, dims, why);
  if (y && y->count != x->count) return refuse(why, @"The new shape of an array does not hold its numbers");
  if (y) memcpy(y->v, x->v, (size_t)x->count * sizeof(float));
  return y;
}
static int axisOf(int64_t axis, int rank) { return axis < -rank || axis >= rank ? -1 : (int)(axis < 0 ? axis + rank : axis); }
static NSInteger product(const NSInteger *d, int from, int to) {
  NSInteger n = 1;
  for (int i = from; i < to; i++) n *= d[i];
  return n;
}
static void stepsOf(ApxTensor *x, NSInteger *s) { for (int i = x->rank - 1; i >= 0; i--) s[i] = i == x->rank - 1 ? 1 : s[i + 1] * x->dims[i + 1]; }
// Numbers taken from `x` with these steps, beginning at `from`: what transposes, slices and stretches. The caller has checked that it stays inside.
static ApxTensor *taken(ApxTensor *x, NSInteger from, int rank, const NSInteger *dims, const NSInteger *steps, NSString **why) {
  ApxTensor *y = tensor(rank, dims, why);
  if (!y) return nil;
  NSInteger at[kMostRank] = {0}, inner = rank ? dims[rank - 1] : 1, step = rank ? steps[rank - 1] : 1;
  for (NSInteger done = 0; done < y->count; done += inner) {
    for (NSInteger i = 0; i < inner; i++) y->v[done + i] = x->v[from + i * step];
    for (int d = rank - 2; d >= 0; d--) {
      from += steps[d];
      if (++at[d] < dims[d]) break;
      from -= steps[d] * dims[d];
      at[d] = 0;
    }
  }
  return y;
}
// Batch, channels and the size of a channel's plane of a blob whose last three dimensions are [C, H, W].
static BOOL planes(ApxTensor *x, NSInteger *b, NSInteger *c, NSInteger *plane, NSString **why) {
  if (x->rank < 3) return refuse(why, @"A layer wants an array of at least three dimensions") != nil;
  *b = product(x->dims, 0, x->rank - 3), *c = x->dims[x->rank - 3], *plane = x->dims[x->rank - 2] * x->dims[x->rank - 1];
  return YES;
}

// ---- Weights ----
// `last`: the scales of 8-bit weights go with the last dimension, not the first.
static NSData *weights(ApxPB m, NSInteger need, NSInteger channels, BOOL last, NSString **wrong) {
  if (need < 1 || need > kMostNumbers) return refuse(wrong, @"A layer has weights of no size");
  NSData *plain = ApxPBFloats(m, 1);
  ApxPB half = ApxPBSub(m, 2), raw = ApxPBSub(m, 30), q;
  NSMutableData *w = [NSMutableData dataWithLength:(NSUInteger)need * sizeof(float)];
  float *to = w.mutableBytes;
  if (plain.length) return plain.length == w.length ? plain : refuse(wrong, @"A layer has more or fewer weights than its size");
  if (half.at != half.end) {
    if (half.end - half.at != need * 2) return refuse(wrong, @"A layer has more or fewer weights than its size");
    for (NSInteger i = 0; i < need; i++) {
      __fp16 h;
      memcpy(&h, half.at + 2 * i, 2);
      to[i] = h;
    }
    return w;
  }
  if (!ApxPBHas(m, 40, &q) || raw.end - raw.at != need || ApxPBInt(q, 1, 0) != 8) {
    if (raw.at != raw.end) apx_gap("CoreML: weights of fewer than 8 bits: how they are packed is not documented");
    return refuse(wrong, @"A layer has no weights, or in a form that does not run");
  }
  NSData *scale = ApxPBFloats(ApxPBSub(q, 101), 1), *bias = ApxPBFloats(ApxPBSub(q, 101), 2), *table = ApxPBFloats(ApxPBSub(q, 102), 1);
  NSInteger scales = (NSInteger)scale.length / 4, biases = (NSInteger)bias.length / 4;
  if (table.length ? table.length != 1024 : (scales != 1 && scales != channels) || (biases > 1 && biases != channels)) return refuse(wrong, @"The scales of quantized weights do not go with the layer");
  for (NSInteger i = 0; i < need; i++) {
    NSInteger at = last ? i % channels : i / (need / channels);
    to[i] = table.length ? ((const float *)table.bytes)[raw.at[i]] : raw.at[i] * ((const float *)scale.bytes)[scales == 1 ? 0 : at] + (biases ? ((const float *)bias.bytes)[biases == 1 ? 0 : at] : 0);
  }
  return w;
}
static NSInteger sized(ApxPB m, uint32_t field, NSInteger none) {  // a size: 0 when it is out of reason
  int64_t n = ApxPBInt(m, field, none);
  return n < 0 || n > 1 << 26 ? 0 : (NSInteger)n;
}
// A parameter of which the format says "defaults to ... if not set or set to 0".
static float small(ApxPB m, uint32_t field, float usual) {
  float v = (float)ApxPBReal(m, field, 0);
  return v == 0 ? usual : v;
}
static BOOL two(ApxPB m, uint32_t field, NSInteger none, NSInteger *out) {
  NSData *d = ApxPBInts(m, field);
  const int64_t *v = d.bytes;
  for (int i = 0; i < 2; i++) out[i] = d.length == 16 ? (NSInteger)v[i] : none;
  return (d.length == 0 || d.length == 16) && out[0] > 0 && out[1] > 0 && out[0] < 1 << 20 && out[1] < 1 << 20;
}
static BOOL edges(ApxPB m, NSInteger *e) {  // a BorderAmounts: top, bottom, left, right
  int n = 0;
  memset(e, 0, 4 * sizeof *e);
  for (ApxPBField f; ApxPBNext(&m, &f);) {
    if (f.field != 10) continue;
    if (n == 4) return NO;
    e[n++] = sized(f.bytes, 1, 0), e[n++] = sized(f.bytes, 2, 0);
  }
  return n == 0 || n == 4;
}

// ---- Functions of one number ----
typedef float (^One)(float);
#define ONE(expression) ^float(float x) { return (float)(expression); }
static ApxTensor *each(ApxTensor *x, One f, NSString **why) {
  ApxTensor *y = like(x, why);
  for (NSInteger i = 0; y && i < y->count; i++) y->v[i] = f(x->v[i]);
  return y;
}
// The function of an ActivationParams; `channels` is for the kinds with a parameter for each channel, which come back as arrays instead.
static One activation(ApxPB m, NSData **alphas, NSData **betas, NSString **wrong) {
  ApxPBField f, got = {0};
  while (ApxPBNext(&m, &f)) if (f.wire == 2) got = f;
  ApxPB p = got.bytes;
  float a = (float)ApxPBReal(p, 1, 0), b = (float)ApxPBReal(p, 2, 0);
  switch (got.field) {
    case 5: return ONE(a * x + b);
    case 10: return ONE(x > 0 ? x : 0);
    case 15: return ONE(x >= 0 ? x : a * x);
    case 20: return ONE(x >= a ? x : 0);
    case 30: return ONE(tanhf(x));
    case 31: return ONE(a * tanhf(b * x));
    case 40: return ONE(1 / (1 + expf(-x)));
    case 41: return ONE(fminf(fmaxf(a * x + b, 0), 1));
    case 50: return ONE(x >= 0 ? x : a * (expf(x) - 1));
    case 60: return ONE(x / (1 + fabsf(x)));
    case 70: return ONE(x > 20 ? x : log1pf(expf(x)));
    case 25:
    case 71:
      if (!alphas) break;
      *alphas = ApxPBFloats(ApxPBSub(p, 1), 1), *betas = got.field == 71 ? ApxPBFloats(ApxPBSub(p, 2), 1) : nil;
      if ((*alphas).length && (got.field == 25 || (*betas).length)) return nil;
      break;
  }
  return refuse(wrong, @"An activation is of no known kind");
}
static One unary(uint32_t kind, ApxPB p) {
  float a = (float)ApxPBReal(p, 1, 0), b = (float)ApxPBReal(p, 2, 0);
  int64_t mode = ApxPBInt(p, 1, 0);
  switch (kind) {
    case 220: {
      float alpha = (float)ApxPBReal(p, 2, 0), epsilon = small(p, 3, 1e-6f), shift = (float)ApxPBReal(p, 4, 0), scale = small(p, 5, 1);
#define WITH(expression) ^float(float x) { x = scale * x + shift; return (float)(expression); }
      switch (mode) {
        case 0: return WITH(sqrtf(x));
        case 1: return WITH(1 / sqrtf(x + epsilon));
        case 2: return WITH(1 / (x + epsilon));
        case 3: return WITH(powf(x, alpha));
        case 4: return WITH(expf(x));
        case 5: return WITH(logf(x));
        case 6: return WITH(fabsf(x));
        case 7: return WITH(fmaxf(alpha, x));
      }
      return nil;
    }
    case 600: return ONE(x);
    case 660: return ONE(fminf(fmaxf(x, a), b));
    case 665: return ONE(ceilf(x));
    case 670: return ONE(floorf(x));
    case 680: return ONE(x > 0 ? 1 : x < 0 ? -1 : 0);
    case 685: return ONE(rintf(x));
    case 700: return ONE(exp2f(x));
    case 710: return ONE(sinf(x));
    case 715: return ONE(cosf(x));
    case 720: return ONE(tanf(x));
    case 730: return ONE(asinf(x));
    case 735: return ONE(acosf(x));
    case 740: return ONE(atanf(x));
    case 750: return ONE(sinhf(x));
    case 755: return ONE(coshf(x));
    case 760: return ONE(tanhf(x));
    case 770: return ONE(asinhf(x));
    case 775: return ONE(acoshf(x));
    case 780: return ONE(atanhf(x));
    case 790: return ONE(erff(x));
    case 795:
      if (mode == 1) return ONE(0.5 * x * (1 + tanh(sqrt(2 / M_PI) * (x + 0.044715 * x * x * x))));
      return mode == 2 ? ONE(x / (1 + exp(-1.702 * x))) : ONE(0.5 * x * (1 + erf(x / M_SQRT2)));
    case 850: return ONE(x == 0);
  }
  return nil;
}

// ---- Functions of two ----
typedef float (*Two)(float, float);
static float plus(float a, float b) { return a + b; }
static float minus(float a, float b) { return a - b; }
static float times(float a, float b) { return a * b; }
static float over(float a, float b) { return a / b; }
static float floorOver(float a, float b) { return floorf(a / b); }
static float modulo(float a, float b) { return a - floorf(a / b) * b; }
static float least(float a, float b) { return a < b ? a : b; }
static float most(float a, float b) { return a > b ? a : b; }
static float equal(float a, float b) { return a == b; }
static float unequal(float a, float b) { return a != b; }
static float less(float a, float b) { return a < b; }
static float lessEqual(float a, float b) { return a <= b; }
static float greater(float a, float b) { return a > b; }
static float greaterEqual(float a, float b) { return a >= b; }
static float either(float a, float b) { return a != 0 || b != 0; }
static float both(float a, float b) { return a != 0 && b != 0; }
static float oneOf(float a, float b) { return (a != 0) != (b != 0); }
static Two binary(uint32_t kind) {
  switch (kind) {
    case 230: case 240: case 880: return plus;
    case 231: case 900: return times;
    case 260: case 875: return most;
    case 261: case 870: return least;
    case 815: return equal;
    case 820: return unequal;
    case 825: return less;
    case 827: return lessEqual;
    case 830: return greater;
    case 832: return greaterEqual;
    case 840: return either;
    case 845: return oneOf;
    case 855: return both;
    case 865: return modulo;
    case 885: return powf;
    case 890: return over;
    case 895: return floorOver;
    case 905: return minus;
  }
  return NULL;
}
static ApxTensor *stretched(ApxTensor *x, int rank, const NSInteger *dims, NSString **why) {  // as NumPy stretches dimensions of 1
  NSInteger steps[kMostRank], out[kMostRank];
  stepsOf(x, steps);
  for (int i = 0; i < rank; i++) {
    int from = i - (rank - x->rank);
    out[i] = from < 0 || x->dims[from] == 1 ? 0 : steps[from];
    if (from >= 0 && x->dims[from] != 1 && x->dims[from] != dims[i]) return refuse(why, @"The shapes of two arrays do not go together");
  }
  return taken(x, 0, rank, dims, out, why);
}
static ApxTensor *combined(ApxTensor *a, ApxTensor *b, Two f, NSString **why) {
  NSInteger dims[kMostRank];
  int rank = MAX(a->rank, b->rank);
  for (int i = 0; i < rank; i++) {
    NSInteger x = i < rank - a->rank ? 1 : a->dims[i - rank + a->rank], y = i < rank - b->rank ? 1 : b->dims[i - rank + b->rank];
    dims[i] = x == 1 ? y : x;
  }
  ApxTensor *y = stretched(a, rank, dims, why), *z = y ? stretched(b, rank, dims, why) : nil;
  for (NSInteger i = 0; z && i < y->count; i++) y->v[i] = f(y->v[i], z->v[i]);
  return z ? y : nil;
}

// ---- Along dimensions ----
typedef enum { kSum, kMean, kProduct, kLogSum, kSumSquare, kL1, kL2, kMax, kMin, kArgMax, kArgMin, kLogSumExp } Reduce;
static ApxTensor *reduced(ApxTensor *x, unsigned axes, Reduce how, BOOL keep, double epsilon, NSString **why) {
  NSInteger dims[kMostRank], steps[kMostRank], kept[kMostRank], at[kMostRank] = {0}, n = 1;
  int rank = x->rank, left = 0;
  for (int i = rank - 1; i >= 0; i--) dims[i] = axes >> i & 1 ? 1 : x->dims[i], steps[i] = axes >> i & 1 ? 0 : n, n *= dims[i];
  for (int i = 0; i < rank; i++) if (keep || !(axes >> i & 1)) kept[left++] = dims[i];
  if (!left) kept[left++] = 1;
  ApxTensor *y = tensor(left, kept, why);
  if (!y) return nil;
  double *all = malloc((size_t)n * 16), *place = all + n, start = how == kProduct ? 1 : how == kMax || how == kArgMax || how == kLogSumExp ? -INFINITY : how == kMin || how == kArgMin ? INFINITY : 0;
  for (NSInteger i = 0; i < n; i++) all[i] = start, place[i] = 0;
  NSInteger to = 0;
  for (NSInteger i = 0; i < x->count; i++) {
    double v = x->v[i], *a = all + to;
    switch (how) {
      case kSum: case kMean: *a += v; break;
      case kLogSum: *a += v + epsilon; break;
      case kProduct: *a *= v; break;
      case kSumSquare: case kL2: *a += v * v; break;
      case kL1: *a += fabs(v); break;
      case kMax: *a = MAX(*a, v); break;
      case kMin: *a = MIN(*a, v); break;
      case kArgMax: case kArgMin:
        if (how == kArgMax ? v > *a : v < *a) {
          *a = v;
          for (int d = 0; d < rank; d++) if (axes >> d & 1) place[to] = (double)at[d];
        }
        break;
      case kLogSumExp: *a = isinf(*a) && *a < 0 ? v : MAX(*a, v) + log1p(exp(-fabs(*a - v))); break;
    }
    for (int d = rank - 1; d >= 0; d--) {
      to += steps[d];
      if (++at[d] < x->dims[d]) break;
      to -= steps[d] * x->dims[d];
      at[d] = 0;
    }
  }
  for (NSInteger i = 0; i < n; i++) y->v[i] = (float)(how == kMean ? all[i] / (double)(x->count / n) : how == kLogSum ? log(all[i]) : how == kL2 ? sqrt(all[i]) : how == kArgMax || how == kArgMin ? place[i] : all[i]);
  free(all);
  return y;
}
static ApxTensor *joined(NSArray<ApxTensor *> *all, int64_t axis, NSString **why) {
  ApxTensor *first = all.firstObject;
  int along = first ? axisOf(axis, first->rank) : -1;
  if (along < 0) return refuse(why, @"Arrays cannot be put together along this dimension");
  NSInteger dims[kMostRank], total = 0;
  memcpy(dims, first->dims, sizeof dims);
  for (ApxTensor *t in all) {
    for (int i = 0; i < first->rank; i++) if (t->rank != first->rank || (i != along && t->dims[i] != dims[i])) return refuse(why, @"Arrays of different shapes cannot be put together");
    total += t->dims[along];
  }
  dims[along] = total;
  ApxTensor *y = tensor(first->rank, dims, why);
  NSInteger outer = product(dims, 0, along), inner = product(dims, along + 1, first->rank), before = 0;
  for (ApxTensor *t in y ? all : @[]) {
    NSInteger run = t->dims[along] * inner;
    for (NSInteger o = 0; o < outer; o++) memcpy(y->v + o * total * inner + before, t->v + o * run, (size_t)run * sizeof(float));
    before += run;
  }
  return y;
}
static ApxTensor *cut(ApxTensor *x, int axis, NSInteger from, NSInteger step, NSInteger n, NSString **why) {
  NSInteger dims[kMostRank], steps[kMostRank];
  if (n < 1 || from < 0 || from >= x->dims[axis] || from + step * (n - 1) < 0 || from + step * (n - 1) >= x->dims[axis]) return refuse(why, @"A slice is empty, or reaches out of its array");
  stepsOf(x, steps);
  memcpy(dims, x->dims, sizeof dims);
  dims[axis] = n;
  NSInteger at = from * steps[axis];
  steps[axis] *= step;
  return taken(x, at, x->rank, dims, steps, why);
}
static NSArray *split(ApxTensor *x, int64_t axis, NSUInteger parts, NSArray<NSNumber *> *sizes, NSString **why) {
  int along = axisOf(axis, x->rank);
  if (along < 0 || !parts || (!sizes.count && x->dims[along] % (NSInteger)parts)) return refuse(why, @"An array cannot be split so");
  NSMutableArray *all = [NSMutableArray array];
  NSInteger from = 0;
  for (NSUInteger i = 0; i < parts; i++) {
    NSInteger n = sizes.count ? sizes[i].integerValue : x->dims[along] / (NSInteger)parts;
    ApxTensor *t = cut(x, along, from, 1, n, why);
    if (!t) return nil;
    [all addObject:t];
    from += n;
  }
  return all;
}
static ApxTensor *turned(ApxTensor *x, const int64_t *order, NSString **why) {
  NSInteger dims[kMostRank], steps[kMostRank], out[kMostRank];
  unsigned seen = 0;
  stepsOf(x, steps);
  for (int i = 0; i < x->rank; i++) {
    int from = axisOf(order[i], x->rank);
    if (from < 0 || seen >> from & 1) return refuse(why, @"An array cannot be turned so");
    seen |= 1u << from;
    dims[i] = x->dims[from], out[i] = steps[from];
  }
  return taken(x, 0, x->rank, dims, out, why);
}
static void soften(ApxTensor *y, int axis) {
  NSInteger n = y->dims[axis], inner = product(y->dims, axis + 1, y->rank), outer = y->count / n / inner;
  for (NSInteger o = 0; o < outer; o++)
    for (NSInteger i = 0; i < inner; i++) {
      float *v = y->v + o * n * inner + i, top = -INFINITY, sum = 0;
      for (NSInteger k = 0; k < n; k++) top = fmaxf(top, v[k * inner]);
      for (NSInteger k = 0; k < n; k++) sum += v[k * inner] = expf(v[k * inner] - top);
      for (NSInteger k = 0; k < n; k++) v[k * inner] /= sum;
    }
}

// ---- Windows: convolution and pooling ----
// How a kernel lies along one side: what is before the first number, and how often it fits.
typedef struct { BOOL same, heavyBefore; NSInteger edges[4]; } Border;
static BOOL border(ApxPB m, uint32_t valid, Border *b) {
  ApxPB p;
  memset(b, 0, sizeof *b);
  if (ApxPBHas(m, valid + 1, &p)) return b->same = YES, b->heavyBefore = ApxPBInt(p, 1, 0) == 1, YES;
  return edges(ApxPBSub(ApxPBSub(m, valid), 1), b->edges);
}
static NSInteger fits(const Border *b, int side, NSInteger in, NSInteger kernel, NSInteger stride, NSInteger *before) {
  *before = b->edges[2 * side];
  if (!b->same) return in + b->edges[2 * side] + b->edges[2 * side + 1] < kernel ? 0 : (in + b->edges[2 * side] + b->edges[2 * side + 1] - kernel) / stride + 1;
  NSInteger out = (in + stride - 1) / stride, total = MAX(0, (out - 1) * stride + kernel - in);
  *before = b->heavyBefore ? total - total / 2 : total / 2;
  return out;
}
static Step convolution(ApxPB p, NSString **wrong) {
  NSInteger outC = sized(p, 1, 0), kernelC = sized(p, 2, 0), groups = sized(p, 10, 1) ?: 1, kernel[2], stride[2], apart[2];
  Border b;
  if (ApxPBInt(p, 60, 0)) {
    apx_gap("CoreML: a deconvolution layer: the order of its weights is not documented");
    return refuse(wrong, @"This Core ML does not run deconvolutions");
  }
  if (!two(p, 20, 3, kernel) || !two(p, 30, 1, stride) || !two(p, 40, 1, apart) || !border(p, 50, &b) || !outC || !kernelC || outC % groups || kernel[0] > 4096 || kernel[1] > 4096)
    return refuse(wrong, @"A convolution has sizes that do not go together");
  NSInteger need;
  if (__builtin_mul_overflow(outC * kernelC, kernel[0] * kernel[1], &need)) need = 0;
  if (!ApxPBHas(p, 90, NULL)) return refuse(wrong, @"This Core ML does not run convolutions whose weights are an input");
  NSData *w = weights(ApxPBSub(p, 90), need, outC, NO, wrong), *bias = ApxPBInt(p, 70, 0) ? weights(ApxPBSub(p, 91), outC, 1, NO, wrong) : nil;
  if (!w || (ApxPBInt(p, 70, 0) && !bias)) return nil;
  NSInteger kh = kernel[0], kw = kernel[1], sh = stride[0], sw = stride[1], dh = apart[0], dw = apart[1];
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    ApxTensor *x = in[0];
    NSInteger batch, c, plane, top, left, dims[kMostRank];
    if (!planes(x, &batch, &c, &plane, why)) return nil;
    NSInteger h = x->dims[x->rank - 2], wide = x->dims[x->rank - 1];
    if (c != kernelC * groups) return refuse(why, @"A convolution was given another number of channels than it takes");
    memcpy(dims, x->dims, sizeof dims);
    dims[x->rank - 3] = outC;
    NSInteger oh = dims[x->rank - 2] = fits(&b, 0, h, (kh - 1) * dh + 1, sh, &top), ow = dims[x->rank - 1] = fits(&b, 1, wide, (kw - 1) * dw + 1, sw, &left);
    ApxTensor *y = tensor(x->rank, dims, why);
    if (!y) return nil;
    for (NSInteger n = 0; n < batch; n++)
      for (NSInteger o = 0; o < outC; o++) {
        float *to = y->v + (n * outC + o) * oh * ow;
        const float *k = (const float *)w.bytes + o * kernelC * kh * kw;
        for (NSInteger i = 0; bias && i < oh * ow; i++) to[i] = ((const float *)bias.bytes)[o];
        for (NSInteger ic = 0; ic < kernelC; ic++) {
          const float *from = x->v + (n * c + o / (outC / groups) * kernelC + ic) * plane;
          for (NSInteger ky = 0; ky < kh; ky++)
            for (NSInteger kx = 0; kx < kw; kx++) {
              float weight = *k++;
              NSInteger dx = kx * dw - left, first = dx < 0 ? (-dx + sw - 1) / sw : 0, end = MIN(ow, wide > dx ? (wide - dx + sw - 1) / sw : 0);
              if (weight == 0) continue;
              for (NSInteger oy = 0; oy < oh; oy++) {
                NSInteger iy = oy * sh - top + ky * dh;
                if (iy < 0 || iy >= h) continue;
                const float *line = from + iy * wide + dx;
                float *out = to + oy * ow;
                if (sw == 1) for (NSInteger ox = first; ox < end; ox++) out[ox] += weight * line[ox];
                else for (NSInteger ox = first; ox < end; ox++) out[ox] += weight * line[ox * sw];
              }
            }
        }
      }
    return @[ y ];
  };
}
static Step pooling(ApxPB p, NSString **wrong) {
  int64_t how = ApxPBInt(p, 1, 0);
  NSInteger kernel[2], stride[2], around[2] = {0};
  BOOL global = ApxPBInt(p, 60, 0) != 0, inside = ApxPBInt(p, 50, 0) != 0, last = ApxPBHas(p, 32, NULL);
  Border b;
  NSData *pads = ApxPBInts(ApxPBSub(p, 32), 10);
  if (pads.length == 16) for (int i = 0; i < 2; i++) around[i] = (NSInteger)((const int64_t *)pads.bytes)[i];
  if (how < 0 || how > 2 || !two(p, 10, 3, kernel) || !two(p, 20, 1, stride) || !border(p, 30, &b) || around[0] < 0 || around[1] < 0 || around[0] > 4096 || around[1] > 4096)
    return refuse(wrong, @"A pooling layer has sizes that do not go together");
  NSInteger k0 = kernel[0], k1 = kernel[1], s0 = stride[0], s1 = stride[1], p0 = around[0], p1 = around[1];
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    ApxTensor *x = in[0];
    NSInteger batch, c, plane, dims[kMostRank], before[2] = {0}, n[2], size[2] = {k0, k1}, step[2] = {s0, s1}, pad[2] = {p0, p1};
    if (!planes(x, &batch, &c, &plane, why)) return nil;
    memcpy(dims, x->dims, sizeof dims);
    for (int i = 0; i < 2; i++) {
      NSInteger along = x->dims[x->rank - 2 + i];
      if (global) size[i] = along, n[i] = 1;
      else if (last) {
        n[i] = along + 2 * pad[i] < size[i] ? 0 : (along + 2 * pad[i] - size[i] + step[i] - 1) / step[i] + 1;
        if ((p0 || p1) && (n[i] - 1) * step[i] >= along + pad[i]) n[i]--;
        before[i] = pad[i];
      } else n[i] = fits(&b, i, along, size[i], step[i], &before[i]);
      dims[x->rank - 2 + i] = n[i];
    }
    ApxTensor *y = tensor(x->rank, dims, why);
    if (!y) return nil;
    NSInteger h = x->dims[x->rank - 2], w = x->dims[x->rank - 1];
    float *to = y->v;
    for (NSInteger part = 0; part < batch * c; part++) {
      const float *from = x->v + part * plane;
      for (NSInteger oy = 0; oy < n[0]; oy++)
        for (NSInteger ox = 0; ox < n[1]; ox++) {
          NSInteger y0 = oy * step[0] - before[0], x0 = ox * step[1] - before[1], y1 = MIN(y0 + size[0], h), x1 = MIN(x0 + size[1], w), used = 0;
          float a = how == 0 ? -INFINITY : 0;
          for (NSInteger iy = MAX(y0, 0); iy < y1; iy++)
            for (NSInteger ix = MAX(x0, 0); ix < x1; ix++, used++) {
              float v = from[iy * w + ix];
              a = how == 0 ? fmaxf(a, v) : how == 1 ? a + v : a + v * v;
            }
          *to++ = how == 0 ? (used ? a : 0) : how == 2 ? sqrtf(a) : a / (float)(inside ? MAX(used, 1) : size[0] * size[1]);
        }
    }
    return @[ y ];
  };
}

// ---- Matrices ----
// y (n × out) = x (n × in) · w, where w is [out, in], or [in, out] when `across`.
static void multiply(const float *x, NSInteger n, NSInteger in, const float *w, NSInteger out, BOOL across, const float *bias, float *y) {
  for (NSInteger r = 0; r < n; r++, x += in, y += out) {
    for (NSInteger o = 0; o < out; o++) y[o] = bias ? bias[o] : 0;
    if (across) for (NSInteger i = 0; i < in; i++) for (NSInteger o = 0; o < out; o++) y[o] += x[i] * w[i * out + o];
    else for (NSInteger o = 0; o < out; o++) {
      float sum = 0;
      for (NSInteger i = 0; i < in; i++) sum += x[i] * w[o * in + i];
      y[o] += sum;
    }
  }
}
static Step inner(ApxPB p, NSString **wrong) {
  NSInteger inC = sized(p, 1, 0), outC = sized(p, 2, 0), need;
  if (ApxPBInt(p, 22, 0)) return refuse(wrong, @"This Core ML does not run layers that quantize as they go");
  if (__builtin_mul_overflow(inC, outC, &need)) need = 0;
  NSData *w = weights(ApxPBSub(p, 20), need, outC, NO, wrong), *b = ApxPBInt(p, 10, 0) ? weights(ApxPBSub(p, 21), outC, 1, NO, wrong) : nil;
  if (!w || (ApxPBInt(p, 10, 0) && !b)) return nil;
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    ApxTensor *x = in[0];
    int from = x->rank >= 4 ? x->rank - 3 : MAX(x->rank - 1, 0);  // where the channels begin
    NSInteger dims[kMostRank] = {1, 1, 1, 1, 1, 1};
    if (product(x->dims, from, x->rank) != inC) return refuse(why, @"An inner product was given another number of channels than it takes");
    memcpy(dims, x->dims, (size_t)from * sizeof *dims);
    dims[from] = outC;
    ApxTensor *y = tensor(MAX(x->rank, 1), dims, why);
    if (y) multiply(x->v, x->count / inC, inC, w.bytes, outC, NO, b.bytes, y->v);
    return y ? @[ y ] : nil;
  };
}
static Step embedding(ApxPB p, BOOL any, NSString **wrong) {
  NSInteger words = sized(p, 1, 0), size = sized(p, 2, 0), need;
  BOOL biased = ApxPBInt(p, any ? 3 : 10, 0) != 0;
  if (__builtin_mul_overflow(words, size, &need)) need = 0;
  NSData *w = weights(ApxPBSub(p, 20), need, size, NO, wrong), *b = biased ? weights(ApxPBSub(p, 21), size, 1, NO, wrong) : nil;
  if (!w || (biased && !b)) return nil;
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    ApxTensor *x = in[0];
    int at = x->rank - (any ? 1 : 3);
    NSInteger dims[kMostRank];
    memcpy(dims, x->dims, sizeof dims);
    if (at < 0 || product(dims, at, x->rank) != 1) return refuse(why, @"An embedding was given more than one word for a place");
    dims[at] = size;
    ApxTensor *y = tensor(x->rank, dims, why);
    for (NSInteger i = 0; y && i < x->count; i++) {
      if (!(x->v[i] >= 0 && x->v[i] < words)) return refuse(why, @"An embedding was given a word that it does not have");
      for (NSInteger o = 0; o < size; o++) y->v[i * size + o] = ((const float *)w.bytes)[o * words + (NSInteger)x->v[i]] + (b ? ((const float *)b.bytes)[o] : 0);
    }
    return y ? @[ y ] : nil;
  };
}
static ApxTensor *flipped(ApxTensor *x, NSString **why) {  // the last two dimensions, one for the other
  int64_t order[kMostRank];
  for (int i = 0; i < x->rank; i++) order[i] = i;
  order[x->rank - 1] = x->rank - 2, order[x->rank - 2] = x->rank - 1;
  return turned(x, order, why);
}
static Step matmul(ApxPB p, NSString **wrong) {
  BOOL ta = ApxPBInt(p, 1, 0) != 0, tb = ApxPBInt(p, 2, 0) != 0, own = ApxPBHas(p, 8, NULL), biased = ApxPBInt(p, 7, 0) != 0;
  NSInteger rows = sized(p, 5, 0), columns = sized(p, 6, 0), need;
  if (ApxPBInt(p, 10, 0)) return refuse(wrong, @"This Core ML does not run layers that quantize as they go");
  if (__builtin_mul_overflow(rows, columns, &need)) need = 0;
  NSData *w = own ? weights(ApxPBSub(p, 8), need, columns, NO, wrong) : nil, *bias = own && biased ? weights(ApxPBSub(p, 9), columns, 1, NO, wrong) : nil;
  if (own && (!w || (biased && !bias))) return nil;
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    ApxTensor *a = in[0], *b = in.count > 1 ? in[1] : nil;
    NSInteger dims[kMostRank];
    if (own && !b) {
      if (!a->rank || a->dims[a->rank - 1] != rows) return refuse(why, @"A matrix was given a row of another length");
      memcpy(dims, a->dims, sizeof dims);
      dims[a->rank - 1] = columns;
      ApxTensor *y = tensor(a->rank, dims, why);
      if (y) multiply(a->v, a->count / rows, rows, w.bytes, columns, NO, bias.bytes, y->v);  // [rows, columns] stored column by column
      return y ? @[ y ] : nil;
    }
    if (!b || !a->rank || !b->rank) return refuse(why, @"A product of matrices lacks its second one");
    if (a->rank == 1) a = shaped(a, 2, (NSInteger[]){1, a->dims[0]}, why);
    if (b->rank == 1) b = shaped(b, 2, (NSInteger[]){b->dims[0], 1}, why);
    if (a && ta) a = flipped(a, why);
    if (b && tb) b = flipped(b, why);
    if (!a || !b) return nil;
    int rank = MAX(a->rank, b->rank);
    NSInteger n = a->dims[a->rank - 2], k = a->dims[a->rank - 1], m = b->dims[b->rank - 1], big[kMostRank], other[kMostRank];
    if (b->dims[b->rank - 2] != k) return refuse(why, @"Two matrices do not go together");
    for (int i = 0; i < rank - 2; i++) {
      NSInteger x = i < rank - a->rank ? 1 : a->dims[i - rank + a->rank], y = i < rank - b->rank ? 1 : b->dims[i - rank + b->rank];
      dims[i] = big[i] = other[i] = x == 1 ? y : x;
    }
    big[rank - 2] = n, big[rank - 1] = k, other[rank - 2] = k, other[rank - 1] = m, dims[rank - 2] = n, dims[rank - 1] = m;
    a = stretched(a, rank, big, why), b = a ? stretched(b, rank, other, why) : nil;
    ApxTensor *y = b ? tensor(rank, dims, why) : nil;
    for (NSInteger i = 0; y && i < y->count / (n * m); i++) multiply(a->v + i * n * k, n, k, b->v + i * k * m, m, YES, NULL, y->v + i * n * m);
    return y ? @[ y ] : nil;
  };
}

// ---- Recurrent layers ----
// The gates of a layer: `parts` triples of a weight matrix [out, in], a recursion matrix [out, out] and a bias.
typedef struct { const float *w, *r, *b, *p; } Gate;
static BOOL gate(NSMutableArray *keep, ApxPB m, const uint32_t *fields, BOOL biased, BOOL peeps, NSInteger in, NSInteger out, Gate *g, NSString **wrong) {
  NSData *w = weights(ApxPBSub(m, fields[0]), in * out, out, NO, wrong), *r = weights(ApxPBSub(m, fields[1]), out * out, out, NO, wrong);
  NSData *b = biased ? weights(ApxPBSub(m, fields[2]), out, 1, NO, wrong) : nil, *p = peeps && fields[3] ? weights(ApxPBSub(m, fields[3]), out, 1, NO, wrong) : nil;
  if (!w || !r || (biased && !b) || (peeps && fields[3] && !p)) return NO;
  [keep addObjectsFromArray:@[ w, r ]];
  if (b) [keep addObject:b];
  if (p) [keep addObject:p];
  *g = (Gate){w.bytes, r.bytes, b.bytes, p.bytes};
  return YES;
}
static void through(const Gate *g, const float *x, NSInteger in, const float *y, NSInteger out, const float *cell, float extra, One f, float *to) {
  for (NSInteger o = 0; o < out; o++) {
    float sum = (g->b ? g->b[o] : 0) + extra + (g->p && cell ? g->p[o] * cell[o] : 0);
    for (NSInteger i = 0; i < in; i++) sum += g->w[o * in + i] * x[i];
    for (NSInteger i = 0; i < out; i++) sum += g->r[o * out + i] * y[i];
    to[o] = f(fminf(fmaxf(sum, -50), 50));
  }
}
typedef void (^Advance)(const float *x, float *y, float *cell, float *room);  // one step for one of the batch; `room` holds 4 rows
typedef struct { NSInteger in, out; BOOL sequence, cells; } Recurrent;
static NSArray *run(ApxTensor *x, NSArray *states, NSUInteger from, Recurrent r, BOOL back, Advance advance, NSString **why) {  // the output, the last state and the last cells
  if (x->rank != 5 || x->dims[2] * x->dims[3] * x->dims[4] != r.in) return refuse(why, @"A recurrent layer wants an array [sequence, batch, vector, 1, 1]");
  NSInteger n = x->dims[0], batch = x->dims[1];
  ApxTensor *y = tensor(5, (NSInteger[]){r.sequence ? n : 1, batch, r.out, 1, 1}, why), *state[2];
  for (NSUInteger i = 0; i < 2; i++) {
    if (!(state[i] = tensor(5, (NSInteger[]){1, batch, r.out, 1, 1}, why))) return nil;
    ApxTensor *given = from + i < states.count && (i == 0 || r.cells) && states[from + i] != NSNull.null ? states[from + i] : nil;
    if (given && given->count != state[i]->count) return refuse(why, @"The state of a recurrent layer has another size");
    if (given) memcpy(state[i]->v, given->v, (size_t)given->count * sizeof(float));
  }
  float *room = malloc((size_t)r.out * 4 * sizeof(float));
  for (NSInteger t = 0; y && t < n; t++)
    for (NSInteger b = 0; b < batch; b++) {
      float *now = state[0]->v + b * r.out;
      advance(x->v + ((back ? n - 1 - t : t) * batch + b) * r.in, now, state[1]->v + b * r.out, room);
      if (r.sequence || t == n - 1) memcpy(y->v + ((r.sequence ? t : 0) * batch + b) * r.out, now, (size_t)r.out * sizeof(float));
    }
  free(room);
  return y ? @[ y, state[0], state[1] ] : nil;
}
static NSArray<One> *functions(ApxPB m, uint32_t field, NSUInteger need, NSString **wrong) {
  NSMutableArray *all = [NSMutableArray array];
  for (ApxPBField f; ApxPBNext(&m, &f);) {
    if (f.field != field || f.wire != 2) continue;
    One one = activation(f.bytes, NULL, NULL, wrong);
    if (!one) return nil;
    [all addObject:one];
  }
  return all.count == need ? all : refuse(wrong, @"A recurrent layer has more or fewer activations than it needs");
}
static Advance lstm(ApxPB m, ApxPB how, NSArray<One> *f, NSInteger in, NSInteger out, NSString **wrong) {
  static const uint32_t fields[4][4] = {{1, 20, 40, 60}, {2, 21, 41, 61}, {3, 22, 42, 0}, {4, 23, 43, 62}};  // input, forget, block input, output
  NSMutableArray *keep = [NSMutableArray array];
  NSMutableData *room = [NSMutableData dataWithLength:4 * sizeof(Gate)];
  if (ApxPBInt(how, 50, 0)) return refuse(wrong, @"This Core ML does not run LSTM layers whose gates are coupled");
  for (int i = 0; i < 4; i++) if (!f || !gate(keep, m, fields[i], ApxPBInt(how, 20, 0) != 0, ApxPBInt(how, 40, 0) != 0, in, out, (Gate *)room.mutableBytes + i, wrong)) return nil;
  float extra = ApxPBInt(how, 30, 0) ? 1 : 0, most = fabsf(small(how, 60, 50));
  return ^(const float *x, float *y, float *cell, float *r) {
    const Gate *g = room.bytes;
    float *i = r, *forget = r + out, *z = r + 2 * out, *o = r + 3 * out;
    (void)keep;  // what the gates point into
    through(g, x, in, y, out, cell, 0, f[0], i);
    through(g + 1, x, in, y, out, cell, extra, f[0], forget);
    through(g + 2, x, in, y, out, NULL, 0, f[1], z);
    for (NSInteger k = 0; k < out; k++) {
      cell[k] = cell[k] * forget[k] + i[k] * z[k];
      cell[k] = fminf(fmaxf(cell[k], -most), most);
    }
    through(g + 3, x, in, y, out, cell, 0, f[0], o);
    for (NSInteger k = 0; k < out; k++) y[k] = f[2](cell[k]) * o[k];
  };
}
static NSArray *some(NSArray *all, NSUInteger n, NSString **why) { return !all ? nil : n <= all.count ? [all subarrayWithRange:NSMakeRange(0, n)] : refuse(why, @"A layer has more outputs than it makes"); }
static Step recurrent(uint32_t kind, ApxPB p, NSString **wrong) {
  Recurrent r = {sized(p, 1, 0), sized(p, 2, 0), ApxPBInt(p, 15, 0) != 0, NO};
  if (!r.in || !r.out || r.in > 1 << 16 || r.out > 1 << 14) return refuse(wrong, @"A recurrent layer has no size");
  BOOL back = ApxPBInt(p, 100, 0) != 0;
  Advance one, other = nil;
  if (kind == 400) {
    One f = activation(ApxPBSub(p, 10), NULL, NULL, wrong);
    NSMutableArray *keep = [NSMutableArray array];
    Gate g;
    if (!f || !gate(keep, p, (const uint32_t[]){30, 31, 32, 0}, ApxPBInt(p, 20, 0) != 0, NO, r.in, r.out, &g, wrong)) return nil;
    one = ^(const float *x, float *y, float *cell, float *room) {
      (void)keep;
      through(&g, x, r.in, y, r.out, NULL, 0, f, room);
      memcpy(y, room, (size_t)r.out * sizeof(float));
    };
  } else if (kind == 410) {
    NSArray<One> *f = functions(p, 10, 2, wrong);
    NSMutableArray *keep = [NSMutableArray array];
    Gate z, reset, o;
    BOOL biased = ApxPBInt(p, 20, 0) != 0;
    if (!f || !gate(keep, p, (const uint32_t[]){30, 50, 70, 0}, biased, NO, r.in, r.out, &z, wrong) || !gate(keep, p, (const uint32_t[]){31, 51, 71, 0}, biased, NO, r.in, r.out, &reset, wrong) ||
        !gate(keep, p, (const uint32_t[]){32, 52, 72, 0}, biased, NO, r.in, r.out, &o, wrong)) return nil;
    one = ^(const float *x, float *y, float *cell, float *room) {
      float *zt = room, *rt = room + r.out, *ot = room + 2 * r.out;
      (void)keep;
      through(&z, x, r.in, y, r.out, NULL, 0, f[0], zt);
      through(&reset, x, r.in, y, r.out, NULL, 0, f[0], rt);
      for (NSInteger k = 0; k < r.out; k++) rt[k] *= y[k];
      through(&o, x, r.in, rt, r.out, NULL, 0, f[1], ot);
      for (NSInteger k = 0; k < r.out; k++) y[k] = (1 - zt[k]) * ot[k] + zt[k] * y[k];
    };
  } else {
    ApxPB how = ApxPBSub(p, 15), sides[2] = {{0}, {0}};
    int n = 0;
    r.sequence = ApxPBInt(how, 10, 0) != 0, r.cells = YES;
    for (ApxPB all = p, *at = &all; at; at = NULL) for (ApxPBField f; ApxPBNext(at, &f);) if (f.field == 20 && n < 2) sides[n++] = f.bytes;
    one = lstm(sides[0], how, functions(p, 10, 3, wrong), r.in, r.out, wrong);
    if (kind == 430) {
      back = NO;
      other = one ? lstm(sides[1], how, functions(p, 11, 3, wrong), r.in, r.out, wrong) : nil;
      if (!other) return nil;
    }
  }
  if (!one) return nil;
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    NSArray *all = run(in[0], in, 1, r, back, one, why), *behind = all && other ? run(in[0], in, 3, r, YES, other, why) : nil;
    if (!other) return some(all, outs, why);
    if (!behind) return nil;
    ApxTensor *b = behind[0];
    if (r.sequence) {  // the backward outputs go with the words that they end at
      NSInteger steps[kMostRank];
      stepsOf(b, steps);
      NSInteger from = (b->dims[0] - 1) * steps[0];
      steps[0] = -steps[0];
      b = taken(b, from, 5, b->dims, steps, why);
    }
    ApxTensor *y = b ? joined(@[ all[0], b ], 2, why) : nil;
    return y ? some(@[ y, all[1], all[2], behind[1], behind[2] ], outs, why) : nil;
  };
}

// ---- Shapes ----
// The shape for `x` where -1 is what is left over and, when `keep`, 0 the dimension that was there.
static ApxTensor *reshaped(ApxTensor *x, NSArray<NSNumber *> *to, BOOL keep, NSString **why) {
  NSInteger dims[kMostRank], known = 1;
  int open = -1;
  if (to.count > kMostRank) return refuse(why, @"An array of the network has too many dimensions");
  for (int i = 0; i < (int)to.count; i++) {
    dims[i] = to[(NSUInteger)i].integerValue;
    if (keep && dims[i] == 0 && i < x->rank) dims[i] = x->dims[i];
    if (dims[i] == -1 && open < 0) open = i;
    else if (dims[i] < 1 || __builtin_mul_overflow(known, dims[i], &known)) return refuse(why, @"An array cannot have this shape");
  }
  if (open >= 0) dims[open] = x->count / known;
  return shaped(x, (int)to.count, dims, why);
}
static Step padding(ApxPB p, NSString **wrong) {
  NSInteger e[4];
  if (!edges(ApxPBSub(p, 10), e)) return refuse(wrong, @"A padding layer has sizes that do not go together");
  int how = ApxPBHas(p, 2, NULL) ? 2 : ApxPBHas(p, 3, NULL) ? 3 : 1;
  float value = (float)ApxPBReal(ApxPBSub(p, 1), 1, 0);
  NSInteger top = e[0], bottom = e[1], left = e[2], right = e[3];
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    ApxTensor *x = in[0];
    NSInteger dims[kMostRank];
    if (x->rank < 2) return refuse(why, @"A padding layer wants a height and a width");
    memcpy(dims, x->dims, sizeof dims);
    NSInteger h = dims[x->rank - 2], w = dims[x->rank - 1], oh = dims[x->rank - 2] += top + bottom, ow = dims[x->rank - 1] += left + right;
    if (how == 2 && (MAX(top, bottom) >= h || MAX(left, right) >= w)) return refuse(why, @"A padding layer reflects more than there is");
    ApxTensor *y = tensor(x->rank, dims, why);
    for (NSInteger i = 0; y && i < y->count; i++) {
      NSInteger iy = i / ow % oh - top, ix = i % ow - left;
      BOOL inside = iy >= 0 && iy < h && ix >= 0 && ix < w;
      if (how == 2) iy = iy < 0 ? -iy : iy >= h ? 2 * h - 2 - iy : iy, ix = ix < 0 ? -ix : ix >= w ? 2 * w - 2 - ix : ix;
      if (how == 3) iy = MIN(MAX(iy, 0), h - 1), ix = MIN(MAX(ix, 0), w - 1);
      y->v[i] = inside || how != 1 ? x->v[(i / (ow * oh) * h + iy) * w + ix] : value;
    }
    return y ? @[ y ] : nil;
  };
}
static Step upsample(ApxPB p, NSString **wrong) {
  NSInteger by[2];
  int64_t mode = ApxPBInt(p, 5, 0), how = ApxPBInt(p, 6, 0);
  if (!two(p, 1, 1, by) || by[0] > 64 || by[1] > 64 || ApxPBFloats(p, 7).length || (mode && !how)) {
    if (mode && !how) apx_gap("CoreML: a bilinear upsample layer in the default mode: where it samples is not documented");
    return refuse(wrong, @"This Core ML does not run an upsample layer of this kind");
  }
  NSInteger fy = by[0], fx = by[1];
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
    ApxTensor *x = in[0];
    NSInteger b, c, plane, dims[kMostRank];
    if (!planes(x, &b, &c, &plane, why)) return nil;
    memcpy(dims, x->dims, sizeof dims);
    NSInteger h = dims[x->rank - 2], w = dims[x->rank - 1], oh = dims[x->rank - 2] *= fy, ow = dims[x->rank - 1] *= fx;
    ApxTensor *y = tensor(x->rank, dims, why);
    for (NSInteger i = 0; y && i < y->count; i++) {
      NSInteger oy = i / ow % oh, ox = i % ow;
      const float *from = x->v + i / (ow * oh) * plane;
      if (!mode) {
        y->v[i] = from[oy / fy * w + ox / fx];
        continue;
      }
      float sy = how == 1 ? (oh > 1 ? (float)(oy * (h - 1)) / (float)(oh - 1) : 0) : ((float)oy + 0.5f) / (float)fy - 0.5f, sx = how == 1 ? (ow > 1 ? (float)(ox * (w - 1)) / (float)(ow - 1) : 0) : ((float)ox + 0.5f) / (float)fx - 0.5f;
      sy = fminf(fmaxf(sy, 0), (float)(h - 1)), sx = fminf(fmaxf(sx, 0), (float)(w - 1));
      NSInteger y0 = (NSInteger)sy, x0 = (NSInteger)sx, y1 = MIN(y0 + 1, h - 1), x1 = MIN(x0 + 1, w - 1);
      float ty = sy - (float)y0, tx = sx - (float)x0;
      y->v[i] = (from[y0 * w + x0] * (1 - tx) + from[y0 * w + x1] * tx) * (1 - ty) + (from[y1 * w + x0] * (1 - tx) + from[y1 * w + x1] * tx) * ty;
    }
    return y ? @[ y ] : nil;
  };
}

// ---- A layer ----
#define X ((ApxTensor *)in[0])
#define STEP(expression) ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) { ApxTensor *y = expression; return y ? @[ y ] : nil; }
static Step normalize(uint32_t kind, ApxPB p, NSString **wrong) {
  float epsilon = small(p, kind == 170 ? 1 : kind == 160 ? 10 : 3, kind == 160 ? 1e-5f : 1e-6f);
  if (kind == 160) {
    NSInteger n = sized(p, 1, 0);
    BOOL own = ApxPBInt(p, 5, 0) != 0, single = ApxPBInt(p, 6, 0) != 0;
    if (own && !single) return refuse(wrong, @"This Core ML does not run a batch normalization that computes its mean over the batch");
    NSData *gamma = weights(ApxPBSub(p, 15), n, 1, NO, wrong), *beta = weights(ApxPBSub(p, 16), n, 1, NO, wrong);
    NSData *mean = own ? nil : weights(ApxPBSub(p, 17), n, 1, NO, wrong), *variance = own ? nil : weights(ApxPBSub(p, 18), n, 1, NO, wrong);
    if (!gamma || !beta || (!own && (!mean || !variance))) return nil;
    return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
      NSInteger b, c, plane;
      if (!planes(X, &b, &c, &plane, why)) return nil;
      if (c != n) return refuse(why, @"A batch normalization was given another number of channels than it takes");
      ApxTensor *y = like(X, why);
      for (NSInteger i = 0; y && i < b * c; i++) {
        const float *from = X->v + i * plane;
        double sum = 0, square = 0;
        if (own) for (NSInteger k = 0; k < plane; k++) sum += from[k];
        float m = own ? (float)(sum / plane) : ((const float *)mean.bytes)[i % c];
        if (own) for (NSInteger k = 0; k < plane; k++) square += (from[k] - m) * (from[k] - m);
        float s = ((const float *)gamma.bytes)[i % c] / sqrtf((own ? (float)(square / plane) : ((const float *)variance.bytes)[i % c]) + epsilon);
        for (NSInteger k = 0; k < plane; k++) y->v[i * plane + k] = (from[k] - m) * s + ((const float *)beta.bytes)[i % c];
      }
      return y ? @[ y ] : nil;
    };
  }
  BOOL across = kind == 170 || ApxPBInt(p, 1, 0), spread = kind == 170 || ApxPBInt(p, 2, 0);
  return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {  // 165 and 170
    NSInteger b, c, plane;
    if (!planes(X, &b, &c, &plane, why)) return nil;
    ApxTensor *y = like(X, why);
    NSInteger n = across ? c * plane : plane;
    for (NSInteger i = 0; y && i < X->count / n; i++) {
      const float *from = X->v + i * n;
      double sum = 0, square = 0;
      if (kind == 165) for (NSInteger k = 0; k < n; k++) sum += from[k];
      float m = (float)(sum / n);
      for (NSInteger k = 0; k < n; k++) square += (from[k] - m) * (from[k] - m);
      float s = spread ? 1 / sqrtf((float)(kind == 165 ? square / n : square) + epsilon) : 1;
      for (NSInteger k = 0; k < n; k++) y->v[i * n + k] = (from[k] - m) * s;
    }
    return y ? @[ y ] : nil;
  };
}
static unsigned axesOf(NSArray<NSNumber *> *axes, int rank, BOOL all, BOOL *ok) {
  unsigned mask = all ? (1u << rank) - 1 : 0;
  *ok = YES;
  for (NSNumber *a in all ? @[] : axes) {
    int i = axisOf(a.longLongValue, rank);
    if (i < 0) *ok = NO;
    else mask |= 1u << i;
  }
  return mask;
}
static ApxTensor *constant(ApxPB shape, uint32_t field, ApxPB data, int least, NSString **wrong) {
  NSArray<NSNumber *> *d = ApxPBNumbers(shape, field);
  NSInteger dims[kMostRank];
  if (d.count == 1 && least >= 3) d = @[ d[0], @1, @1 ];  // [C] goes with the channels, not with the width
  int before = MAX(0, least - (int)d.count);
  if (d.count > kMostRank || (int)d.count + before > kMostRank) return refuse(wrong, @"An array of the network has too many dimensions");
  for (int i = 0; i < before; i++) dims[i] = 1;
  for (NSUInteger i = 0; i < d.count; i++) dims[(NSUInteger)before + i] = d[i].integerValue;
  ApxTensor *t = tensor((int)d.count + before, dims, wrong);
  NSData *w = t ? weights(data, t->count, 1, NO, wrong) : nil;
  if (w) memcpy(t->v, w.bytes, w.length);
  return w ? t : nil;
}
static Step layer(uint32_t kind, ApxPB p, NSUInteger ins, NSUInteger outs, NSString **wrong) {
  One f = unary(kind, p);
  if (f) return STEP(each(X, f, why));
  Two g = binary(kind);
  if (g) {
    float alpha = (float)ApxPBReal(p, kind == 230 || kind == 231 || kind == 815 || kind == 820 ? 1 : 2, 0);
    if (ins == 1 && (kind == 230 || kind == 231 || (kind >= 815 && kind <= 832))) return STEP(each(X, ^float(float x) { return g(x, alpha); }, why));
    if (ins < 2) return refuse(wrong, @"A layer that puts arrays together has one");
    return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
      ApxTensor *y = X;
      for (NSUInteger i = 1; y && i < in.count; i++) y = combined(y, in[i], g, why);
      if (y && kind == 240) for (NSInteger i = 0; i < y->count; i++) y->v[i] /= (float)in.count;
      return y ? @[ y ] : nil;
    };
  }
  int64_t axis = ApxPBInt(p, 1, 0);
  NSArray<NSNumber *> *list = ApxPBNumbers(p, 1);
  switch (kind) {
    case 100: return convolution(p, wrong);
    case 120: return pooling(p, wrong);
    case 130: {
      NSData *a = nil, *b = nil;
      One act = activation(p, &a, &b, wrong);
      if (act) return STEP(each(X, act, why));
      if (!a) return nil;
      NSInteger an = (NSInteger)a.length / 4, bn = (NSInteger)b.length / 4;
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        NSInteger n, c, plane;
        if (!planes(X, &n, &c, &plane, why)) return nil;
        if ((an != 1 && an != c) || (b && bn != 1 && bn != c)) return refuse(why, @"An activation has not a parameter for each channel");
        ApxTensor *y = like(X, why);
        for (NSInteger i = 0; y && i < y->count; i++) {
          NSInteger at = i / plane % c;
          float x = X->v[i], alpha = ((const float *)a.bytes)[an == 1 ? 0 : at], beta = b ? ((const float *)b.bytes)[bn == 1 ? 0 : at] : 0;
          y->v[i] = b ? alpha * (beta * x > 20 ? beta * x : log1pf(expf(beta * x))) : x >= 0 ? x : alpha * x;
        }
        return y ? @[ y ] : nil;
      };
    }
    case 140: return inner(p, wrong);
    case 150: return embedding(p, NO, wrong);
    case 1040: return embedding(p, YES, wrong);
    case 160: case 165: case 170: return normalize(kind, p, wrong);
    case 175:
    case 950: return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
      int at = axisOf(kind == 175 ? -3 : axis, X->rank);
      ApxTensor *y = at < 0 ? refuse(why, @"A softmax has no such dimension") : shaped(X, X->rank, X->dims, why);
      if (y) soften(y, at);
      return y ? @[ y ] : nil;
    };
    case 180: {
      float alpha = (float)ApxPBReal(p, 1, 0), beta = (float)ApxPBReal(p, 2, 0), k = small(p, 4, 1);
      NSInteger size = MAX(sized(p, 3, 1), 1);
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        NSInteger b, c, plane;
        if (!planes(X, &b, &c, &plane, why)) return nil;
        ApxTensor *y = like(X, why);
        for (NSInteger i = 0; y && i < y->count; i++) {
          NSInteger at = i / plane % c;
          float sum = 0;
          for (NSInteger j = MAX(at - size / 2, 0); j <= MIN(at + size / 2, c - 1); j++) sum += X->v[i + (j - at) * plane] * X->v[i + (j - at) * plane];
          y->v[i] = X->v[i] / powf(k + alpha / (float)size * sum, beta);
        }
        return y ? @[ y ] : nil;
      };
    }
    case 190: {
      NSInteger e[4], at[2] = {0};
      NSData *offset = ApxPBInts(p, 5);
      if (!edges(ApxPBSub(p, 1), e)) return refuse(wrong, @"A crop layer has sizes that do not go together");
      if (offset.length == 16) for (int i = 0; i < 2; i++) at[i] = (NSInteger)MIN(MAX(((const int64_t *)offset.bytes)[i], 0), 1 << 26);
      NSInteger top = e[0], bottom = e[1], left = e[2], right = e[3], y0 = at[0], x0 = at[1];
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        int r = X->rank;
        ApxTensor *like = in.count > 1 ? in[1] : nil;
        if (r < 3 || (like && like->rank != r)) return refuse(why, @"A crop layer wants arrays of the same number of dimensions");
        NSInteger h = X->dims[r - 2], w = X->dims[r - 1];
        ApxTensor *y = cut(X, r - 2, like ? y0 : top, 1, like ? like->dims[r - 2] : h - top - bottom, why);
        y = y ? cut(y, r - 1, like ? x0 : left, 1, like ? like->dims[r - 1] : w - left - right, why) : nil;
        return y ? @[ y ] : nil;
      };
    }
    case 200: return padding(p, wrong);
    case 210: return upsample(p, wrong);
    case 245:
    case 250: {
      BOOL scales = kind == 245;
      ApxTensor *a = constant(p, 1, ApxPBSub(p, 2), 3, wrong), *b = a && scales && ApxPBInt(p, 3, 0) ? constant(p, 4, ApxPBSub(p, 5), 3, wrong) : nil;
      if (!a || (scales && ApxPBInt(p, 3, 0) && !b)) return nil;
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        ApxTensor *y = combined(X, a, scales ? times : plus, why);
        if (y && b) y = combined(y, b, plus, why);
        return y ? @[ y ] : nil;
      };
    }
    case 270: {
      BOOL cosine = ApxPBInt(p, 1, 0) != 0;
      if (ins != 2) return refuse(wrong, @"A dot product takes two arrays");
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        ApxTensor *a = X, *b = in[1];
        if (a->rank < 3) return refuse(why, @"A layer wants an array of at least three dimensions");
        unsigned c = 1u << (a->rank - 3);
        ApxTensor *all = combined(a, b, times, why), *y = all ? reduced(all, c, kSum, YES, 0, why) : nil;
        if (y && cosine) {
          ApxTensor *x1 = reduced(a, c, kL2, YES, 0, why), *x2 = reduced(b, c, kL2, YES, 0, why), *both = x1 && x2 ? combined(x1, x2, times, why) : nil;
          y = both ? combined(y, both, over, why) : nil;
        }
        return y ? @[ y ] : nil;
      };
    }
    case 280: {
      int64_t mode = ApxPBInt(p, 1, 0), which = ApxPBInt(p, 3, 0);
      double epsilon = small(p, 2, 1e-6f);
      if (mode < 0 || mode > 9 || which < 0 || which > 4 || (mode == 9 && which < 2)) return refuse(wrong, @"A reduce layer is of no known kind");
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        static const unsigned masks[] = {7, 3, 4, 2, 1};  // of W, H and C, from the last dimension
        unsigned axes = 0;
        for (int i = 0; i < 3; i++) if (masks[which] >> i & 1) {
          if (i >= X->rank) return refuse(why, @"A reduce layer was given an array of too few dimensions");
          axes |= 1u << (X->rank - 1 - i);
        }
        ApxTensor *y = reduced(X, axes, (Reduce)mode, YES, epsilon, why);
        return y ? @[ y ] : nil;
      };
    }
    case 1250: case 1255: case 1260: case 1265: case 1270: case 1275: case 1280: case 1285: case 1290: case 1295: {
      static const Reduce how[] = {kL1, kL2, kMax, kMin, kSum, kProduct, kMean, kLogSum, kSumSquare, kLogSumExp};
      Reduce r = how[(kind - 1250) / 5];
      BOOL keep = ApxPBInt(p, 2, 0) != 0, all = ApxPBInt(p, 3, 0) != 0;
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        BOOL ok;
        unsigned axes = axesOf(list, X->rank, all, &ok);
        ApxTensor *y = ok ? reduced(X, axes, r, keep, 0, why) : refuse(why, @"A reduce layer has no such dimension");
        return y ? @[ y ] : nil;
      };
    }
    case 1020:
    case 1025: {
      BOOL gone = ApxPBInt(p, 2, 0) != 0;
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        int at = axisOf(axis, X->rank);
        ApxTensor *y = at < 0 ? refuse(why, @"There is no such dimension") : reduced(X, 1u << at, kind == 1025 ? kArgMax : kArgMin, !gone, 0, why);
        return y ? @[ y ] : nil;
      };
    }
    case 290:
    case 1070: {
      ApxTensor *t = constant(p, 1, ApxPBSub(p, 2), kind == 290 ? 5 : 0, wrong);
      return t ? ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) { return @[ t ]; } : nil;
    }
    case 300: {
      BOOL lastFirst = ApxPBInt(p, 2, 0) == 1;
      if (list.count != 3 && list.count != 4) return refuse(wrong, @"A reshape layer wants three or four sizes");

      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        ApxTensor *x = X;
        if (x->rank < 3) return refuse(why, @"A layer wants an array of at least three dimensions");
        NSMutableArray *to = [list mutableCopy];
        if (list.count == 3) [to insertObject:@(product(x->dims, 0, x->rank - 3)) atIndex:0];
        [to insertObject:@1 atIndex:1];  // [Seq, 1, C, H, W]
        if (!lastFirst) return (x = reshaped(x, to, NO, why)) ? @[ x ] : nil;
        int64_t order[kMostRank];
        for (int i = 0; i < x->rank; i++) order[i] = i;
        order[x->rank - 3] = -2, order[x->rank - 2] = -1, order[x->rank - 1] = x->rank - 3;
        x = turned(x, order, why);
        x = x ? reshaped(x, @[ to[0], @1, to[3], to[4], to[2] ], NO, why) : nil;
        x = x ? turned(x, (int64_t[]){0, 1, 4, 2, 3}, why) : nil;
        return x ? @[ x ] : nil;
      };
    }
    case 301: return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
      ApxTensor *x = X;
      NSInteger b, c, plane, dims[kMostRank];
      if (!planes(x, &b, &c, &plane, why)) return nil;
      memcpy(dims, x->dims, sizeof dims);
      dims[x->rank - 3] = c * plane, dims[x->rank - 2] = dims[x->rank - 1] = 1;
      if (axis == 1) {
        int64_t order[kMostRank];
        for (int i = 0; i < x->rank; i++) order[i] = i;
        order[x->rank - 3] = -2, order[x->rank - 2] = -1, order[x->rank - 1] = x->rank - 3;
        if (!(x = turned(x, order, why))) return nil;
      }
      return (x = shaped(x, x->rank, dims, why)) ? @[ x ] : nil;
    };
    case 310: {
      if (list.count && list.count != 4) return refuse(wrong, @"A permute layer wants four dimensions");
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        if (X->rank != 5) return refuse(why, @"A permute layer wants an array of five dimensions");
        int64_t order[5] = {0, 1, 2, 3, 4};
        static const int64_t place[] = {0, 2, 3, 4};  // of Seq, C, H and W: the batch stays
        for (NSUInteger i = 0; i < list.count; i++) order[place[i]] = list[i].unsignedLongValue < 4 ? place[list[i].unsignedLongValue] : 1;
        ApxTensor *y = turned(X, order, why);
        return y ? @[ y ] : nil;
      };
    }
    case 320: axis = ApxPBInt(p, 100, 0) ? -5 : -3;  // fall through
    case 980: {
      BOOL mixed = kind == 980 && ApxPBInt(p, 2, 0) != 0;
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        ApxTensor *y = joined(in, axis, why);
        if (!y || !mixed) return y ? @[ y ] : nil;
        // Interleaved: the first of each, then the second of each.
        int at = axisOf(axis, y->rank);
        NSInteger n = X->dims[at], count = (NSInteger)in.count, inner = product(y->dims, at + 1, y->rank), outer = product(y->dims, 0, at);
        ApxTensor *z = y->dims[at] == n * count ? like(y, why) : refuse(why, @"Only arrays of the same shape can be interleaved");
        for (NSInteger o = 0; z && o < outer; o++)
          for (NSInteger i = 0; i < n * count; i++) memcpy(z->v + (o * n * count + i) * inner, y->v + (o * n * count + i % count * n + i / count) * inner, (size_t)inner * sizeof(float));
        return z ? @[ z ] : nil;
      };
    }
    case 330: return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) { return (int64_t)n == axis ? split(X, -3, n, nil, why) : refuse(why, @"A split layer has another number of outputs"); };
    case 975: {
      NSArray *sizes = ApxPBNumbers(p, 3);
      if (sizes.count && sizes.count != outs) return refuse(wrong, @"A split layer has another number of outputs");
      return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) { return split(X, axis, n, sizes, why); };
    }
    case 340: {
      if (!axis) axis = 1;
      if (axis < 1 || axis > 4096) return refuse(wrong, @"A layer repeats its input no number of times");
      return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
        NSMutableArray *all = [NSMutableArray array];
        for (int64_t i = 0; i < axis; i++) [all addObject:X];
        ApxTensor *y = X->rank == 5 ? joined(all, 0, why) : refuse(why, @"A layer that repeats wants an array of five dimensions");
        return y ? @[ y ] : nil;
      };
    }
    case 350: {
      int64_t from = ApxPBInt(p, 1, 0), to = ApxPBInt(p, 2, 0), step = MIN(MAX(ApxPBInt(p, 3, 1), 1), 1 << 26), which = ApxPBInt(p, 4, 0);
      if (which < 0 || which > 2) return refuse(wrong, @"A slice layer has no such dimension");
      return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
        int at = axisOf(which - 3, X->rank);
        if (at < 0) return refuse(why, @"A slice layer has no such dimension");
        NSInteger size = X->dims[at], a = (NSInteger)(from < 0 ? MAX(from + size, 0) : MIN(from, size)), b = (NSInteger)(to < 0 ? to + size : MIN(to, size));
        ApxTensor *y = cut(X, at, a, (NSInteger)step, b > a ? (b - a + (NSInteger)step - 1) / (NSInteger)step : 0, why);
        return y ? @[ y ] : nil;
      };
    }
    case 995: {
      NSArray<NSNumber *> *begins = list, *beginMasks = ApxPBNumbers(p, 2), *ends = ApxPBNumbers(p, 3), *endMasks = ApxPBNumbers(p, 4), *strides = ApxPBNumbers(p, 5), *squeeze = ApxPBNumbers(p, 6);
      NSUInteger r = begins.count;
      if (beginMasks.count != r || ends.count != r || endMasks.count != r || strides.count != r || (squeeze.count && squeeze.count != r)) return refuse(wrong, @"A slice has not a value for each dimension");
      return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
        ApxTensor *y = X;
        if ((NSUInteger)y->rank != r) return refuse(why, @"A slice has not a value for each dimension");
        NSInteger left[kMostRank];
        int kept = 0;
        for (NSUInteger i = 0; y && i < r; i++) {
          NSInteger size = y->dims[i], step = strides[i].integerValue, a = begins[i].integerValue, b = ends[i].integerValue, count;
          if (a < 0) a += size;
          if (b < 0) b += size;
          if (squeeze.count && squeeze[i].boolValue) step = 1, count = 1;
          else {
            if (!step || step > 1 << 26 || step < -(1 << 26)) return refuse(why, @"A slice has a step of nothing");
            if (beginMasks[i].boolValue) a = step > 0 ? 0 : size - 1;
            if (endMasks[i].boolValue) b = step > 0 ? size : -1;
            a = MIN(MAX(a, 0), size - (step < 0)), b = MIN(MAX(b, -1), size);
            count = step > 0 ? (b - a + step - 1) / step : (a - b - step - 1) / -step;
            left[kept++] = count;
          }
          y = cut(y, (int)i, a, step, count, why);
        }
        if (!kept) left[kept++] = 1;
        y = y ? shaped(y, kept, left, why) : nil;
        return y ? @[ y ] : nil;
      };
    }
    case 400: case 410: case 420: case 430: return recurrent(kind, p, wrong);
    case 925: return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
      int at = axisOf(axis, X->rank + 1);
      NSMutableArray *all = [NSMutableArray array];
      if (at < 0 || X->rank >= kMostRank) return refuse(why, @"Arrays cannot be stacked along this dimension");
      for (ApxTensor *t in in) {
        NSInteger dims[kMostRank];
        if (t->rank != X->rank) return refuse(why, @"Arrays of different shapes cannot be put together");
        for (int i = 0; i <= t->rank; i++) dims[i] = i == at ? 1 : t->dims[i - (i > at)];
        ApxTensor *one = shaped(t, t->rank + 1, dims, why);
        if (!one) return nil;
        [all addObject:one];
      }
      ApxTensor *y = joined(all, at, why);
      return y ? @[ y ] : nil;
    };
    case 930: {
      if (ins != 2) return refuse(wrong, @"A gather layer takes two arrays");
      return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
        ApxTensor *x = X, *at = in[1];
        int along = axisOf(axis, x->rank), rank = x->rank - 1 + at->rank;
        NSInteger dims[kMostRank];
        if (along < 0 || rank > kMostRank) return refuse(why, @"A gather layer has no such dimension");
        memcpy(dims, x->dims, (size_t)along * sizeof *dims);
        memcpy(dims + along, at->dims, (size_t)at->rank * sizeof *dims);
        memcpy(dims + along + at->rank, x->dims + along + 1, (size_t)(x->rank - along - 1) * sizeof *dims);
        ApxTensor *y = tensor(rank, dims, why);
        NSInteger outer = product(x->dims, 0, along), run = product(x->dims, along + 1, x->rank), size = x->dims[along];
        for (NSInteger o = 0; y && o < outer; o++)
          for (NSInteger i = 0; i < at->count; i++) {
            float which = at->v[i] < 0 ? at->v[i] + (float)size : at->v[i];
            if (!(which >= 0 && which < size)) return refuse(why, @"A gather layer was given a place that is none");
            memcpy(y->v + (o * at->count + i) * run, x->v + (o * size + (NSInteger)which) * run, (size_t)run * sizeof(float));
          }
        return y ? @[ y ] : nil;
      };
    }
    case 985: return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
      int64_t order[kMostRank];
      if ((int)list.count != X->rank) return refuse(why, @"A transpose has not a value for each dimension");
      for (NSUInteger i = 0; i < list.count; i++) order[i] = list[i].longLongValue;
      ApxTensor *y = turned(X, order, why);
      return y ? @[ y ] : nil;
    };
    case 1045: return matmul(p, wrong);
    case 1120:
    case 1125: {
      BOOL every = ApxPBInt(p, 2, 0) != 0;
      return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
        int rank = X->rank, to = 0, from = 0, full = rank + (int)list.count;
        NSInteger dims[kMostRank];
        BOOL ok;
        if (kind == 1125) {
          unsigned added = full <= kMostRank ? axesOf(list, full, NO, &ok) : 0;
          if (full > kMostRank || !ok || __builtin_popcount(added) != (int)list.count) return refuse(why, @"An array cannot be widened so");
          for (int i = 0; i < full; i++) dims[to++] = added >> i & 1 ? 1 : X->dims[from++];
        } else {
          unsigned gone = axesOf(list, rank, NO, &ok);
          for (int i = 0; i < rank; i++) {
            if (gone >> i & 1 && !every && X->dims[i] != 1) ok = NO;
            if (every ? X->dims[i] != 1 : !(gone >> i & 1)) dims[to++] = X->dims[i];
          }
          if (!ok && !every) return refuse(why, @"A dimension that is not 1 cannot be taken away");
          if (!to) dims[to++] = 1;
        }
        ApxTensor *y = shaped(X, to, dims, why);
        return y ? @[ y ] : nil;
      };
    }
    case 1130: return ^NSArray *(NSArray *in, NSUInteger n, NSString **why) {
      int at = axis == X->rank ? X->rank : axisOf(axis, X->rank);
      if (at < 0) return refuse(why, @"There is no such dimension");
      ApxTensor *y = shaped(X, 2, (NSInteger[]){product(X->dims, 0, at), product(X->dims, at, X->rank)}, why);
      return y ? @[ y ] : nil;
    };
    case 1140:
    case 1150: return STEP(reshaped(X, list, kind == 1150, why));
    case 1350: {
      NSInteger n = 1;
      for (NSNumber *d in list) if (d.integerValue < 1 || __builtin_mul_overflow(n, d.integerValue, &n)) n = 0;
      NSData *gamma = weights(ApxPBSub(p, 3), n, 1, NO, wrong), *beta = weights(ApxPBSub(p, 4), n, 1, NO, wrong);
      float epsilon = (float)ApxPBReal(p, 2, 0);
      if (!gamma || !beta) return nil;
      return ^NSArray *(NSArray *in, NSUInteger outs, NSString **why) {
        ApxTensor *y = like(X, why);
        for (NSUInteger i = 0; i < list.count; i++) if ((int)list.count > X->rank || X->dims[X->rank - (int)list.count + (int)i] != list[i].integerValue) return refuse(why, @"A layer normalization was given another shape than it takes");
        for (NSInteger o = 0; y && o < X->count / n; o++) {
          const float *x = X->v + o * n;
          double sum = 0, square = 0;
          for (NSInteger i = 0; i < n; i++) sum += x[i];
          double m = sum / n;
          for (NSInteger i = 0; i < n; i++) square += (x[i] - m) * (x[i] - m);
          float s = 1 / sqrtf((float)(square / n) + epsilon);
          for (NSInteger i = 0; i < n; i++) y->v[o * n + i] = ((const float *)gamma.bytes)[i] * (x[i] - (float)m) * s + ((const float *)beta.bytes)[i];
        }
        return y ? @[ y ] : nil;
      };
    }
  }
  apx_gap([NSString stringWithFormat:@"CoreML: a network's layer of kind %u does not run", kind].UTF8String);
  return refuse(wrong, [NSString stringWithFormat:@"This Core ML does not run layers of the kind %u", kind]);
}

// ---- What goes in and out ----
static ApxTensor *pixels(CVPixelBufferRef b, int64_t space, BOOL four, ApxPB prepare, NSString *name, NSString **why) {
  OSType format = CVPixelBufferGetPixelFormatType(b);
  BOOL grey = space == 10 || space == 40;
  if (grey ? format != kCVPixelFormatType_OneComponent8 && format != kCVPixelFormatType_OneComponent16Half : format != kCVPixelFormatType_32BGRA && format != kCVPixelFormatType_32ARGB) return refuse(why, [NSString stringWithFormat:@"The image %@ has another pixel format than the model takes", name]);
  NSInteger w = (NSInteger)CVPixelBufferGetWidth(b), h = (NSInteger)CVPixelBufferGetHeight(b), c = grey ? 1 : 3;
  ApxTensor *t = tensor(four ? 4 : 5, four ? (NSInteger[]){1, c, h, w} : (NSInteger[]){1, 1, c, h, w}, why);
  if (!t) return nil;
  CVPixelBufferLockBaseAddress(b, kCVPixelBufferLock_ReadOnly);
  const uint8_t *base = CVPixelBufferGetBaseAddress(b);
  size_t row = CVPixelBufferGetBytesPerRow(b);
  BOOL alphaFirst = format == kCVPixelFormatType_32ARGB, half = format == kCVPixelFormatType_OneComponent16Half;
  for (NSInteger i = 0; half && i < t->count; i++) t->v[i] = ((const __fp16 *)(const void *)(base + (size_t)(i / w) * row))[i % w];
  for (NSInteger k = 0; k < c && !half; k++) {
    NSInteger red = alphaFirst ? 1 : 2, blue = alphaFirst ? 3 : 0, green = alphaFirst ? 2 : 1, at = grey ? 0 : k == 1 ? green : (k == 0) == (space == 30) ? blue : red;
    for (NSInteger y = 0; y < h; y++) for (NSInteger x = 0; x < w; x++) t->v[(k * h + y) * w + x] = base[(size_t)y * row + (size_t)(x * (grey ? 1 : 4) + at)];
  }
  CVPixelBufferUnlockBaseAddress(b, kCVPixelBufferLock_ReadOnly);
  for (ApxPBField f; ApxPBNext(&prepare, &f);) {  // the preprocessing with this image's name, or with none
    NSString *whose = f.field == 2 ? ApxPBText(f.bytes, 1) : nil;
    if (f.field != 2 || (whose.length && ![whose isEqual:name])) continue;
    ApxPB scaler;
    NSData *mean = ApxPBFloats(ApxPBSub(f.bytes, 11), 1);
    if (ApxPBHas(f.bytes, 10, &scaler)) {
      float s = (float)ApxPBReal(scaler, 10, 1), add[3] = {(float)ApxPBReal(scaler, grey ? 30 : space == 30 ? 20 : 22, 0), (float)ApxPBReal(scaler, 21, 0), (float)ApxPBReal(scaler, space == 30 ? 22 : 20, 0)};
      for (NSInteger i = 0; i < t->count; i++) t->v[i] = t->v[i] * s + add[i / (w * h)];
    } else if ((NSInteger)mean.length / 4 == t->count) for (NSInteger i = 0; i < t->count; i++) t->v[i] -= ((const float *)mean.bytes)[i];
  }
  return t;
}
static ApxTensor *entering(MLFeatureDescription *f, MLFeatureValue *v, BOOL exact, BOOL four, ApxPB prepare, NSString **why) {
  if (v.type == MLFeatureTypeImage && (!f.imageConstraint || !v.imageBufferValue)) return refuse(why, [f.name stringByAppendingString:@" is a picture, and the network does not take one there"]);
  if (v.type == MLFeatureTypeImage) return pixels(v.imageBufferValue, f.imageConstraint->_space, four, prepare, f.name, why);
  NSInteger dims[kMostRank] = {1, 1, 1, 1, 1, 1};
  MLMultiArray *a = v.multiArrayValue;
  if (!a) {
    ApxTensor *t = tensor(exact ? 1 : 5, dims, why);
    if (v.type != MLFeatureTypeDouble && v.type != MLFeatureTypeInt64) return refuse(why, @"A network takes arrays, images and numbers");
    if (t) t->v[0] = v.type == MLFeatureTypeDouble ? (float)v.doubleValue : (float)v.int64Value;
    return t;
  }
  NSUInteger n = a.shape.count, usual = f.multiArrayConstraint.shape.count;
  if (n > (exact ? kMostRank : 5)) return refuse(why, @"An array of the network has too many dimensions");
  // [C], [C, H, W], or either with a sequence and a batch before.
  NSUInteger from = exact ? 0 : n == 1 ? 2 : n == 3 ? (usual == 1 ? 0 : 2) : 5 - n;
  for (NSUInteger i = 0; i < n; i++) dims[from + i] = a.shape[i].integerValue;
  ApxTensor *t = tensor(exact ? (int)n : 5, dims, why);
  if (t) ApxMLEach(a, ^(NSInteger i, void *at) { t->v[i] = (float)ApxMLGet(at, a.dataType); });
  return t;
}
static MLFeatureValue *leaving(MLFeatureDescription *f, ApxTensor *t, BOOL exact, NSString **why) {
  if (f.type == MLFeatureTypeInt64) return [MLFeatureValue featureValueWithInt64:llroundf(t->v[0])];
  if (f.type == MLFeatureTypeDouble) return [MLFeatureValue featureValueWithDouble:t->v[0]];
  NSMutableArray<NSNumber *> *shape = [NSMutableArray array];
  for (int i = 0; i < t->rank; i++) [shape addObject:@(t->dims[i])];
  if (f.type == MLFeatureTypeImage) {
    NSInteger b, c, plane, w = t->rank ? t->dims[t->rank - 1] : 0;
    OSType format = f.imageConstraint.pixelFormatType;
    BOOL half = format == kCVPixelFormatType_OneComponent16Half, grey = half || format == kCVPixelFormatType_OneComponent8;
    CVPixelBufferRef buffer = NULL;
    if (!planes(t, &b, &c, &plane, why)) return nil;
    if (b != 1 || c != (grey ? 1 : 3) || w > 16384 || plane / w > 16384 || CVPixelBufferCreate(NULL, (size_t)w, (size_t)(plane / w), format, NULL, &buffer))
      return refuse(why, [NSString stringWithFormat:@"The output %@ is no picture", f.name]);
    CVPixelBufferLockBaseAddress(buffer, 0);
    uint8_t *base = CVPixelBufferGetBaseAddress(buffer);
    size_t row = CVPixelBufferGetBytesPerRow(buffer);
    BOOL blueFirst = f.imageConstraint->_space == 30;
    for (NSInteger i = 0; i < plane; i++) {
      uint8_t *p = base + (size_t)(i / w) * row + (size_t)(i % w) * (half ? 2 : grey ? 1 : 4);
      if (half) {
        *(__fp16 *)(void *)p = (__fp16)t->v[i];
        continue;
      }
      for (NSInteger k = 0; k < c; k++) p[grey ? 0 : blueFirst ? k : 2 - k] = (uint8_t)lrintf(fminf(fmaxf(t->v[k * plane + i], 0), 255));
      if (!grey) p[3] = 255;
    }
    CVPixelBufferUnlockBaseAddress(buffer, 0);
    MLFeatureValue *v = [MLFeatureValue featureValueWithPixelBuffer:buffer];
    CVPixelBufferRelease(buffer);
    return v;
  }
  NSInteger want = f.multiArrayConstraint.shape.count ? 1 : 0;
  for (NSNumber *d in f.multiArrayConstraint.shape) if (__builtin_mul_overflow(want, d.integerValue, &want)) want = 0;
  if (want == t->count) shape = [f.multiArrayConstraint.shape mutableCopy];
  else if (!exact && t->rank == 5) {  // a legacy shape: [C] or [C, H, W], and the sequence and the batch when there are any
    if (shape[3].integerValue == 1 && shape[4].integerValue == 1) [shape removeObjectsInRange:NSMakeRange(3, 2)];
    if (shape[0].integerValue == 1 && shape[1].integerValue == 1) [shape removeObjectsInRange:NSMakeRange(0, 2)];
  }
  MLMultiArrayDataType type = f.multiArrayConstraint.dataType;
  MLMultiArray *a = [[MLMultiArray alloc] initWithShape:shape dataType:type error:NULL];
  if (!a) return refuse(why, @"There is not enough memory for the network");
  int size = ApxMLSize(type);
  for (NSInteger i = 0; i < t->count; i++) ApxMLPut((char *)a.dataPointer + i * size, type, t->v[i]);
  return [MLFeatureValue featureValueWithMultiArray:a];
}

@interface ApxLayer : NSObject {
@public
  Step step;
  NSArray<NSString *> *ins, *outs, *done;  // done: what no later layer reads
  BOOL loose;                              // an input may be missing
}
@end
@implementation ApxLayer
@end

ApxMLRun ApxMLMakeNetwork(uint32_t kind, ApxPB m, MLModelDescription *d, NSString **wrong) {
  NSMutableArray<ApxLayer *> *layers = [NSMutableArray array];
  for (ApxPB all = m, *at = &all; at; at = NULL)
    for (ApxPBField f; ApxPBNext(at, &f);) {
      if (f.field != 1 || f.wire != 2) continue;
      ApxLayer *l = [ApxLayer new];
      ApxPB fields = f.bytes, params = {0};
      uint32_t which = 0;
      for (ApxPBField g; ApxPBNext(&fields, &g);) if (g.field >= 100 && g.wire == 2) which = g.field, params = g.bytes;
      l->ins = ApxPBTexts(f.bytes, 2), l->outs = ApxPBTexts(f.bytes, 3);
      l->loose = which >= 400 && which <= 430;
      if (!l->outs.count || (!l->ins.count && which != 290 && which != 1070)) return refuse(wrong, @"A layer has no input or no output");
      if (!(l->step = layer(which, params, l->ins.count, l->outs.count, wrong))) {
        *wrong = [NSString stringWithFormat:@"%@ (layer %@)", *wrong ?: @"A layer does not run", ApxPBText(f.bytes, 1) ?: @""];
        return nil;
      }
      [layers addObject:l];
    }
  NSArray *labels = kind == 403 ? ApxMLLabels(m) : nil;
  NSString *chances = kind == 403 ? ApxPBText(m, 200) : nil;
  if (!layers.count || (kind == 403 && !labels.count)) return refuse(wrong, @"A network has no layers, or a classifier no classes");
  NSString *last = layers.lastObject->outs.lastObject;
  if (!chances.length) chances = last;  // UNDOCUMENTED: a classifier that does not name the output with its chances has them in the last one
  NSMutableSet *read = [NSMutableSet setWithArray:[d._apxOutputs valueForKey:@"name"]];
  [read addObjectsFromArray:@[ chances, last ]];
  for (ApxLayer *l in layers.reverseObjectEnumerator) {
    NSMutableArray *done = [NSMutableArray array];
    for (NSString *n in [l->ins arrayByAddingObjectsFromArray:l->outs]) if (![read containsObject:n]) [done addObject:n], [read addObject:n];
    l->done = done;
  }
  BOOL exact = ApxPBInt(m, 5, 0) == 1, four = ApxPBInt(m, 6, 0) == 1;
  return ^ApxMLFeatures *(ApxMLFeatures *in, NSString **why) {
    NSMutableDictionary<NSString *, ApxTensor *> *blobs = [NSMutableDictionary dictionary];
    *why = nil;
    for (MLFeatureDescription *f in d._apxInputs) {
      MLFeatureValue *v = in[f.name];
      if (!v || v.undefined) continue;
      ApxTensor *t = entering(f, v, exact, four, m, why);
      if (!t) return nil;
      blobs[f.name] = t;
    }
    for (ApxLayer *l in layers) {
      @autoreleasepool {
        NSMutableArray *given = [NSMutableArray array];
        NSString *problem;
        for (NSString *n in l->ins) {
          if (!blobs[n] && (!l->loose || !given.count)) problem = [NSString stringWithFormat:@"No layer makes %@", n];
          [given addObject:blobs[n] ?: (id)NSNull.null];
        }
        NSArray *made = problem ? nil : l->step(given, l->outs.count, &problem);
        if (!made || made.count < l->outs.count) {
          *why = problem ?: @"A layer did not make all of its outputs";
          return nil;
        }
        for (NSUInteger i = 0; i < l->outs.count; i++) blobs[l->outs[i]] = made[i];
        [blobs removeObjectsForKeys:l->done];
      }
    }
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    if (labels) {
      ApxTensor *t = blobs[chances];
      if (!t || t->count != (NSInteger)labels.count) return refuse(why, @"The network does not make a chance for each class");
      NSMutableData *p = [NSMutableData dataWithLength:labels.count * 8];
      for (NSInteger i = 0; i < t->count; i++) ((double *)p.mutableBytes)[i] = t->v[i];
      [out addEntriesFromDictionary:ApxMLClassified(d, labels, p.bytes)];
    }
    for (MLFeatureDescription *f in d._apxOutputs) {
      ApxTensor *t = blobs[f.name] ?: kind == 303 ? blobs[last] : nil;
      if (out[f.name] || !t) continue;
      MLFeatureValue *v = leaving(f, t, exact, why);
      if (!v) return nil;
      out[f.name] = v;
    }
    return out;
  };
}
