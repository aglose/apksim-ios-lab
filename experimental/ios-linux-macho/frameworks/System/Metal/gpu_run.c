// Runs the programs of gpu.h. Lanes that go different ways are kept apart by the number of the block that each wants next: the lowest such block
// runs first, with those lanes only, so that they meet again where the ways join. Blocks therefore stand in the order of the source.
#include <float.h>
#include <math.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "gpu.h"
#pragma clang diagnostic ignored "-Wpass-failed"  // some of the loops stay loops, which one depends on the processor

static inline uint32_t reversed(uint32_t v) { return __builtin_bitreverse32(v); }
static inline uint32_t sdiv(uint32_t a, uint32_t b) { return !b ? 0 : b == ~0u ? -a : (uint32_t)((int32_t)a / (int32_t)b); }
static inline uint32_t srem(uint32_t a, uint32_t b) { return !b || b == ~0u ? 0 : (uint32_t)((int32_t)a % (int32_t)b); }

// ---- Building ----
GxProgram *apxg_program(void) {
  GxProgram *p = calloc(1, sizeof *p);
  apxg_block(p);
  return p;
}
void apxg_program_free(GxProgram *p) {
  if (!p) return;
  for (int k = 0; p->sampler_handles && k < p->nsamplers; k++) apxg_handle_free(p->sampler_handles[k]);
  for (int k = 0; k < p->ntexts; k++) free(p->texts[k]);
  for (int k = 0; k < p->ndata; k++) { apxg_memory_remove(p->data[k].bytes, p->data[k].size); free(p->data[k].bytes); }
  void *all[] = {p->insts, p->blocks, p->constants, p->bindings, p->texops, p->samplers, p->sampler_handles, p->texts, p->data, p};
  for (size_t k = 0; k < sizeof all / sizeof *all; k++) free(all[k]);
}
#define PUSH(p, what) ((p)->n##what == (p)->cap_##what ? (void)((p)->what = realloc((p)->what, sizeof *(p)->what * (size_t)((p)->cap_##what = (p)->cap_##what * 2 + 16))) : (void)0, &(p)->what[(p)->n##what++])
int apxg_emit(GxProgram *p, GxInst i) {
  *PUSH(p, insts) = i;
  p->blocks[p->nblocks - 1].count++;
  if (i.op == GX_KILL) p->kills = true;
  if ((i.op >= GX_ST8 && i.op <= GX_COPY) || (i.op == GX_TEX && p->texops[i.i].kind == GX_TEX_WRITE)) p->writes_memory = true;
  return p->ninsts - 1;
}
static bool ends(int op) { return op >= GX_JUMP; }
int apxg_block(GxProgram *p) {
  if (p->nblocks) {
    GxBlock *last = &p->blocks[p->nblocks - 1];
    if (!last->count || !ends(p->insts[last->first + last->count - 1].op)) apxg_emit(p, (GxInst){.op = GX_JUMP, .i = p->nblocks});
  }
  GxBlock b = {p->ninsts, 0};
  *PUSH(p, blocks) = b;
  return p->nblocks - 1;
}
int apxg_slots(GxProgram *p, int n) {
  p->slots += n;
  return p->slots - n;
}
int apxg_constant(GxProgram *p, uint32_t bits) {
  for (int k = 0; k < p->nconstants; k++) if (p->constants[k].bits == bits) return p->constants[k].slot;
  GxConstant c = {apxg_slots(p, 1), bits};
  *PUSH(p, constants) = c;
  return c.slot;
}
int apxg_constant64(GxProgram *p, uint64_t bits) {  // made from halves by an operation, as a column of 64 bits is not two of 32
  int d = apxg_slots(p, 2);
  if (bits >> 32 == 0) { apxg_emit(p, (GxInst){.op = GX_ZEXT64, .d = d, .a = apxg_constant(p, (uint32_t)bits)}); return d; }
  if ((int64_t)bits >> 31 == -1) { apxg_emit(p, (GxInst){.op = GX_SEXT64, .d = d, .a = apxg_constant(p, (uint32_t)bits)}); return d; }
  int high = apxg_slots(p, 2), low = apxg_slots(p, 2), by = apxg_slots(p, 2);
  apxg_emit(p, (GxInst){.op = GX_ZEXT64, .d = high, .a = apxg_constant(p, (uint32_t)(bits >> 32))});
  apxg_emit(p, (GxInst){.op = GX_ZEXT64, .d = low, .a = apxg_constant(p, (uint32_t)bits)});
  apxg_emit(p, (GxInst){.op = GX_ZEXT64, .d = by, .a = apxg_constant(p, 32)});
  apxg_emit(p, (GxInst){.op = GX_LSHL, .d = high, .a = high, .b = by});
  apxg_emit(p, (GxInst){.op = GX_LOR, .d = d, .a = high, .b = low});
  return d;
}
GxBinding *apxg_bind(GxProgram *p, GxRole role, uint32_t index, int comp, GxClass cls, int slot) {
  GxBinding *b = PUSH(p, bindings);
  memset(b, 0, sizeof *b);
  b->role = role, b->index = index, b->comp = (uint8_t)comp, b->cls = cls, b->slot = slot;
  if (role == GX_OUT_DEPTH) p->writes_depth = true;
  return b;
}
int apxg_text(GxProgram *p, const char *text) {
  *PUSH(p, texts) = strdup(text);
  return p->ntexts - 1;
}

// ---- What an operation reads and writes ----
enum { D1 = 1, D2 = 2, A1 = 4, A2 = 8, B1 = 16, B2 = 32, C1 = 64, C2 = 128, KEEP = 256 };
static int shape(int op) {
  if (op < GX_FADD) return D1 | A1;
  if (op < GX_INOT) return D1 | A1 | B1;
  if (op < GX_IADD) return D1 | A1;
  if (op < GX_LADD) return D1 | A1 | B1;
  if (op < GX_LEQ) return D2 | A2 | B2;
  if (op < GX_FMA) return D1 | A2 | B2;
  switch (op) {
    case GX_FMA: case GX_SELECT: return D1 | A1 | B1 | C1;
    case GX_LMOV: return D2 | A2;
    case GX_LSELECT: return D2 | A1 | B2 | C2;
    case GX_ZEXT64: case GX_SEXT64: case GX_F2L: case GX_F2UL: return D2 | A1;
    case GX_TRUNC64: case GX_L2F: case GX_UL2F: return D1 | A2;
    case GX_ADDR: return D2 | A2 | B1;
    case GX_LD8U: case GX_LD8S: case GX_LD16U: case GX_LD16S: case GX_LD32: case GX_LDH: return D1 | A2;
    case GX_LD64: return D2 | A2;
    case GX_ST8: case GX_ST16: case GX_ST32: case GX_STH: return A2 | B1 | KEEP;
    case GX_ST64: return A2 | B2 | KEEP;
    case GX_ATOMIC: return D1 | A2 | B1 | C1 | KEEP;
    case GX_COPY: return A2 | B2 | KEEP;
    case GX_LANE: case GX_HELPER: return D1;
    case GX_PRIVATE: return D2;
    case GX_BRANCH: return A1 | KEEP;
    case GX_TEX: case GX_KILL: case GX_GAP: case GX_JUMP: case GX_BARRIER: case GX_RETURN: return KEEP;
    default: return D1 | A1;
  }
}
static void uses(uint8_t *used, const GxProgram *p, const GxInst *i, bool *changed) {
#define USE(slot) do { int s_ = (slot); if (s_ >= 0 && !used[s_]) used[s_] = 1, *changed = true; } while (0)
  int s = shape(i->op);
  if (s & (A1 | A2)) USE(i->a);
  if (s & (B1 | B2)) USE(i->b);
  if (s & (C1 | C2)) USE(i->c);
  if (i->op == GX_TEX) {
    const GxTexOp *t = &p->texops[i->i];
    USE(t->texture); USE(t->sampler); USE(t->slice); USE(t->level); USE(t->bias); USE(t->sample); USE(t->reference);
    for (int k = 0; k < 3; k++) { USE(t->at[k]); USE(t->dx[k]); USE(t->dy[k]); USE(t->offset[k]); }
    if (t->kind == GX_TEX_WRITE) for (int k = 0; k < 4; k++) USE(t->value[k]);
  }
}
void apxg_finish(GxProgram *p) {
  GxBlock *last = &p->blocks[p->nblocks - 1];
  if (!last->count || !ends(p->insts[last->first + last->count - 1].op)) apxg_emit(p, (GxInst){.op = GX_RETURN});
  // Results that nothing reads.
  uint8_t *used = calloc((size_t)p->slots + 2, 1);
  for (int k = 0; k < p->nbindings; k++) if (p->bindings[k].role >= GX_OUT_RESULT) used[p->bindings[k].slot] = 1;
  for (bool changed = true; changed;) {
    changed = false;
    for (int k = p->ninsts - 1; k >= 0; k--) {
      const GxInst *i = &p->insts[k];
      if (shape(i->op) & KEEP || used[i->d]) uses(used, p, i, &changed);
    }
  }
  int n = 0;
  for (int b = 0; b < p->nblocks; b++) {
    int first = p->blocks[b].first, end = first + p->blocks[b].count;
    p->blocks[b].first = n;
    for (int k = first; k < end; k++) if (shape(p->insts[k].op) & KEEP || used[p->insts[k].d]) p->insts[n++] = p->insts[k];
    p->blocks[b].count = n - p->blocks[b].first;
  }
  p->ninsts = n;
  // Columns are given out again: only the used ones get a place.
  int32_t *place = malloc(sizeof *place * ((size_t)p->slots + 2));
  for (int k = 0; k < p->slots + 2; k++) place[k] = -1;
  bool changed = false;
  uint8_t *wide = calloc((size_t)p->slots + 2, 1);
  for (int k = 0; k < n; k++) {
    const GxInst *i = &p->insts[k];
    int s = shape(i->op);
    if (s & (D1 | D2)) used[i->d] = 1;
    uses(used, p, i, &changed);
    if (s & D2) wide[i->d] = 1;
    if (s & A2) wide[i->a] = 1;
    if (s & B2) wide[i->b] = 1;
    if (s & C2) wide[i->c] = 1;
    if (i->op == GX_TEX) {
      const GxTexOp *t = &p->texops[i->i];
      if (t->texture >= 0) wide[t->texture] = 1;
      if (t->sampler >= 0) wide[t->sampler] = 1;
      for (int c = 0; c < 4; c++) if (t->value[c] >= 0) used[t->value[c]] = 1;
      if (t->levels >= 0) used[t->levels] = 1;
      if (t->samples >= 0) used[t->samples] = 1;
    }
  }
  for (int k = 0; k < p->nbindings; k++) {
    int role = p->bindings[k].role;
    if (role <= GX_IN_THREADGROUP || role == GX_IN_SAMPLER_CONSTANT || ((role == GX_IN_ARGUMENT || role == GX_OUT_RESULT) && p->bindings[k].comp)) wide[p->bindings[k].slot] = 1;
  }
  int slots = 0;
  for (int k = 0; k < p->slots; k++) if (used[k]) { if (wide[k] && slots & 1) slots++; place[k] = slots; slots += wide[k] ? 2 : 1; }
#define MOVE(slot) ((slot) = (slot) >= 0 ? place[slot] : -1)
  for (int k = 0; k < n; k++) {
    GxInst *i = &p->insts[k];
    int s = shape(i->op);
    if (s & (D1 | D2)) MOVE(i->d);
    if (s & (A1 | A2)) MOVE(i->a);
    if (s & (B1 | B2)) MOVE(i->b);
    if (s & (C1 | C2)) MOVE(i->c);
  }
  for (int k = 0; k < p->ntexops; k++) {
    GxTexOp *t = &p->texops[k];
    MOVE(t->texture); MOVE(t->sampler); MOVE(t->slice); MOVE(t->level); MOVE(t->bias); MOVE(t->sample); MOVE(t->reference); MOVE(t->levels); MOVE(t->samples);
    for (int c = 0; c < 3; c++) { MOVE(t->at[c]); MOVE(t->dx[c]); MOVE(t->dy[c]); MOVE(t->offset[c]); }
    for (int c = 0; c < 4; c++) MOVE(t->value[c]);
  }
  int m = 0;
  for (int k = 0; k < p->nconstants; k++) if (used[p->constants[k].slot]) { p->constants[m] = p->constants[k]; MOVE(p->constants[m].slot); m++; }
  p->nconstants = m;
  m = 0;
  for (int k = 0; k < p->nbindings; k++) if (used[p->bindings[k].slot]) { p->bindings[m] = p->bindings[k]; MOVE(p->bindings[m].slot); m++; }
  p->nbindings = m;
  p->slots = slots;
  free(used); free(place); free(wide);
  p->sampler_handles = calloc((size_t)p->nsamplers + 1, sizeof *p->sampler_handles);
  for (int k = 0; k < p->nsamplers; k++) p->sampler_handles[k] = apxg_handle(&p->samplers[k]);
}
static const char *const names[] = {
#define X(name, ...) #name,
    GX_F1(X) GX_F1_SLOW(X) GX_F2(X) GX_F2_SLOW(X) GX_I1(X) GX_I2(X) GX_FCMP(X) GX_L2(X) GX_LCMP(X)
#undef X
    "FMA", "MOV", "LMOV", "SELECT", "LSELECT", "F2S", "F2U", "S2F", "U2F", "F2H", "H2F", "ZEXT64", "SEXT64", "TRUNC64", "L2F", "UL2F", "F2L", "F2UL", "ADDR", "LD8U", "LD8S", "LD16U",
    "LD16S", "LD32", "LD64", "LDH", "ST8", "ST16", "ST32", "ST64", "STH", "ATOMIC", "COPY", "DFDX", "DFDY", "TEX", "LANE", "PRIVATE", "KILL", "HELPER", "GAP", "JUMP", "BRANCH", "BARRIER",
    "RETURN"};
char *apxg_dump(const GxProgram *p) {
  size_t cap = (size_t)p->ninsts * 80 + (size_t)p->nblocks * 16 + 200, n = 0;
  char *out = malloc(cap);
  n += (size_t)snprintf(out, cap, "%d columns, %d constants, %u bytes of its own\n", p->slots, p->nconstants, p->private_bytes);
  for (int b = 0; b < p->nblocks; b++) {
    n += (size_t)snprintf(out + n, cap - n, "%d:\n", b);
    for (int k = 0; k < p->blocks[b].count; k++) {
      const GxInst *i = &p->insts[p->blocks[b].first + k];
      int s = shape(i->op);
      n += (size_t)snprintf(out + n, cap - n, "  ");
      if (s & (D1 | D2)) n += (size_t)snprintf(out + n, cap - n, "r%d = ", i->d);
      n += (size_t)snprintf(out + n, cap - n, "%s", names[i->op]);
      if (s & (A1 | A2)) n += (size_t)snprintf(out + n, cap - n, " r%d", i->a);
      if (s & (B1 | B2)) n += (size_t)snprintf(out + n, cap - n, " r%d", i->b);
      if (s & (C1 | C2)) n += (size_t)snprintf(out + n, cap - n, " r%d", i->c);
      n += (size_t)snprintf(out + n, cap - n, i->op == GX_BRANCH ? " %d %d\n" : " %d\n", i->i, i->b);
    }
  }
  return out;
}

// An operation on constants, done now. No memory, no lanes.
bool apxg_fold(int op, uint32_t a, uint32_t b, uint32_t c, int i, uint32_t *out) {
  float r = 0;
#define FL(v) ((union { uint32_t u; float f; }){.u = (v)}).f
  if (op == GX_MOV) { *out = a; return true; }
  if (op == GX_SELECT) { *out = a ? b : c; return true; }
  if (op < GX_INOT) {
    float x = FL(a), y = FL(b);
    switch (op) {
#define X(name, expr) case GX_##name: { float a = x, b = y; (void)b; r = expr; break; }
      GX_F1(X) GX_F1_SLOW(X) GX_F2(X) GX_F2_SLOW(X)
#undef X
    }
  } else if (op < GX_FEQ) {
    switch (op) {
#define X(name, expr) case GX_##name: *out = (uint32_t)(expr); return true;
      GX_I1(X) GX_I2(X)
#undef X
    }
  } else if (op < GX_LADD) {
    float x = FL(a), y = FL(b);
    switch (op) {
#define X(name, expr) case GX_##name: { float a = x, b = y; *out = (uint32_t)(expr); return true; }
      GX_FCMP(X)
#undef X
    }
  } else if (op == GX_FMA) r = fmaf(FL(a), FL(b), FL(c));
  else if (op == GX_S2F) r = (float)(int32_t)a;
  else if (op == GX_U2F) r = (float)a;
  else if (op == GX_F2S && i == 32) { float x = FL(a); *out = (uint32_t)(x != x ? 0 : x <= -0x1p31f ? INT32_MIN : x >= 0x1p31f ? INT32_MAX : (int32_t)x); return true; }
  else if (op == GX_F2U && i == 32) { float x = FL(a); *out = !(x > 0) ? 0 : x >= 0x1p32f ? UINT32_MAX : (uint32_t)x; return true; }
  else return false;
  memcpy(out, &r, 4);
  return true;
}
const void *apxg_data(GxProgram *p, const void *bytes, size_t n) {
  void *own = malloc(n ? n : 1);
  memcpy(own, bytes, n);
  apxg_memory_add(own, n);
  GxData d = {own, n};
  *PUSH(p, data) = d;
  return own;
}

// ---- Handles and memory ----
static pthread_rwlock_t lock = PTHREAD_RWLOCK_INITIALIZER;
static const void **objects;
static uint32_t nobjects, cap_objects, free_object;  // a free place holds the number of the next one, times two, plus one
uint64_t apxg_handle(const void *object) {
  pthread_rwlock_wrlock(&lock);
  uint32_t n = free_object;
  if (n) free_object = (uint32_t)((uintptr_t)objects[n] >> 1);
  else {
    if (!nobjects) nobjects = 1;
    if (nobjects >= cap_objects) objects = realloc(objects, sizeof *objects * (cap_objects = cap_objects * 2 + 64));
    n = nobjects++;
  }
  objects[n] = object;
  pthread_rwlock_unlock(&lock);
  return n;
}
void apxg_handle_free(uint64_t h) {
  if (!h) return;
  pthread_rwlock_wrlock(&lock);
  objects[h] = (const void *)(((uintptr_t)free_object << 1) | 1);
  free_object = (uint32_t)h;
  pthread_rwlock_unlock(&lock);
}
const void *apxg_object(uint64_t h) {
  pthread_rwlock_rdlock(&lock);
  const void *o = h && h < nobjects ? objects[h] : NULL;
  pthread_rwlock_unlock(&lock);
  return (uintptr_t)o & 1 ? NULL : o;
}
typedef struct { uintptr_t from, to, most; } Range;  // most: the greatest end of this one and all before it
static Range *memory;  // by address. They may overlap and hold one another, as buffers over an app's own memory do
static int nmemory, cap_memory;
static int range_at(uintptr_t at) {  // the last that starts at or before `at`, or -1
  int lo = 0, hi = nmemory;
  while (lo < hi) { int mid = (lo + hi) / 2; if (memory[mid].from <= at) lo = mid + 1; else hi = mid; }
  return lo - 1;
}
static int range_of(uintptr_t from, uintptr_t to) {  // one that holds all of it, or -1
  if (to < from) return -1;
  for (int k = range_at(from); k >= 0 && memory[k].most >= to; k--) if (memory[k].to >= to) return k;
  return -1;
}
static void measure_from(int k) { for (; k < nmemory; k++) memory[k].most = k && memory[k - 1].most > memory[k].to ? memory[k - 1].most : memory[k].to; }
void apxg_memory_add(const void *at, size_t bytes) {
  pthread_rwlock_wrlock(&lock);
  if (nmemory == cap_memory) memory = realloc(memory, sizeof *memory * (size_t)(cap_memory = cap_memory * 2 + 32));
  int k = range_at((uintptr_t)at) + 1;
  memmove(memory + k + 1, memory + k, sizeof *memory * (size_t)(nmemory++ - k));
  memory[k] = (Range){(uintptr_t)at, (uintptr_t)at + bytes, 0};
  measure_from(k);
  pthread_rwlock_unlock(&lock);
}
void apxg_memory_remove(const void *at, size_t bytes) {
  pthread_rwlock_wrlock(&lock);
  int k = range_at((uintptr_t)at);
  while (k >= 0 && memory[k].from == (uintptr_t)at && memory[k].to != (uintptr_t)at + bytes) k--;
  if (k >= 0 && memory[k].from == (uintptr_t)at) {
    memmove(memory + k, memory + k + 1, sizeof *memory * (size_t)(--nmemory - k));
    measure_from(k);
  }
  pthread_rwlock_unlock(&lock);
}
bool apxg_reachable(uintptr_t at, size_t bytes) {
  pthread_rwlock_rdlock(&lock);
  bool ok = range_of(at, at + bytes) >= 0;
  pthread_rwlock_unlock(&lock);
  return ok;
}
void apxg_machine_allow(GxMachine *m, const void *at, size_t bytes) {
  for (int k = 0; k < 2; k++) if (!m->range[k][1]) { m->range[k][0] = (uintptr_t)at; m->range[k][1] = (uintptr_t)at + bytes; return; }
}
static bool allowed(GxMachine *m, uintptr_t from, uintptr_t to) {
  if (to < from) return false;  // it went round the end of the numbers
  for (int k = 0; k < 4; k++) if (from >= m->range[k][0] && to <= m->range[k][1]) return true;
  pthread_rwlock_rdlock(&lock);
  int k = range_of(from, to);
  Range r = k >= 0 ? memory[k] : (Range){0, 0, 0};
  pthread_rwlock_unlock(&lock);
  if (k < 0) return false;
  int at = 2 + (m->ranges++ & 1);
  m->range[at][0] = r.from, m->range[at][1] = r.to;
  return true;
}

// ---- Running ----
GxMachine *apxg_machine(const GxProgram *p, int lanes) {
  GxMachine *m = calloc(1, sizeof *m);
  m->program = p;
  m->lanes = lanes;
  m->stride = (lanes + 7) & ~7;
  size_t bytes = (size_t)(p->slots + 2) * (size_t)m->stride * 4;
  m->columns = aligned_alloc(64, (bytes + 63) & ~(size_t)63);
  memset(m->columns, 0, bytes);
  m->live = calloc((size_t)m->stride, 3);
  m->killed = m->live + m->stride;
  m->mask = m->killed + m->stride;
  m->pc = calloc((size_t)m->stride, sizeof *m->pc);
  if (p->private_bytes) {
    size_t own = (size_t)((p->private_bytes + 15) & ~15u) * (size_t)lanes;
    m->private_memory = aligned_alloc(16, own);
    memset(m->private_memory, 0, own);
    apxg_machine_allow(m, m->private_memory, own);
  }
  for (int k = 0; k < p->nconstants; k++) {
    uint32_t *c = apxg_column(m, p->constants[k].slot);
    for (int i = 0; i < m->stride; i++) c[i] = p->constants[k].bits;
  }
  for (int k = 0; k < p->nbindings; k++) if (p->bindings[k].role == GX_IN_SAMPLER_CONSTANT) {
    uint64_t *c = apxg_longs(m, p->bindings[k].slot);
    for (int i = 0; i < m->stride; i++) c[i] = p->sampler_handles[p->bindings[k].index];
  }
  return m;
}
void apxg_machine_free(GxMachine *m) {
  if (!m) return;
  free(m->columns); free(m->live); free(m->pc); free(m->private_memory);
  free(m);
}

static uint32_t atomic(int op, uint32_t *at, uint32_t v, uint32_t expected) {
  uint32_t old, new;
  switch (op) {
    case GX_ATOMIC_LOAD: return __atomic_load_n(at, __ATOMIC_RELAXED);
    case GX_ATOMIC_STORE: __atomic_store_n(at, v, __ATOMIC_RELAXED); return v;
    case GX_ATOMIC_XCHG: return __atomic_exchange_n(at, v, __ATOMIC_RELAXED);
    case GX_ATOMIC_CAS: __atomic_compare_exchange_n(at, &expected, v, false, __ATOMIC_RELAXED, __ATOMIC_RELAXED); return expected;
    case GX_ATOMIC_ADD: return __atomic_fetch_add(at, v, __ATOMIC_RELAXED);
    case GX_ATOMIC_SUB: return __atomic_fetch_sub(at, v, __ATOMIC_RELAXED);
    case GX_ATOMIC_AND: return __atomic_fetch_and(at, v, __ATOMIC_RELAXED);
    case GX_ATOMIC_OR: return __atomic_fetch_or(at, v, __ATOMIC_RELAXED);
    case GX_ATOMIC_XOR: return __atomic_fetch_xor(at, v, __ATOMIC_RELAXED);
  }
  old = __atomic_load_n(at, __ATOMIC_RELAXED);
  do {
    float a, b;
    switch (op) {
      case GX_ATOMIC_SMIN: new = (int32_t)v < (int32_t)old ? v : old; break;
      case GX_ATOMIC_SMAX: new = (int32_t)v > (int32_t)old ? v : old; break;
      case GX_ATOMIC_UMIN: new = v < old ? v : old; break;
      case GX_ATOMIC_UMAX: new = v > old ? v : old; break;
      default: memcpy(&a, &old, 4); memcpy(&b, &v, 4); a += b; memcpy(&new, &a, 4);
    }
  } while (!__atomic_compare_exchange_n(at, &old, new, true, __ATOMIC_RELAXED, __ATOMIC_RELAXED));
  return old;
}

static void texture(GxMachine *m, const GxTexOp *o, const uint8_t *mask) {
  const uint64_t *handles = apxg_longs(m, o->texture), *samplers = o->sampler >= 0 ? apxg_longs(m, o->sampler) : NULL;
  uint64_t last = 0, last_sampler = 0;
  const GxTexture *t = NULL;
  const GxSampler *s = NULL;
  GxSampler limited;
  static const GxSampler plain = {.lod_max = FLT_MAX};
#define F(slot, i) (((slot) >= 0) ? apxg_floats(m, slot)[i] : 0)
#define U(slot, i) (((slot) >= 0) ? apxg_column(m, slot)[i] : 0)
  bool dynamic = (o->kind == GX_TEX_SAMPLE || o->kind == GX_TEX_COMPARE) && o->level < 0 && o->dx[0] < 0;
  for (int i = 0; i < m->lanes; i++) {
    if (!mask[i]) continue;
    if (handles[i] != last || !t) t = apxg_object(last = handles[i]);
    if (samplers && (samplers[i] != last_sampler || !s)) s = apxg_object(last_sampler = samplers[i]);
    if (!s) s = &plain;
    const GxSampler *use = s;
    if (o->lod_min > 0 || o->lod_max > 0) {
      limited = *s;
      limited.lod_min = fmaxf(limited.lod_min, o->lod_min);
      if (o->lod_max > 0) limited.lod_max = fminf(limited.lod_max, o->lod_max);
      use = &limited;
    }
    GxColor c = {.u = {0, 0, 0, 0}};
    float at[3] = {F(o->at[0], i), F(o->at[1], i), F(o->at[2], i)};
    int offset[3] = {(int)U(o->offset[0], i), (int)U(o->offset[1], i), (int)U(o->offset[2], i)};
    uint32_t slice = U(o->slice, i);
    if (t && t->format->block_w > 1 && t->level[0].data && o->kind != GX_TEX_SIZE) apxg_gap("Metal: a compressed texture is read by a shader: its format is not decoded");
    switch (o->kind) {
      case GX_TEX_SAMPLE: case GX_TEX_COMPARE: {
        float lod = o->level >= 0 ? F(o->level, i) : 0;
        if (t && o->level < 0 && (t->levels > 1 || use->min != use->mag)) {
          float dx[3] = {0, 0, 0}, dy[3] = {0, 0, 0};
          if (dynamic) {
            int q = i & ~3;
            for (int d = 0; d < 3 && o->at[d] >= 0; d++) {
              const float *v = apxg_floats(m, o->at[d]);
              dx[d] = q + 1 < m->lanes ? v[i | 1] - v[i & ~1] : 0;
              dy[d] = q + 3 < m->lanes ? v[i | 2] - v[i & ~2] : 0;
            }
          } else for (int d = 0; d < 3; d++) dx[d] = F(o->dx[d], i), dy[d] = F(o->dy[d], i);
          lod = apxg_lod(t, use, dx, dy);
          if (o->bias >= 0) lod += F(o->bias, i);
        }
        if (o->kind == GX_TEX_SAMPLE) apxg_sample(t, use, at, slice, lod, offset, &c);
        else c.f[0] = apxg_sample_compare(t, use, at, slice, lod, offset, F(o->reference, i));
        break;
      }
      case GX_TEX_GATHER: apxg_gather(t, use, at, slice, offset, o->component, NULL, &c); break;
      case GX_TEX_GATHER_COMPARE: { float r = F(o->reference, i); apxg_gather(t, use, at, slice, offset, 0, &r, &c); break; }
      case GX_TEX_READ: apxg_read(t, U(o->at[0], i), U(o->at[1], i), U(o->at[2], i), slice, U(o->level, i), U(o->sample, i), &c); break;
      case GX_TEX_WRITE:
        if (m->killed[i]) continue;
        for (int k = 0; k < 4; k++) c.u[k] = U(o->value[k], i);
        apxg_write(t, U(o->at[0], i), U(o->at[1], i), U(o->at[2], i), slice, U(o->level, i), &c);
        continue;
      case GX_TEX_SIZE: {
        uint32_t level = U(o->level, i);
        if (t && level < t->levels) {
          bool cubes = t->type == GX_CUBE || t->type == GX_CUBE_ARRAY;
          c.u[0] = apxg_mip(t->width, level), c.u[1] = apxg_mip(t->height, level), c.u[2] = apxg_mip(t->depth, level), c.u[3] = cubes ? t->slices / 6 : t->slices;
        }
        if (o->levels >= 0) apxg_column(m, o->levels)[i] = t ? t->levels : 0;
        if (o->samples >= 0) apxg_column(m, o->samples)[i] = t ? t->samples : 0;
        break;
      }
    }
    for (int k = 0; k < 4; k++) if (o->value[k] >= 0) apxg_column(m, o->value[k])[i] = c.u[k];
  }
#undef F
#undef U
}

// Runs one block for the lanes in `mask` (all of them when `full`) and says where they go.
static void block(GxMachine *m, const GxBlock *b, const uint8_t *mask, bool full) {
  const GxProgram *p = m->program;
  const int n = m->stride, lanes = m->lanes;
// A result may be written over an operand, but only in the same lane: a vector of lanes is read before it is written.
#define SIDE_BY_SIDE _Pragma("clang loop vectorize(assume_safety)")
#define EACH(T, S, expr) { T *d = (T *)(void *)apxg_column(m, i->d); const S *pa = (const S *)(const void *)apxg_column(m, i->a), *pb = (const S *)(const void *)apxg_column(m, i->b); (void)pb; \
    if (full) { SIDE_BY_SIDE for (int k = 0; k < n; k++) { S a = pa[k], b = pb[k]; (void)a; (void)b; d[k] = (T)(expr); } } \
    else SIDE_BY_SIDE for (int k = 0; k < n; k++) { S a = pa[k], b = pb[k]; (void)a; (void)b; T v = (T)(expr); d[k] = mask[k] ? v : d[k]; } } break;
#define SLOW(expr) { float *d = apxg_floats(m, i->d); const float *pa = apxg_floats(m, i->a), *pb = apxg_floats(m, i->b); (void)pb; \
    for (int k = 0; k < lanes; k++) if (mask[k]) { float a = pa[k], b = pb[k]; (void)b; d[k] = expr; } } break;
  for (const GxInst *i = p->insts + b->first, *end = i + b->count; i < end; i++) {
    switch ((GxOp)i->op) {
#define X(name, expr) case GX_##name: EACH(float, float, expr)
      GX_F1(X) GX_F2(X)
#undef X
#define X(name, expr) case GX_##name: SLOW(expr)
      GX_F1_SLOW(X) GX_F2_SLOW(X)
#undef X
#define X(name, expr) case GX_##name: EACH(uint32_t, uint32_t, expr)
      GX_I1(X) GX_I2(X)
#undef X
#define X(name, expr) case GX_##name: EACH(uint32_t, float, expr)
      GX_FCMP(X)
#undef X
#define X(name, expr) case GX_##name: EACH(uint64_t, uint64_t, expr)
      GX_L2(X)
#undef X
#define X(name, expr) case GX_##name: EACH(uint32_t, uint64_t, expr)
      GX_LCMP(X)
#undef X
      case GX_FMA: {
        float *d = apxg_floats(m, i->d);
        const float *a = apxg_floats(m, i->a), *bb = apxg_floats(m, i->b), *c = apxg_floats(m, i->c);
        if (full) { SIDE_BY_SIDE for (int k = 0; k < n; k++) d[k] = fmaf(a[k], bb[k], c[k]); }
        else for (int k = 0; k < n; k++) if (mask[k]) d[k] = fmaf(a[k], bb[k], c[k]);
        break;
      }
      case GX_MOV: {
        if (full) memmove(apxg_column(m, i->d), apxg_column(m, i->a), (size_t)n * 4);
        else { uint32_t *d = apxg_column(m, i->d); const uint32_t *a = apxg_column(m, i->a); for (int k = 0; k < n; k++) d[k] = mask[k] ? a[k] : d[k]; }
        break;
      }
      case GX_LMOV: EACH(uint64_t, uint64_t, a)
      case GX_SELECT: {
        uint32_t *d = apxg_column(m, i->d);
        const uint32_t *a = apxg_column(m, i->a), *bb = apxg_column(m, i->b), *c = apxg_column(m, i->c);
        if (full) { SIDE_BY_SIDE for (int k = 0; k < n; k++) d[k] = a[k] ? bb[k] : c[k]; }
        else SIDE_BY_SIDE for (int k = 0; k < n; k++) { uint32_t v = a[k] ? bb[k] : c[k]; d[k] = mask[k] ? v : d[k]; }
        break;
      }
      case GX_LSELECT: {
        uint64_t *d = apxg_longs(m, i->d);
        const uint32_t *a = apxg_column(m, i->a);
        const uint64_t *bb = apxg_longs(m, i->b), *c = apxg_longs(m, i->c);
        for (int k = 0; k < lanes; k++) if (mask[k]) d[k] = a[k] ? bb[k] : c[k];
        break;
      }
      case GX_F2S: {
        float lo = -(float)(1u << (i->i - 1)), hi = -lo;
        int32_t least = i->i == 32 ? INT32_MIN : -(1 << (i->i - 1)), most = i->i == 32 ? INT32_MAX : (1 << (i->i - 1)) - 1;
        uint32_t *d = apxg_column(m, i->d);
        const float *a = apxg_floats(m, i->a);
        for (int k = 0; k < lanes; k++) if (mask[k]) d[k] = (uint32_t)(a[k] != a[k] ? 0 : a[k] <= lo ? least : a[k] >= hi ? most : (int32_t)a[k]);
        break;
      }
      case GX_F2U: {
        float hi = i->i == 32 ? 0x1p32f : (float)(1u << i->i);
        uint32_t most = i->i == 32 ? UINT32_MAX : (1u << i->i) - 1, *d = apxg_column(m, i->d);
        const float *a = apxg_floats(m, i->a);
        for (int k = 0; k < lanes; k++) if (mask[k]) d[k] = !(a[k] > 0) ? 0 : a[k] >= hi ? most : (uint32_t)a[k];
        break;
      }
      case GX_S2F: EACH(float, int32_t, a)
      case GX_U2F: EACH(float, uint32_t, a)
      case GX_F2H: EACH(uint32_t, float, apxg_float_to_half(a))
      case GX_H2F: EACH(float, uint32_t, apxg_half_to_float((uint16_t)a))
#define TO64(T, S, expr) { T *d = (T *)(void *)apxg_column(m, i->d); const S *pa = (const S *)(const void *)apxg_column(m, i->a); for (int k = 0; k < lanes; k++) if (mask[k]) { S a = pa[k]; d[k] = (T)(expr); } } break;
      case GX_ZEXT64: TO64(uint64_t, uint32_t, a)
      case GX_SEXT64: TO64(int64_t, int32_t, a)
      case GX_TRUNC64: TO64(uint32_t, uint64_t, a)
      case GX_L2F: TO64(float, int64_t, a)
      case GX_UL2F: TO64(float, uint64_t, a)
      case GX_F2L: TO64(int64_t, float, a != a ? 0 : a <= -0x1p63f ? INT64_MIN : a >= 0x1p63f ? INT64_MAX : (int64_t)a)
      case GX_F2UL: TO64(uint64_t, float, !(a > 0) ? 0 : a >= 0x1p64f ? UINT64_MAX : (uint64_t)a)
      case GX_ADDR: {
        uint64_t *d = apxg_longs(m, i->d);
        const uint64_t *a = apxg_longs(m, i->a);
        const int32_t *bb = (const int32_t *)apxg_column(m, i->b);
        const int64_t by = i->i, more = i->c;
        if (full) { SIDE_BY_SIDE for (int k = 0; k < n; k++) d[k] = a[k] + (uint64_t)(bb[k] * by + more); }
        else for (int k = 0; k < lanes; k++) if (mask[k]) d[k] = a[k] + (uint64_t)(bb[k] * by + more);
        break;
      }
// An access: `good` when all lanes stay in memory that they may reach, which is nearly always; else lane by lane.
#define ACCESS(size, slot) \
        const uint64_t *at = apxg_longs(m, slot); \
        uintptr_t least = UINTPTR_MAX, most = 0; \
        for (int k = 0; k < lanes; k++) if (mask[k]) { least = at[k] < least ? at[k] : least; most = at[k] > most ? at[k] : most; } \
        const int64_t off = i->i; \
        bool good = least <= most && allowed(m, least + (uintptr_t)off, most + (uintptr_t)off + (size)); \
        if (!good) apxg_gap("Metal: a shader reached beyond its buffers: such reads give 0 and such writes are dropped");
#define LOAD(D, T, expr) { ACCESS(sizeof(T), i->a) D *d = (D *)(void *)apxg_column(m, i->d); \
        for (int k = 0; k < lanes; k++) if (mask[k]) { T v = 0; uintptr_t w = at[k] + (uintptr_t)off; if (good || allowed(m, w, w + sizeof v)) memcpy(&v, (void *)w, sizeof v); d[k] = (D)(expr); } } break;
      case GX_LD8U: LOAD(uint32_t, uint8_t, v)
      case GX_LD8S: LOAD(int32_t, int8_t, v)
      case GX_LD16U: LOAD(uint32_t, uint16_t, v)
      case GX_LD16S: LOAD(int32_t, int16_t, v)
      case GX_LD32: LOAD(uint32_t, uint32_t, v)
      case GX_LD64: LOAD(uint64_t, uint64_t, v)
      case GX_LDH: LOAD(float, uint16_t, apxg_half_to_float(v))
// Lanes that are only helpers write to their own memory, never to anyone else's.
#define MAY(k, w) (!m->killed[k] || ((w) >= m->range[0][0] && (w) < m->range[0][1]))
#define SAVE(S, T, expr) { ACCESS(sizeof(T), i->a) const S *s = (const S *)(const void *)apxg_column(m, i->b); \
        for (int k = 0; k < lanes; k++) if (mask[k]) { uintptr_t w = at[k] + (uintptr_t)off; if (!MAY(k, w)) continue; S x = s[k]; T v = (T)(expr); if (good || allowed(m, w, w + sizeof v)) memcpy((void *)w, &v, sizeof v); } } break;
      case GX_ST8: SAVE(uint32_t, uint8_t, x)
      case GX_ST16: SAVE(uint32_t, uint16_t, x)
      case GX_ST32: SAVE(uint32_t, uint32_t, x)
      case GX_ST64: SAVE(uint64_t, uint64_t, x)
      case GX_STH: SAVE(float, uint16_t, apxg_float_to_half(x))
      case GX_ATOMIC: {
        const uint64_t *at = apxg_longs(m, i->a);
        uint32_t *d = apxg_column(m, i->d);
        const uint32_t *v = apxg_column(m, i->b), *c = apxg_column(m, i->c);
        for (int k = 0; k < lanes; k++) if (mask[k]) {
          if (at[k] & 3 || !allowed(m, at[k], at[k] + 4)) { d[k] = 0; continue; }
          d[k] = atomic(MAY(k, at[k]) ? i->i : GX_ATOMIC_LOAD, (uint32_t *)at[k], v[k], c[k]);
        }
        break;
      }
      case GX_COPY: {
        const uint64_t *to = apxg_longs(m, i->a), *from = apxg_longs(m, i->b);
        size_t bytes = (size_t)i->i;
        for (int k = 0; k < lanes; k++) if (mask[k] && MAY(k, to[k])) {
          if (!allowed(m, to[k], to[k] + bytes)) continue;
          if (allowed(m, from[k], from[k] + bytes)) memmove((void *)to[k], (void *)from[k], bytes); else memset((void *)to[k], 0, bytes);
        }
        break;
      }
      case GX_DFDX: case GX_DFDY: {
        float *d = apxg_floats(m, i->d), out[4];
        const float *a = apxg_floats(m, i->a);
        int step = i->op == GX_DFDX ? 1 : 2;
        for (int q = 0; q + 3 < n; q += 4) {
          for (int k = 0; k < 4; k++) out[k] = a[q + (k | step)] - a[q + (k & ~step)];
          for (int k = 0; k < 4; k++) if (mask[q + k]) d[q + k] = out[k];
        }
        break;
      }
      case GX_TEX: texture(m, &p->texops[i->i], mask); break;
      case GX_LANE: { uint32_t *d = apxg_column(m, i->d); for (int k = 0; k < lanes; k++) if (mask[k]) d[k] = (uint32_t)k; break; }
      case GX_PRIVATE: {
        uint64_t *d = apxg_longs(m, i->d), own = (p->private_bytes + 15) & ~15u;
        for (int k = 0; k < lanes; k++) if (mask[k]) d[k] = (uintptr_t)m->private_memory + own * (uint64_t)k + (uint64_t)i->i;
        break;
      }
      case GX_KILL: for (int k = 0; k < lanes; k++) if (mask[k]) m->killed[k] = 1; break;
      case GX_HELPER: { uint32_t *d = apxg_column(m, i->d); for (int k = 0; k < lanes; k++) if (mask[k]) d[k] = m->killed[k]; break; }
      case GX_GAP: apxg_gap(p->texts[i->i]); break;
      case GX_JUMP: for (int k = 0; k < lanes; k++) if (mask[k]) m->pc[k] = (uint16_t)i->i; break;
      case GX_BRANCH: { const uint32_t *a = apxg_column(m, i->a); for (int k = 0; k < lanes; k++) if (mask[k]) m->pc[k] = (uint16_t)(a[k] ? i->i : i->b); break; }
      case GX_BARRIER: for (int k = 0; k < lanes; k++) if (mask[k]) m->pc[k] = (uint16_t)(i->i | 0x8000); break;
      case GX_RETURN: for (int k = 0; k < lanes; k++) if (mask[k]) m->pc[k] = 0xffff; break;
    }
  }
}
static double seconds(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (double)t.tv_sec + (double)t.tv_nsec / 1e9; }
void apxg_run(GxMachine *m) {
  const GxProgram *p = m->program;
  const int lanes = m->lanes;
  for (int k = 0; k < lanes; k++) m->pc[k] = m->live[k] ? 0 : 0xffff;
  double stop = 0;  // a loop without an end is stopped, as a processor of graphics does it after some seconds; one batch of threads gets five
  uint32_t rounds = 0;
  for (int only = -1;;) {
    unsigned next = 0xffff;
    int count = 0, alive = 0;
    if (only >= 0) next = (unsigned)only, count = alive = lanes;  // all lanes are together
    else for (int k = 0; k < lanes; k++) {
      unsigned pc = m->pc[k];
      if (pc == 0xffff) { alive -= 1; continue; }
      if (pc < next) next = pc, count = 1;
      else if (pc == next) count++;
    }
    if (next == 0xffff) return;
    if (next & 0x8000) {  // nobody can go on: everyone is at a barrier
      for (int k = 0; k < lanes; k++) if (m->pc[k] != 0xffff) m->pc[k] &= 0x7fff;
      continue;
    }
    if (!(++rounds & 0xffff)) {
      double now = seconds();
      if (!stop) stop = now + 5;
      else if (now > stop) { m->failed = "a shader ran without coming to an end"; return; }
    }
    bool full = count == lanes;
    if (full) memset(m->mask, 1, (size_t)m->stride);
    else for (int k = 0; k < lanes; k++) m->mask[k] = m->pc[k] == next;
    const GxBlock *b = &p->blocks[next];
    block(m, b, m->mask, full);
    const GxInst *end = &p->insts[b->first + b->count - 1];
    only = full && end->op == GX_JUMP ? end->i : -1;
  }
}
