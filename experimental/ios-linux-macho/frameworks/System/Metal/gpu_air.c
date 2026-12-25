// .metallib files. The container, as our own files show it: "MTLB", then at 24 and 32 the place and the size of the list of functions, and at 72 and 80 those
// of the bitcode. The list has a count and for each function a size and entries: four letters, a size of two bytes, and the contents; NAME, TYPE, OFFT
// (three places, the last in the bitcode), MDSZ (the size there), up to ENDT. Every function has a module of LLVM's of its own.
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "gpu_air.h"
#include "gpu_llvm.h"

typedef struct {
  char *name;
  int kind;                       // the number after TYPE: 4 of visible functions
  const uint8_t *bytes; size_t length;
  LlModule *module;
  int body;                       // which function of the module
  bool read;
  char *why;                      // why it cannot be used
  MtFunction info;
  const char **types; int ntypes;
  MtConstant *constants; int nconstants;
} Entry;
struct AirLibrary {
  int references;
  uint8_t *bytes;
  Entry *entries; int n;
  pthread_mutex_t lock;
  void **kept; int nkept;
};
static uint64_t number(const uint8_t *p, int bytes) { uint64_t v = 0; for (int k = bytes; k--;) v = v << 8 | p[k]; return v; }
static char *say(const char *format, ...) {
  char *s = NULL;
  va_list args;
  va_start(args, format);
  if (vasprintf(&s, format, args) < 0) s = NULL;
  va_end(args);
  return s;
}
static void *keep(AirLibrary *l, size_t n) {
  l->kept = realloc(l->kept, sizeof *l->kept * (size_t)(l->nkept + 1));
  return l->kept[l->nkept++] = calloc(1, n ? n : 1);
}

AirLibrary *apxa_open(const void *from, size_t length, char **why) {
  const uint8_t *b = from;
  if (length < 88 || memcmp(b, "MTLB", 4)) { *why = strdup("this is no compiled library"); return NULL; }
  uint64_t list = number(b + 24, 8), size = number(b + 32, 8), code = number(b + 72, 8), code_size = number(b + 80, 8);
  if (list > length || size > length - list || size < 4 || code > length || code_size > length - code) { *why = strdup("the compiled library is cut off"); return NULL; }
  AirLibrary *l = calloc(1, sizeof *l);
  l->references = 1;
  pthread_mutex_init(&l->lock, NULL);
  l->bytes = malloc(length);
  memcpy(l->bytes, b, length);
  const uint8_t *p = l->bytes + list + 4, *end = l->bytes + (size + 4 > length - list ? length : list + 4 + size);  // the size does not count the count
  uint64_t count = number(l->bytes + list, 4);
  if (count <= size / 8) l->entries = calloc(count + 1, sizeof *l->entries);
  for (uint64_t k = 0; l->entries && k < count && end - p >= 8; k++) {
    uint64_t whole = number(p, 4);
    if (whole < 4 || whole > (uint64_t)(end - p)) break;
    Entry e = {.body = -1};
    uint64_t at = 0;
    const uint8_t *q = p + 4, *stop = p + whole;
    p = stop;
    while (stop - q >= 6 && memcmp(q, "ENDT", 4)) {
      uint64_t n = number(q + 4, 2);
      const uint8_t *v = q + 6;
      if (n > (uint64_t)(stop - v)) break;
      if (!memcmp(q, "NAME", 4) && n && !v[n - 1] && !e.name) e.name = strdup((const char *)v);
      if (!memcmp(q, "TYPE", 4) && n == 1) e.kind = v[0];
      if (!memcmp(q, "OFFT", 4) && n >= 24) at = number(v + 16, 8);
      if (!memcmp(q, "MDSZ", 4) && n >= 8) e.length = number(v, 8);
      q = v + n;
    }
    if (!e.name) continue;
    if (at > code_size || e.length > code_size - at) e.length = 0;
    e.bytes = l->bytes + code + at;
    l->entries[l->n++] = e;
  }
  return l;
}
void apxa_retain(AirLibrary *l) { __atomic_fetch_add(&l->references, 1, __ATOMIC_RELAXED); }
void apxa_release(AirLibrary *l) {
  if (!l || __atomic_sub_fetch(&l->references, 1, __ATOMIC_ACQ_REL)) return;
  for (int k = 0; k < l->n; k++) { apxl_close(l->entries[k].module); free(l->entries[k].name); free(l->entries[k].why); }
  for (int k = 0; k < l->nkept; k++) free(l->kept[k]);
  free(l->kept); free(l->entries); free(l->bytes);
  pthread_mutex_destroy(&l->lock);
  free(l);
}
int apxa_functions(const AirLibrary *l) { return l->n; }
const char *apxa_name(const AirLibrary *l, int k) { return l->entries[k].name; }
bool apxa_known(const AirLibrary *l, int k) { return l->entries[k].kind == 4; }

// ---- What a function is ----
static const char *text(const LlModule *m, int id) { const char *s = id < 0 ? NULL : apxl_string(m, id); return s ? s : ""; }
// In a list such as {i32 0, "air.visible_input", "air.arg_type_name", "float2", "air.arg_name", "position"}: what follows a word.
static int behind(const LlModule *m, const int *parts, int n, const char *word) { for (int k = 0; k + 1 < n; k++) if (!strcmp(text(m, parts[k]), word)) return parts[k + 1]; return -1; }
static const struct { const char *list; int stage; } stages[] = {{"air.visible", AIR_VISIBLE}};
static Entry *entry(AirLibrary *l, const char *name) {  // with the lock
  Entry *e = NULL;
  for (int k = 0; k < l->n && !e; k++) if (!strcmp(l->entries[k].name, name)) e = &l->entries[k];
  if (!e || e->read) return e;
  e->read = true;
  snprintf(e->info.name, sizeof e->info.name, "%s", name);
  e->module = e->length ? apxl_open(e->bytes, e->length, 0, &e->why) : NULL;
  if (!e->module) { if (!e->why) e->why = strdup("it has no code"); return e; }
  LlModule *m = e->module;
  for (size_t s = 0; s < sizeof stages / sizeof *stages; s++) {
    const int *nodes, *parts, *inputs, *one;
    int n = apxl_named(m, stages[s].list, &nodes);
    for (int k = 0; k < n && !e->info.stage; k++) {
      const char *f = apxl_node(m, nodes[k], &parts) >= 3 ? apxl_function_of(m, parts[0]) : NULL;
      for (int q = 0; f && q < apxl_functions(m); q++) { bool own; if (!strcmp(apxl_function(m, q, &own), f) && own) e->body = q; }
      if (e->body < 0) continue;
      e->info.stage = stages[s].stage;
      e->ntypes = apxl_node(m, parts[2], &inputs);
      if (e->ntypes < 0) e->ntypes = 0;
      e->types = keep(l, sizeof *e->types * (size_t)(e->ntypes + 1));
      for (int q = 0; q < e->ntypes; q++) { int have = apxl_node(m, inputs[q], &one); e->types[q] = text(m, have > 0 ? behind(m, one, have, "air.arg_type_name") : -1); }
    }
  }
  if (!e->info.stage) e->why = strdup("it is of a kind that is not known");
  return e;
}
const MtFunction *apxa_function(AirLibrary *l, const char *name, char **why) {
  pthread_mutex_lock(&l->lock);
  Entry *e = entry(l, name);
  pthread_mutex_unlock(&l->lock);
  if (e && !e->why) return &e->info;
  if (why) *why = strdup(e ? e->why : "there is no such function");
  return NULL;
}
int apxa_arguments(AirLibrary *l, const char *name, const char *const **types) {
  const MtFunction *f = apxa_function(l, name, NULL);
  if (!f) return -1;
  Entry *e = (Entry *)((char *)f - offsetof(Entry, info));
  *types = e->types;
  return e->ntypes;
}
int apxa_constants(AirLibrary *l, const char *name, const MtConstant **out) {
  const MtFunction *f = apxa_function(l, name, NULL);
  if (!f) return 0;
  Entry *e = (Entry *)((char *)f - offsetof(Entry, info));
  *out = e->constants;
  return e->nconstants;
}

// ---- What a function calls ----
// The names are those of the language's own library: air.[fast_]NAME, then the types, "v3f32" for float3; an f, s or u stands before one where it matters.
// air.fast_sin.f32, air.clamp.s.i32, air.convert.f.f32.s.i32
typedef struct { char name[96]; char parts[6][16]; int n; } Name;
static Name name_of(const char *s) {
  Name o = {.n = 0};
  s += 4;
  if (!strncmp(s, "fast_", 5)) s += 5;
  size_t n = strcspn(s, ".");
  snprintf(o.name, sizeof o.name, "%.*s", (int)(n > 90 ? 90 : n), s);
  for (s += n; *s == '.' && o.n < 6; s += n) { n = strcspn(++s, "."); snprintf(o.parts[o.n++], sizeof o.parts[0], "%.*s", (int)(n > 15 ? 15 : n), s); }
  return o;
}
static int add(GxProgram *p, int op, int a, int b, int i) { int d = apxg_slots(p, op == GX_ZEXT64 || op == GX_SEXT64 || op == GX_F2L || op == GX_F2UL ? 2 : 1); apxg_emit(p, (GxInst){.op = (uint16_t)op, .d = d, .a = a, .b = b, .i = i}); return d; }
static bool real(LlScalar s) { return s.kind == LL_FLOAT || s.kind == LL_HALF; }
static int cut(GxProgram *p, int r, int bits) { return bits >= 32 ? r : add(p, GX_IAND, r, apxg_constant(p, (1u << bits) - 1), 0); }        // as gpu_llvm.c keeps it
static int extended(GxProgram *p, int r, int bits) { return bits == 8 ? add(p, GX_SEXT8, r, 0, 0) : bits == 16 ? add(p, GX_SEXT16, r, 0, 0) : r; }  // as gpu_msl.c keeps it
typedef struct { char *why; } Work;
static bool refuse(LlCall *c, const char *format, const char *what) { Work *w = c->context; if (!w->why) w->why = say(format, what); return false; }
static bool converts(LlCall *c, const Name *n) {  // convert.TO.TYPE.FROM.TYPE
  if (n->n < 4 || c->nargs != c->nresult) return false;
  char to = n->parts[0][0], from = n->parts[2][0];
  for (int k = 0; k < c->nargs; k++) {
    GxProgram *p = c->program;
    int a = c->args[k], bits = c->arg_types[k].bits, want = c->result_types[k].bits;
    if (real(c->arg_types[k])) {
      if (real(c->result_types[k])) c->result[k] = a;
      else if (want > 32) c->result[k] = add(p, to == 's' ? GX_F2L : GX_F2UL, a, 0, 0);
      else c->result[k] = cut(p, add(p, to == 's' ? GX_F2S : GX_F2U, a, 0, want == 1 ? 32 : want), want);
      if (!real(c->result_types[k]) && want == 1) c->result[k] = add(p, GX_FNE, a, apxg_constant(p, 0), 0);
    } else if (real(c->result_types[k])) c->result[k] = bits > 32 ? add(p, from == 's' ? GX_L2F : GX_UL2F, a, 0, 0) : add(p, from == 's' ? GX_S2F : GX_U2F, from == 's' ? extended(p, a, bits) : a, 0, 0);
    else if (want > 32) c->result[k] = bits > 32 ? a : add(p, from == 's' ? GX_SEXT64 : GX_ZEXT64, from == 's' ? extended(p, a, bits) : a, 0, 0);
    else c->result[k] = cut(p, bits > 32 ? add(p, GX_TRUNC64, a, 0, 0) : from == 's' ? extended(p, a, bits) : a, want);
  }
  return true;
}
static bool constant(const GxProgram *p, int slot, uint32_t *bits) { for (int k = 0; k < p->nconstants; k++) if (p->constants[k].slot == slot) { *bits = p->constants[k].bits; return true; } return false; }
static bool is_zero(const GxProgram *p, int slot) { uint32_t b; return constant(p, slot, &b) && !b; }
static bool constant64(const GxProgram *p, int slot, int before, uint64_t *out) {  // what apxg_constant64 made, and sums with it
  for (int k = before - 1; k >= 0; k--) {
    const GxInst *i = &p->insts[k];
    if (i->d != slot || i->op == GX_JUMP || i->op == GX_BRANCH || i->op == GX_BARRIER || i->op == GX_RETURN) continue;
    uint32_t low;
    uint64_t a, b;
    if (i->op == GX_ZEXT64 || i->op == GX_SEXT64) { if (!constant(p, i->a, &low)) return false; *out = i->op == GX_ZEXT64 ? low : (uint64_t)(int64_t)(int32_t)low; return true; }
    if (i->op == GX_LMOV) return constant64(p, i->a, k, out);
    if ((i->op != GX_LOR && i->op != GX_LSHL && i->op != GX_LADD) || !constant64(p, i->a, k, &a) || !constant64(p, i->b, k, &b)) return false;
    *out = i->op == GX_LOR ? a | b : i->op == GX_LADD ? a + b : a << (b & 63);
    return true;
  }
  return false;
}
// A sampler of the shader's own is a constant of 64 bits, and what is given for it is where that stands. What its bits say is learnt from samplers of
// which each has one property set: swift/fixtures/ShaderSamplers.
static const struct { uint64_t bits; GxSampler is; } samplers[] = {
    {0x807bff0000080a49, {.min = 1, .mag = 1, .lod_max = 1000}},  // that of SwiftUI's layers: "interpolating linearly", says its documentation
};
static int sampler(LlCall *c, int slot) {  // the column of its handle, or -1
  GxProgram *p = c->program;
  uint64_t at, bits = 0;
  if (!constant64(p, slot, p->ninsts, &at)) return slot;  // an argument
  if (!apxg_reachable((uintptr_t)at, 8)) return -1;
  memcpy(&bits, (const void *)(uintptr_t)at, 8);
  for (size_t k = 0; k < sizeof samplers / sizeof *samplers; k++) if (samplers[k].bits == bits) {
    if (p->nsamplers == p->cap_samplers) p->samplers = realloc(p->samplers, sizeof *p->samplers * (size_t)(p->cap_samplers = p->cap_samplers * 2 + 4));
    p->samplers[p->nsamplers++] = samplers[k].is;
    int d = apxg_slots(p, 2);
    apxg_bind(p, GX_IN_SAMPLER_CONSTANT, (uint32_t)p->nsamplers - 1, 0, GX_UINT, d);
    return d;
  }
  char what[60];
  snprintf(what, sizeof what, "%#llx", (unsigned long long)bits);
  refuse(c, "a sampler with the properties %s", what);
  return -1;
}
// air.sample_texture_2d.v4f16(texture, sampler, where, true, offset, false, 0, 0, 0), which gives the colour and a byte. With other numbers in the
// places behind the offset it asks for something else, which is not known.
static bool samples(LlCall *c) {
  GxProgram *p = c->program;
  uint32_t one;
  if (strncmp(c->name, "air.sample_texture_2d.v4", 24) || c->nargs != 11 || c->nresult != 5) return false;
  if (!constant(p, c->args[4], &one) || one != 1) return refuse(c, "%s in a way that is not known", c->name);
  for (int k = 7; k < 11; k++) if (!is_zero(p, c->args[k])) return refuse(c, "%s in a way that is not known", c->name);
  GxTexOp o;
  memset(&o, -1, sizeof o);
  o.kind = GX_TEX_SAMPLE, o.component = 0, o.lod_min = o.lod_max = 0;
  o.texture = c->args[0], o.sampler = sampler(c, c->args[1]);
  if (o.sampler < 0) return false;
  o.at[0] = c->args[2], o.at[1] = c->args[3], o.offset[0] = c->args[5], o.offset[1] = c->args[6];
  o.level = apxg_constant(p, 0);  // GUESS until a fragment function says otherwise: there are no neighbours to compare with
  for (int k = 0; k < 4; k++) c->result[k] = o.value[k] = apxg_slots(p, 1);
  c->result[4] = apxg_constant(p, 0);  // whether all of the pixel is in memory, for textures that are only partly there
  if (p->ntexops == p->cap_texops) p->texops = realloc(p->texops, sizeof o * (size_t)(p->cap_texops = p->cap_texops * 2 + 8));
  p->texops[p->ntexops++] = o;
  apxg_emit(p, (GxInst){.op = GX_TEX, .i = p->ntexops - 1});
  return true;
}
static MtKind kind_of(LlScalar s, bool is_signed) {
  if (real(s)) return s.kind == LL_HALF ? MT_HALF : MT_FLOAT;
  MtKind k = s.bits == 1 ? MT_BOOL : s.bits == 8 ? MT_UCHAR : s.bits == 16 ? MT_USHORT : s.bits == 32 ? MT_UINT : MT_ULONG;
  return is_signed && k != MT_BOOL ? (MtKind)(k - 1) : k;
}
static bool known(LlCall *c) {
  GxProgram *p = c->program;
  if (strncmp(c->name, "air.", 4)) return false;
  Name n = name_of(c->name);
  if (!strcmp(n.name, "convert")) return converts(c, &n);
  if (!strncmp(n.name, "sample_", 7)) return samples(c);
  // The rest are functions of the library, which gpu_msl.c has.
  bool is_signed = n.n && !strcmp(n.parts[0], "s");
  MtNumbers args[8];
  int at = 0;
  if (c->nparts > 8) return false;
  for (int k = 0; k < c->nparts; at += c->parts[k++]) {
    if (c->parts[k] < 1 || c->parts[k] > 4 || c->arg_types[at].kind == LL_POINTER) return false;
    MtKind kind = kind_of(c->arg_types[at], is_signed);
    int *r = &((int[4]){0})[0];
    for (int q = 0; q < c->parts[k]; q++) r[q] = is_signed && !real(c->arg_types[at + q]) ? extended(p, c->args[at + q], c->arg_types[at + q].bits) : c->args[at + q];
    int *own = (int *)apxg_data(p, r, sizeof(int) * 4);
    args[k] = (MtNumbers){kind, c->parts[k], own};
  }
  MtKind kind = MT_VOID;
  char *why = NULL;
  if (!apxm_library_function(p, n.name, args, c->nparts, &kind, c->result, c->nresult, &why)) { if (why) refuse(c, "%s", why); free(why); return false; }
  for (int k = 0; k < c->nresult; k++) {
    bool whole = !real(c->result_types[k]);
    if (whole != (kind != MT_HALF && kind != MT_FLOAT)) return false;
    if (whole && c->result_types[k].bits < 32) c->result[k] = cut(p, c->result[k], c->result_types[k].bits);
  }
  return true;
}

// ---- Programs ----
static GxClass class_of(LlScalar s) { return real(s) ? GX_FLOAT : GX_UINT; }
static bool alone(Entry *e, GxProgram *p, Work *w, char **why) {  // a visible function: its numbers one after the other
  LlModule *m = e->module;
  int total = 0, args[256], result[64], n = apxl_parameters(m, e->body);
  const LlScalar *s;
  for (int k = 0; k < n; k++) {
    int have = apxl_parameter(m, e->body, k, &s);
    if (have < 0 || total + have > 256) { *why = strdup("its arguments are too large"); return false; }
    for (int q = 0; q < have; q++, total++) {
      args[total] = apxg_slots(p, s[q].bits > 32 ? 2 : 1);
      apxg_bind(p, GX_IN_ARGUMENT, (uint32_t)total, s[q].bits > 32, class_of(s[q]), args[total]);
    }
  }
  e->info.numbers = total;
  int gives = apxl_parameter(m, e->body, -1, &s);
  if (gives < 0 || gives > 64) { *why = strdup("its result is too large"); return false; }
  if (!apxl_translate(m, e->body, p, args, result, known, w, why)) return false;
  for (int q = 0; q < gives; q++) {  // a column of its own: one of a constant would not be written
    int r = apxg_slots(p, s[q].bits > 32 ? 2 : 1);
    apxg_emit(p, (GxInst){.op = s[q].bits > 32 ? GX_LMOV : GX_MOV, .d = r, .a = result[q]});
    apxg_bind(p, GX_OUT_RESULT, (uint32_t)q, s[q].bits > 32, class_of(s[q]), r);
  }
  return true;
}
GxProgram *apxa_program(AirLibrary *l, const char *name, const MtValue *values, int nvalues, char **why) {
  (void)values, (void)nvalues;
  char *no = NULL;
  GxProgram *p = NULL;
  Work w = {NULL};
  pthread_mutex_lock(&l->lock);
  Entry *e = entry(l, name);
  if (!e || e->why) no = strdup(e ? e->why : "there is no such function");
  else {
    p = apxg_program();
    if (alone(e, p, &w, &no)) apxg_finish(p);
    else { apxg_program_free(p); p = NULL; }
  }
  pthread_mutex_unlock(&l->lock);
  if (!p && w.why) { char *both = say("%s (%s)", no, w.why); free(no); no = both; }
  free(w.why);
  if (!p && why) *why = no; else free(no);
  return p;
}

const char *apxa_call(const GxProgram *p, int lanes, AirFill fill, AirFill take, void *context) {
  enum { AT_ONCE = 256 };
  GxMachine *m = apxg_machine(p, AT_ONCE);
  const char *failed = NULL;
  for (int from = 0; from < lanes && !failed; from += AT_ONCE) {
    int count = lanes - from < AT_ONCE ? lanes - from : AT_ONCE;
    memset(m->live, 0, AT_ONCE);
    memset(m->killed, 0, AT_ONCE);
    memset(m->live, 1, (size_t)count);
    for (int out = 0; out < 2; out++) {
      if (out) { apxg_run(m); failed = m->failed; if (failed) break; }
      for (int k = 0; k < p->nbindings; k++) {
        const GxBinding *b = &p->bindings[k];
        if (b->role == (out ? GX_OUT_RESULT : GX_IN_ARGUMENT)) (out ? take : fill)(context, (int)b->index, (GxClass)b->cls, apxg_column(m, b->slot), b->comp ? apxg_longs(m, b->slot) : NULL, from, count);
      }
    }
  }
  apxg_machine_free(m);
  return failed;
}
