#import "ML_Private.h"

static BOOL varint(ApxPB *m, uint64_t *v) {
  *v = 0;
  for (int shift = 0; shift < 64 && m->at < m->end; shift += 7) {
    uint8_t b = *m->at++;
    *v |= (uint64_t)(b & 127) << shift;
    if (b < 128) return YES;
  }
  return NO;
}
BOOL ApxPBNext(ApxPB *m, ApxPBField *f) {
  uint64_t key, n = 0;
  *f = (ApxPBField){0};
  if (m->at >= m->end || !varint(m, &key) || key >> 3 > UINT32_MAX) goto bad;
  f->field = (uint32_t)(key >> 3);
  f->wire = key & 7;
  switch (f->wire) {
    case 0:
      if (!varint(m, &f->number)) goto bad;
      return YES;
    case 1:
    case 5:
      n = f->wire == 1 ? 8 : 4;
      if ((uint64_t)(m->end - m->at) < n) goto bad;
      memcpy(&f->number, m->at, n);
      break;
    case 2:
      if (!varint(m, &n) || (uint64_t)(m->end - m->at) < n) goto bad;
      break;
    default: goto bad;
  }
  f->bytes = (ApxPB){m->at, m->at + n};
  m->at += n;
  return YES;
bad:
  m->at = m->end;
  return NO;
}
static BOOL last(ApxPB m, uint32_t field, ApxPBField *found) {
  BOOL has = NO;
  for (ApxPBField f; ApxPBNext(&m, &f);) if (f.field == field) *found = f, has = YES;
  return has;
}
BOOL ApxPBHas(ApxPB m, uint32_t field, ApxPB *sub) {
  ApxPBField f;
  if (!last(m, field, &f)) return NO;
  if (sub) *sub = f.bytes;
  return YES;
}
ApxPB ApxPBSub(ApxPB m, uint32_t field) {
  ApxPB sub = {0};
  ApxPBHas(m, field, &sub);
  return sub;
}
int64_t ApxPBInt(ApxPB m, uint32_t field, int64_t none) {
  ApxPBField f;
  return last(m, field, &f) && f.wire == 0 ? (int64_t)f.number : none;
}
static double real(int wire, uint64_t bits) {
  float s;
  double d;
  uint32_t low = (uint32_t)bits;
  memcpy(&s, &low, 4);
  memcpy(&d, &bits, 8);
  return wire == 5 ? s : d;
}
double ApxPBReal(ApxPB m, uint32_t field, double none) {
  ApxPBField f;
  return last(m, field, &f) && (f.wire == 1 || f.wire == 5) ? real(f.wire, f.number) : none;
}
static NSString *text(ApxPB b) { return [[NSString alloc] initWithBytes:b.at ?: (const uint8_t *)"" length:(NSUInteger)(b.end - b.at) encoding:NSUTF8StringEncoding]; }
NSString *ApxPBText(ApxPB m, uint32_t field) {
  ApxPBField f;
  return last(m, field, &f) && f.wire == 2 ? text(f.bytes) : nil;
}
NSArray<NSString *> *ApxPBTexts(ApxPB m, uint32_t field) {
  NSMutableArray *all = [NSMutableArray array];
  for (ApxPBField f; ApxPBNext(&m, &f);) if (f.field == field && f.wire == 2) [all addObject:text(f.bytes) ?: @""];
  return all;
}
static NSData *fixed(ApxPB m, uint32_t field, size_t size) {  // packed, or one by one
  NSMutableData *all = [NSMutableData data];
  for (ApxPBField f; ApxPBNext(&m, &f);)
    if (f.field == field && f.wire != 0) [all appendBytes:f.bytes.at length:(NSUInteger)(f.bytes.end - f.bytes.at) / size * size];
  return all;
}
NSData *ApxPBFloats(ApxPB m, uint32_t field) { return fixed(m, field, sizeof(float)); }
NSData *ApxPBDoubles(ApxPB m, uint32_t field) { return fixed(m, field, sizeof(double)); }
NSData *ApxPBInts(ApxPB m, uint32_t field) {
  NSMutableData *all = [NSMutableData data];
  for (ApxPBField f; ApxPBNext(&m, &f);) {
    if (f.field != field) continue;
    if (f.wire == 0) [all appendBytes:&f.number length:8];
    for (uint64_t v; f.wire == 2 && f.bytes.at < f.bytes.end && varint(&f.bytes, &v);) [all appendBytes:&v length:8];
  }
  return all;
}
NSArray<NSNumber *> *ApxPBNumbers(ApxPB m, uint32_t field) {
  NSData *d = ApxPBInts(m, field);
  const int64_t *v = d.bytes;
  NSMutableArray *all = [NSMutableArray array];
  for (NSUInteger i = 0; i < d.length / 8; i++) [all addObject:@(v[i])];
  return all;
}
NSArray *ApxMLLabels(ApxPB m) {
  ApxPB names;
  if (ApxPBHas(m, 100, &names)) return ApxPBTexts(names, 1);
  return ApxPBHas(m, 101, &names) ? ApxPBNumbers(names, 1) : nil;
}
