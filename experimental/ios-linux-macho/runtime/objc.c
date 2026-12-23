// The Objective-C runtime for Apple-ABI images: classes stay where the image has them; what the runtime keeps about one
// hangs off the class's fourth word (Apple's cache mask, unused by compiled code). Messages: msgsend.S.
#include "host.h"

// ---- Image layouts (Apple's ABI) ----
typedef struct ApxCache { uint64_t mask, pad; struct { SEL sel; void *imp; } e[]; } ApxCache;
struct ObjcClass {
  ObjcClass *isa, *super;
  ApxCache *_Atomic cache;
  struct ClassRT *rt;
  uintptr_t data;  // ClassRO, low 3 bits flags
};
typedef struct {
  uint32_t flags, instance_start, instance_size, reserved;
  const void *ivar_layout;
  const char *name;
  void *methods, *protocols, *ivars;
  const void *weak_layout;
  void *properties;
} ClassRO;
enum { RO_META = 1, RO_ROOT = 2, RO_HAS_CXX = 4 };
typedef struct { uint32_t entsize_flags, count; } ListHeader;
typedef struct { int32_t *offset; const char *name, *type; uint32_t alignment, size; } Ivar;
typedef struct { const char *name, *attributes; } Property;
typedef struct Protocol {
  ObjcClass *isa;
  const char *name;
  struct { uint64_t count; struct Protocol *list[]; } *protocols;
  ListHeader *methods[4];  // required instance, required class, optional instance, optional class
  ListHeader *properties;
  uint32_t size, flags;
  const char **ext_types;
} Protocol;
typedef struct { const char *name; ObjcClass *cls; ListHeader *imethods, *cmethods; void *protocols; ListHeader *properties, *cproperties; } Category;

// ---- What the runtime keeps ----
typedef struct Method { SEL name; const char *types; void *imp; } Method;
typedef struct MethodList { struct MethodList *next; uint32_t count; Method m[]; } MethodList;
typedef struct PtrList { struct PtrList *next; void *ptr; } PtrList;
enum { RT_META = 1, RT_REALIZED = 2, RT_IMMORTAL = 4, RT_CUSTOM_RR = 8, RT_BLOCK = 16, RT_INITING = 32, RT_INITED = 64,
       RT_DYNAMIC = 128, RT_MISSING = 256, RT_LOADED = 512, RT_HAS_CXX = 1024 };
typedef struct ClassRT {
  const char *name;
  ClassRO *ro;
  uint32_t flags;
  uint32_t instance_size;
  ObjcClass *nonmeta, *subclasses, *next_sibling;
  MethodList *methods;     // newest (categories) first
  PtrList *categories;     // waiting for the class to be realized
  PtrList *protocols;      // Protocol lists
  PtrList *properties;     // ListHeader *
  PtrList *ivars;          // of a class made at run time: Ivar *
  void *cxx_destruct, *cxx_construct;
  pthread_t init_thread;
  ApxImage *image;
} ClassRT;

typedef struct { _Atomic uint32_t rc; _Atomic uint32_t flags; uint64_t extra; } Header;  // 16 bytes before each object
enum { OBJ_DEALLOCATING = 1, OBJ_WEAK = 2, OBJ_ASSOC = 4 };
#define HDR(o) ((Header *)(o) - 1)

static struct { uint64_t mask, pad; struct { SEL sel; void *imp; } e[1]; } empty_cache;  // an ApxCache with no entry
#define EMPTY_CACHE ((ApxCache *)(void *)&empty_cache)
ObjcClass _NSConcreteStackBlock, _NSConcreteGlobalBlock, _NSConcreteMallocBlock;
static ObjcClass block_metas[3];
static pthread_mutex_t rt_lock;  // recursive
static pthread_cond_t init_cond = PTHREAD_COND_INITIALIZER;
static ObjcClass *cls_NSObject, *cls_Protocol;
extern void apx_forward_imp(void);

#define LOCK() pthread_mutex_lock(&rt_lock)
#define UNLOCK() pthread_mutex_unlock(&rt_lock)

// ---- String maps ----
typedef struct { const char **k; void **v; size_t cap, n; } Map;
static uint64_t str_hash(const char *s) {
  uint64_t h = 1469598103934665603ULL;
  for (; *s; s++) h = (h ^ (uint8_t)*s) * 1099511628211ULL;
  return h ^ (h >> 29);
}
static void **map_slot(Map *m, const char *key, bool add) {
  if (add && (m->n + 1) * 4 > m->cap * 3) {
    Map old = *m;
    m->cap = old.cap ? old.cap * 2 : 1024;
    m->k = calloc(m->cap, sizeof *m->k);
    m->v = calloc(m->cap, sizeof *m->v);
    m->n = 0;
    for (size_t i = 0; i < old.cap; i++)
      if (old.k[i]) *map_slot(m, old.k[i], true) = old.v[i];
    free(old.k);
    free(old.v);
  }
  if (!m->cap) return NULL;
  size_t i = str_hash(key) & (m->cap - 1);
  while (m->k[i]) {
    if (!strcmp(m->k[i], key)) return &m->v[i];
    i = (i + 1) & (m->cap - 1);
  }
  if (!add) return NULL;
  m->k[i] = key;
  m->n++;
  return &m->v[i];
}
static Map selectors, classes, protocols, missing_classes;

static SEL sel_intern(const char *name, bool copy) {
  if (!name) return NULL;
  LOCK();
  void **slot = map_slot(&selectors, name, false);
  if (!slot) {
    if (copy) name = strdup(name);
    slot = map_slot(&selectors, name, true);
    *slot = (void *)name;
  }
  SEL s = *slot;
  UNLOCK();
  return s;
}
SEL sel_registerName(const char *name) { return sel_intern(name, true); }
static const char *sel_getName(SEL s) { return s ? s : "<null selector>"; }
static int sel_isEqual(SEL a, SEL b) { return a == b; }
#define SELECTOR(var, name) static SEL var; if (!var) var = sel_registerName(name)

// ---- Method lists ----
static inline ListHeader *list(void *p) { return (ListHeader *)((uintptr_t)p & ~1ULL); }

static void add_methods(ObjcClass *cls, ListHeader *l) {
  if (!l || !l->count) return;
  bool relative = l->entsize_flags & 0x80000000u, direct = l->entsize_flags & 0x40000000u;
  uint32_t entsize = l->entsize_flags & 0xfffc;
  MethodList *ml = malloc(sizeof *ml + l->count * sizeof(Method));
  ml->count = l->count;
  uint8_t *p = (uint8_t *)(l + 1);
  for (uint32_t i = 0; i < l->count; i++, p += entsize) {
    if (relative) {
      int32_t *r = (int32_t *)p;
      uint8_t *name = (uint8_t *)&r[0] + r[0];
      ml->m[i] = (Method){sel_intern(direct ? (const char *)name : *(const char **)name, false),
                          (const char *)&r[1] + r[1], (uint8_t *)&r[2] + r[2]};
    } else {
      Method *m = (Method *)p;
      ml->m[i] = (Method){sel_intern(m->name, false), m->types, m->imp};
    }
  }
  ml->next = cls->rt->methods;
  cls->rt->methods = ml;
}
static Method *own_method(ObjcClass *cls, SEL sel) {
  for (MethodList *l = cls->rt->methods; l; l = l->next)
    for (uint32_t i = 0; i < l->count; i++)
      if (l->m[i].name == sel) return &l->m[i];
  return NULL;
}
static void push(PtrList **head, void *ptr) {
  if (!ptr) return;
  PtrList *n = malloc(sizeof *n);
  *n = (PtrList){*head, ptr};
  *head = n;
}

// ---- Classes ----
static ClassRT *make_rt(ObjcClass *cls, const char *name, bool meta) {
  ClassRT *rt = calloc(1, sizeof *rt);
  rt->name = name;
  rt->flags = meta ? RT_META : 0;
  rt->nonmeta = meta ? NULL : cls;
  cls->rt = rt;
  cls->cache = EMPTY_CACHE;
  return rt;
}
static bool is_meta(ObjcClass *c) { return c->rt && (c->rt->flags & RT_META); }

static bool own_rr(ObjcClass *cls) {
  static const char *const names[] = {"retain", "release", "autorelease"};
  for (int i = 0; i < 3; i++)
    if (own_method(cls, sel_registerName(names[i]))) return true;
  return false;
}

// Reads the class's tables, moves its ivars past its superclass's real size, attaches waiting categories.
static void realize(ObjcClass *cls) {
  if (!cls || !cls->rt || (cls->rt->flags & RT_REALIZED)) return;
  LOCK();
  ClassRT *rt = cls->rt;
  if (rt->flags & RT_REALIZED) { UNLOCK(); return; }
  if (cls->super) realize(cls->super);
  ClassRO *ro = rt->ro;
  bool meta = rt->flags & RT_META;
  if (ro) {
    uint32_t size = ro->instance_size;
    ListHeader *ivars = ro->ivars;
    if (cls->super && cls->super->rt && !meta) {
      uint32_t super_size = cls->super->rt->instance_size;
      if (super_size > ro->instance_start) {
        uint32_t diff = super_size - ro->instance_start, align = 1;
        uint8_t *p = (uint8_t *)(ivars + 1);
        for (uint32_t i = 0; ivars && i < ivars->count; i++) {
          Ivar *iv = (Ivar *)(p + i * ivars->entsize_flags);
          uint32_t a = iv->alignment == ~0u ? 8 : 1u << (iv->alignment & 31);
          if (a > align) align = a;
        }
        diff = (diff + align - 1) & ~(align - 1);
        for (uint32_t i = 0; ivars && i < ivars->count; i++) {
          Ivar *iv = (Ivar *)(p + i * ivars->entsize_flags);
          if (iv->offset) *iv->offset += (int32_t)diff;
        }
        size += diff;
      }
    }
    rt->instance_size = size;
    add_methods(cls, list(ro->methods));
    push(&rt->protocols, ro->protocols);
    push(&rt->properties, list(ro->properties));
  }
  // Oldest first, so the last one loaded wins.
  PtrList *in_order = NULL;
  for (PtrList *n = rt->categories, *next; n; n = next) { next = n->next; n->next = in_order; in_order = n; }
  for (PtrList *n = in_order; n; n = n->next) {
    Category *cat = n->ptr;
    add_methods(cls, list(meta ? cat->cmethods : cat->imethods));
    push(&rt->protocols, cat->protocols);
    push(&rt->properties, list(meta ? NULL : cat->properties));
  }
  rt->categories = NULL;
  ObjcClass *super = cls->super;
  if (super && super->rt) {
    rt->next_sibling = super->rt->subclasses;
    super->rt->subclasses = cls;
    rt->flags |= super->rt->flags & (RT_CUSTOM_RR | RT_IMMORTAL | RT_BLOCK | RT_HAS_CXX);
  }
  if (!meta) {
    SELECTOR(s_destruct, ".cxx_destruct");
    SELECTOR(s_construct, ".cxx_construct");
    Method *d = own_method(cls, s_destruct), *c = own_method(cls, s_construct);
    rt->cxx_destruct = d ? d->imp : NULL;
    rt->cxx_construct = c ? c->imp : NULL;
    if (c) rt->flags |= RT_HAS_CXX;
    if (super && own_rr(cls)) rt->flags |= RT_CUSTOM_RR;
  }
  if (meta) rt->flags |= RT_IMMORTAL;  // class objects
  rt->flags |= RT_REALIZED;
  if (!meta) realize(cls->isa);
  UNLOCK();
}

ObjcClass *objc_lookUpClass(const char *name) {
  if (!name) return NULL;
  LOCK();
  void **slot = map_slot(&classes, name, false);
  ObjcClass *c = slot ? *slot : NULL;
  UNLOCK();
  return c;
}
static ObjcClass *objc_getMetaClass(const char *name) {
  ObjcClass *c = objc_lookUpClass(name);
  return c ? c->isa : NULL;
}

static void flush_caches(ObjcClass *cls) {
  cls->cache = EMPTY_CACHE;  // the old one may be in use by another thread: left to leak, it is small
  for (ObjcClass *s = cls->rt->subclasses; s; s = s->rt->next_sibling) flush_caches(s);
}
static void attach_category(ObjcClass *cls, Category *cat, bool meta) {
  ClassRT *rt = cls->rt;
  if (!(rt->flags & RT_REALIZED)) { push(&rt->categories, cat); return; }
  add_methods(cls, list(meta ? cat->cmethods : cat->imethods));
  push(&rt->protocols, cat->protocols);
  push(&rt->properties, list(meta ? NULL : cat->properties));
  flush_caches(cls);
}

static void cache_fill(ObjcClass *cls, SEL sel, void *imp) {
  LOCK();
  ApxCache *c = cls->cache;
  size_t used = c == EMPTY_CACHE ? 0 : c->pad;
  if (c == EMPTY_CACHE || (used + 1) * 4 > (c->mask + 1) * 3) {
    size_t cap = c == EMPTY_CACHE ? 16 : (c->mask + 1) * 2;
    ApxCache *n = calloc(1, sizeof *n + cap * sizeof n->e[0]);
    n->mask = cap - 1;
    for (size_t i = 0; c != EMPTY_CACHE && i <= c->mask; i++) {
      if (!c->e[i].sel) continue;
      size_t j = ((uintptr_t)c->e[i].sel >> 3) & n->mask;
      while (n->e[j].sel) j = (j + 1) & n->mask;
      n->e[j].sel = c->e[i].sel;
      n->e[j].imp = c->e[i].imp;
      n->pad++;
    }
    atomic_store_explicit(&cls->cache, n, memory_order_release);
    c = n;
  }
  size_t j = ((uintptr_t)sel >> 3) & c->mask;
  while (c->e[j].sel && c->e[j].sel != sel) j = (j + 1) & c->mask;
  if (!c->e[j].sel) {
    c->e[j].imp = imp;
    atomic_store_explicit((_Atomic(SEL) *)&c->e[j].sel, sel, memory_order_release);
    c->pad++;
  }
  UNLOCK();
}

static Method *find_method(ObjcClass *cls, SEL sel) {
  for (ObjcClass *c = cls; c; c = c->super) {
    realize(c);
    if (!c->rt) return NULL;
    Method *m = own_method(c, sel);
    if (m) return m;
  }
  return NULL;
}

static void initialized(ClassRT **rt) {  // also when +initialize throws, as on iOS
  LOCK();
  (*rt)->flags = ((*rt)->flags & ~(uint32_t)RT_INITING) | RT_INITED;
  pthread_cond_broadcast(&init_cond);
  UNLOCK();
}
static void initialize(ObjcClass *cls) {
  if (atomic_load((_Atomic uint32_t *)&cls->rt->flags) & RT_INITED) return;
  if (cls->super && cls->super->rt) initialize(cls->super);
  LOCK();
  ClassRT *rt = cls->rt;
  while ((rt->flags & RT_INITING) && !pthread_equal(rt->init_thread, pthread_self())) pthread_cond_wait(&init_cond, &rt_lock);
  if (rt->flags & (RT_INITED | RT_INITING)) { UNLOCK(); return; }
  rt->flags |= RT_INITING;
  rt->init_thread = pthread_self();
  SELECTOR(s_init, "initialize");
  Method *m = find_method(cls->isa, s_init);
  UNLOCK();
  ClassRT *done __attribute__((cleanup(initialized), unused)) = rt;
  if (m) ((void (*)(id, SEL))m->imp)((id)cls, s_init);
}

// Slow path of a message. Never NULL.
void *apx_objc_lookup(id self, SEL sel, ObjcClass *cls) {
  if (!cls->rt)
    apx_fail(134, "message %s to %p, whose class %p is not a class (a released or foreign object?)", sel, self, (void *)cls);
  realize(cls);
  ObjcClass *owner = is_meta(cls) ? cls->rt->nonmeta : cls;
  if (owner) initialize(owner);
  Method *m = find_method(cls, sel);
  if (!m) {
    // +resolveInstanceMethod: / +resolveClassMethod: (Core Data and hand-written dynamic accessors)
    SELECTOR(s_ri, "resolveInstanceMethod:");
    SELECTOR(s_rc, "resolveClassMethod:");
    SEL r = is_meta(cls) ? s_rc : s_ri;
    if (sel != s_ri && sel != s_rc && owner && find_method(owner->isa, r)) {
      ((int (*)(id, SEL, SEL))objc_msgSend)((id)owner, r, sel);
      m = find_method(cls, sel);
    }
  }
  void *imp = m ? m->imp : (void *)apx_forward_imp;
  cache_fill(cls, sel, imp);
  return imp;
}

static int (*forward_handler)(id, SEL, void *);
void apx_set_forward_handler(int (*h)(id, SEL, void *)) { forward_handler = h; }

static const char *describe(id obj, char *buf, size_t cap, SEL sel) {
  ObjcClass *cls = *(ObjcClass **)obj;
  bool meta = is_meta(cls);
  snprintf(buf, cap, "%c[%s %s]", meta ? '+' : '-', cls->rt->name, sel);
  return buf;
}

// See apx_forward_imp (msgsend.S).
id apx_objc_forward(uint64_t *frame) {
  id self = (id)frame[0];
  SEL sel = (SEL)frame[1];
  ObjcClass *cls = *(ObjcClass **)self;
  SELECTOR(s_target, "forwardingTargetForSelector:");
  if (sel != s_target && find_method(cls, s_target)) {
    id target = ((id(*)(id, SEL, SEL))objc_msgSend)(self, s_target, sel);
    if (target && target != self) return target;
  }
  if (forward_handler && forward_handler(self, sel, frame)) return NULL;
  char what[512];
  apx_gap(describe(self, what, sizeof what, sel));
  memset(frame, 0, 16);
  memset((uint8_t *)frame + 80, 0, 64);
  return NULL;
}

static void init_pair(ObjcClass *cls, ObjcClass *meta, ObjcClass *super, const char *name) {
  ObjcClass *root = super;
  while (root && root->super) root = root->super;
  *cls = (ObjcClass){.isa = meta, .super = super};
  *meta = (ObjcClass){.isa = root ? root->isa : meta, .super = super ? super->isa : cls};
  make_rt(cls, name, false);
  make_rt(meta, name, true)->nonmeta = cls;
  cls->rt->instance_size = super && super->rt ? super->rt->instance_size : 8;
  meta->rt->instance_size = sizeof(ObjcClass);
  cls->rt->flags |= RT_DYNAMIC;
  meta->rt->flags |= RT_DYNAMIC;
}
ObjcClass *objc_allocateClassPair(ObjcClass *super, const char *name, size_t extra) {
  (void)extra;
  if (super) realize(super);
  if (!name || objc_lookUpClass(name)) return NULL;
  ObjcClass *cls = calloc(1, sizeof *cls), *meta = calloc(1, sizeof *meta);
  init_pair(cls, meta, super, strdup(name));
  return cls;
}
void objc_registerClassPair(ObjcClass *cls) {
  LOCK();
  realize(cls);
  *map_slot(&classes, cls->rt->name, true) = cls;
  UNLOCK();
}
static void objc_disposeClassPair(ObjcClass *cls) {
  LOCK();
  void **slot = map_slot(&classes, cls->rt->name, false);
  if (slot && *slot == cls) *slot = NULL;
  UNLOCK();
}

void *apx_class_symbol(const char *name, bool meta) {
  ObjcClass *c = objc_lookUpClass(name);
  if (!c) {
    // Our stand-in for a class the frameworks lack: made while images are being bound, so its superclass is set in
    // apx_objc_init, and it is never found by name, as on a system without it.
    void **slot = map_slot(&missing_classes, strdup(name), true);
    if (!*slot) {
      ObjcClass *cls = calloc(1, sizeof *cls), *m = calloc(1, sizeof *m);
      init_pair(cls, m, cls_NSObject, strdup(name));
      cls->rt->flags |= RT_MISSING;
      *slot = cls;
      char what[300];
      snprintf(what, sizeof what, "class %s", name);
      apx_gap(what);
    }
    c = *slot;
  }
  return meta ? c->isa : c;
}

// ---- Class queries ----
ObjcClass *object_getClass(id o) { return o ? *(ObjcClass **)o : NULL; }
static ObjcClass *object_setClass(id o, ObjcClass *c) {
  if (!o) return NULL;
  realize(c);
  return atomic_exchange((_Atomic(ObjcClass *) *)o, c);
}
static const char *class_getName(ObjcClass *c) { return c && c->rt ? c->rt->name : "nil"; }
const char *object_getClassName(id o) { return class_getName(object_getClass(o)); }
ObjcClass *class_getSuperclass(ObjcClass *c) { return c ? c->super : NULL; }
static int class_isMetaClass(ObjcClass *c) { return c && is_meta(c); }
static size_t class_getInstanceSize(ObjcClass *c) {
  if (!c) return 0;
  realize(c);
  return (c->rt->instance_size + 7) & ~7ul;
}
static Method *class_getInstanceMethod(ObjcClass *c, SEL s) {
  if (!c || !s) return NULL;
  Method *m = find_method(c, s);
  if (!m && !is_meta(c)) { apx_objc_lookup((id)c, s, c); m = find_method(c, s); }  // resolveInstanceMethod:
  return m;
}
static Method *class_getClassMethod(ObjcClass *c, SEL s) { return c ? class_getInstanceMethod(is_meta(c) ? c : c->isa, s) : NULL; }
int class_respondsToSelector(ObjcClass *c, SEL s) {
  return c && s && apx_objc_lookup((id)c, s, c) != (void *)apx_forward_imp;
}
static void *class_getMethodImplementation(ObjcClass *c, SEL s) { return c && s ? apx_objc_lookup((id)c, s, c) : NULL; }
static SEL method_getName(Method *m) { return m ? m->name : NULL; }
static void *method_getImplementation(Method *m) { return m ? m->imp : NULL; }
static const char *method_getTypeEncoding(Method *m) { return m ? m->types : NULL; }

static const char *skip_type(const char *t) {
  while (strchr("rnNoORVA", *t) && *t) t++;
  if (*t == '^') return skip_type(t + 1);
  if (*t == '@') {
    t++;
    if (*t == '?') { t++; if (*t == '<') { int d = 0; do { d += *t == '<'; d -= *t == '>'; t++; } while (*t && d); } }
    else if (*t == '"') { t = strchr(t + 1, '"'); return t ? t + 1 : ""; }
    return t;
  }
  if (*t == '{' || *t == '(' || *t == '[') {
    int depth = 0;
    do {
      if (*t == '{' || *t == '(' || *t == '[') depth++;
      if (*t == '}' || *t == ')' || *t == ']') depth--;
      t++;
    } while (*t && depth);
    return t;
  }
  if (*t == 'b') { t++; while (*t >= '0' && *t <= '9') t++; return t; }
  return *t ? t + 1 : t;
}
static char *nth_type(const char *t, int n) {
  if (!t) return NULL;
  for (int i = 0; *t; i++) {
    const char *end = skip_type(t);
    if (i == n) return strndup(t, (size_t)(end - t));
    t = end;
    while ((*t >= '0' && *t <= '9') || *t == '-' || *t == '+') t++;
  }
  return NULL;
}
static unsigned method_getNumberOfArguments(Method *m) {
  if (!m) return 0;
  unsigned n = 0;
  for (char *s; (s = nth_type(m->types, (int)n + 1)); n++) free(s);
  return n;
}
static char *method_copyReturnType(Method *m) { return m ? nth_type(m->types, 0) : NULL; }
static char *method_copyArgumentType(Method *m, unsigned i) { return m ? nth_type(m->types, (int)i + 1) : NULL; }

static ObjcClass *owner_of(Method *m) {
  for (size_t i = 0; i < classes.cap; i++) {
    ObjcClass *c = classes.k[i] ? classes.v[i] : NULL;
    for (int k = 0; c && k < 2; k++, c = c->isa)
      for (MethodList *l = c->rt->methods; l; l = l->next)
        if (m >= l->m && m < l->m + l->count) return c;
  }
  return NULL;
}
static void *method_setImplementation(Method *m, void *imp) {
  if (!m) return NULL;
  LOCK();
  void *old = m->imp;
  m->imp = imp;
  ObjcClass *c = owner_of(m);
  if (c) flush_caches(c);
  UNLOCK();
  return old;
}
static void method_exchangeImplementations(Method *a, Method *b) {
  if (!a || !b) return;
  LOCK();
  void *ia = a->imp;
  method_setImplementation(a, b->imp);
  method_setImplementation(b, ia);
  UNLOCK();
}
static void insert_method(ObjcClass *cls, SEL sel, void *imp, const char *types) {
  MethodList *l = malloc(sizeof *l + sizeof(Method));
  l->count = 1;
  l->m[0] = (Method){sel, types ? strdup(types) : "", imp};
  l->next = cls->rt->methods;
  cls->rt->methods = l;
  if (!is_meta(cls) && own_rr(cls)) cls->rt->flags |= RT_CUSTOM_RR;
  flush_caches(cls);
}
int class_addMethod(ObjcClass *cls, SEL sel, void *imp, const char *types) {
  if (!cls || !sel || !imp) return 0;
  LOCK();
  realize(cls);
  int added = !own_method(cls, sel);
  if (added) insert_method(cls, sel, imp, types);
  UNLOCK();
  return added;
}
static void *class_replaceMethod(ObjcClass *cls, SEL sel, void *imp, const char *types) {
  if (!cls || !sel) return NULL;
  LOCK();
  realize(cls);
  Method *m = own_method(cls, sel);
  void *old = m ? m->imp : NULL;
  if (m) { m->imp = imp; flush_caches(cls); } else insert_method(cls, sel, imp, types);
  UNLOCK();
  return old;
}
static Method **class_copyMethodList(ObjcClass *cls, unsigned *count) {
  if (count) *count = 0;
  if (!cls) return NULL;
  realize(cls);
  LOCK();
  size_t n = 0;
  for (MethodList *l = cls->rt->methods; l; l = l->next) n += l->count;
  Method **out = n ? malloc((n + 1) * sizeof *out) : NULL;
  size_t k = 0;
  for (MethodList *l = cls->rt->methods; l; l = l->next)
    for (uint32_t i = 0; i < l->count; i++) out[k++] = &l->m[i];
  if (out) out[k] = NULL;
  if (count) *count = (unsigned)n;
  UNLOCK();
  return out;
}

// ---- Ivars and properties ----
static Ivar **class_copyIvarList(ObjcClass *cls, unsigned *count) {
  if (count) *count = 0;
  if (!cls) return NULL;
  realize(cls);
  ListHeader *l = cls->rt->ro ? cls->rt->ro->ivars : NULL;
  size_t n = l ? l->count : 0, k = 0;
  for (PtrList *p = cls->rt->ivars; p; p = p->next) n++;
  if (!n) return NULL;
  Ivar **out = calloc(n + 1, sizeof *out);
  for (uint32_t i = 0; l && i < l->count; i++) out[k++] = (Ivar *)((uint8_t *)(l + 1) + i * l->entsize_flags);
  for (PtrList *p = cls->rt->ivars; p; p = p->next) out[k++] = p->ptr;
  if (count) *count = (unsigned)n;
  return out;
}
static Ivar *class_getInstanceVariable(ObjcClass *cls, const char *name) {
  for (ObjcClass *c = cls; c && name; c = c->super) {
    unsigned n;
    Ivar **l = class_copyIvarList(c, &n), *found = NULL;
    for (unsigned i = 0; i < n && !found; i++)
      if (l[i]->name && !strcmp(l[i]->name, name)) found = l[i];
    free(l);
    if (found) return found;
  }
  return NULL;
}
static int class_addIvar(ObjcClass *cls, const char *name, size_t size, uint8_t align, const char *type) {
  if (!cls || !(cls->rt->flags & RT_DYNAMIC) || (cls->rt->flags & RT_REALIZED) || !name) return 0;
  uint32_t a = 1u << (align & 31), off = (cls->rt->instance_size + a - 1) & ~(a - 1);
  Ivar *iv = malloc(sizeof *iv);
  *iv = (Ivar){malloc(4), strdup(name), strdup(type ? type : ""), align, (uint32_t)size};
  *iv->offset = (int32_t)off;
  cls->rt->instance_size = off + (uint32_t)size;
  push(&cls->rt->ivars, iv);
  return 1;
}
static const char *ivar_getName(Ivar *iv) { return iv ? iv->name : NULL; }
static const char *ivar_getTypeEncoding(Ivar *iv) { return iv ? iv->type : NULL; }
static ptrdiff_t ivar_getOffset(Ivar *iv) { return iv ? *iv->offset : 0; }
static id object_getIvar(id o, Ivar *iv) { return o && iv ? *(id *)((uint8_t *)o + *iv->offset) : NULL; }
static void object_setIvar(id o, Ivar *iv, id v) {
  // Assigns without retaining, as for an ivar of unknown ownership; KVC retains for itself.
  if (o && iv) *(id *)((uint8_t *)o + *iv->offset) = v;
}

static Property **copy_properties(PtrList *lists, unsigned *count) {
  size_t n = 0, k = 0;
  for (PtrList *p = lists; p; p = p->next) n += ((ListHeader *)p->ptr)->count;
  if (count) *count = (unsigned)n;
  if (!n) return NULL;
  Property **out = calloc(n + 1, sizeof *out);
  for (PtrList *p = lists; p; p = p->next) {
    ListHeader *l = p->ptr;
    for (uint32_t i = 0; i < l->count; i++) out[k++] = (Property *)((uint8_t *)(l + 1) + i * l->entsize_flags);
  }
  return out;
}
static Property **class_copyPropertyList(ObjcClass *cls, unsigned *count) {
  if (count) *count = 0;
  if (!cls) return NULL;
  realize(cls);
  return copy_properties(cls->rt->properties, count);
}
static Property *class_getProperty(ObjcClass *cls, const char *name) {
  for (ObjcClass *c = cls; c && name; c = c->super) {
    unsigned n;
    Property **l = class_copyPropertyList(c, &n), *found = NULL;
    for (unsigned i = 0; i < n && !found; i++)
      if (!strcmp(l[i]->name, name)) found = l[i];
    free(l);
    if (found) return found;
  }
  return NULL;
}
static const char *property_getName(Property *p) { return p ? p->name : NULL; }
static const char *property_getAttributes(Property *p) { return p ? p->attributes : NULL; }
static char *property_copyAttributeValue(Property *p, const char *name) {
  if (!p || !name) return NULL;
  size_t nl = strlen(name);
  for (const char *a = p->attributes; a && *a;) {
    const char *end = a;
    bool quoted = false;
    while (*end && (quoted || *end != ',')) quoted ^= *end++ == '"';
    if (!strncmp(a, name, nl)) return strndup(a + nl, (size_t)(end - a) - nl);
    a = *end ? end + 1 : end;
  }
  return NULL;
}

// ---- Protocols ----
static Protocol *canonical(Protocol *p) {
  if (!p) return NULL;
  void **slot = map_slot(&protocols, p->name, false);
  return slot && *slot ? *slot : p;
}
static Protocol *objc_getProtocol(const char *name) {
  LOCK();
  void **slot = name ? map_slot(&protocols, name, false) : NULL;
  Protocol *p = slot ? *slot : NULL;
  UNLOCK();
  return p;
}
static int protocol_isEqual(Protocol *a, Protocol *b) { return a == b || (a && b && !strcmp(a->name, b->name)); }
static int protocol_conformsToProtocol(Protocol *p, Protocol *want) {
  if (!p || !want) return 0;
  p = canonical(p);
  if (protocol_isEqual(p, want)) return 1;
  for (uint64_t i = 0; p->protocols && i < p->protocols->count; i++)
    if (protocol_conformsToProtocol(p->protocols->list[i], want)) return 1;
  return 0;
}
typedef struct { uint64_t count; Protocol *list[]; } ProtocolList;
static int class_conformsToProtocol(ObjcClass *cls, Protocol *want) {  // own protocols only, like Apple's
  if (!cls || !want) return 0;
  realize(cls);
  for (PtrList *p = cls->rt->protocols; p; p = p->next) {
    ProtocolList *l = p->ptr;
    for (uint64_t i = 0; i < l->count; i++)
      if (protocol_conformsToProtocol(l->list[i], want)) return 1;
  }
  return 0;
}
static int class_addProtocol(ObjcClass *cls, Protocol *p) {
  if (!cls || !p || class_conformsToProtocol(cls, p)) return 0;
  ProtocolList *l = malloc(sizeof *l + sizeof p);
  l->count = 1;
  l->list[0] = p;
  LOCK();
  push(&cls->rt->protocols, l);
  UNLOCK();
  return 1;
}
static Protocol **class_copyProtocolList(ObjcClass *cls, unsigned *count) {
  if (count) *count = 0;
  if (!cls) return NULL;
  realize(cls);
  size_t n = 0, k = 0;
  for (PtrList *p = cls->rt->protocols; p; p = p->next) n += ((ProtocolList *)p->ptr)->count;
  if (count) *count = (unsigned)n;
  if (!n) return NULL;
  Protocol **out = calloc(n + 1, sizeof *out);
  for (PtrList *p = cls->rt->protocols; p; p = p->next) {
    ProtocolList *l = p->ptr;
    for (uint64_t i = 0; i < l->count; i++) out[k++] = canonical(l->list[i]);
  }
  return out;
}
static const char *protocol_getName(Protocol *p) { return p ? p->name : NULL; }
typedef struct { SEL name; const char *types; } MethodDesc;
static MethodDesc *protocol_copyMethodDescriptionList(Protocol *p, int required, int instance, unsigned *count) {
  if (count) *count = 0;
  p = canonical(p);
  ListHeader *l = p ? list(p->methods[(required & 1 ? 0 : 2) + (instance & 1 ? 0 : 1)]) : NULL;
  if (!l || !l->count) return NULL;
  bool relative = l->entsize_flags & 0x80000000u;
  MethodDesc *out = calloc(l->count + 1, sizeof *out);
  uint8_t *q = (uint8_t *)(l + 1);
  for (uint32_t i = 0; i < l->count; i++, q += l->entsize_flags & 0xfffc) {
    if (relative) {
      int32_t *r = (int32_t *)q;
      out[i] = (MethodDesc){sel_intern(*(const char **)((uint8_t *)&r[0] + r[0]), false), (const char *)&r[1] + r[1]};
    } else {
      out[i] = (MethodDesc){sel_intern(((Method *)q)->name, false), ((Method *)q)->types};
    }
  }
  if (count) *count = l->count;
  return out;
}
static MethodDesc protocol_getMethodDescription(Protocol *p, SEL sel, int required, int instance) {
  unsigned n;
  MethodDesc *l = protocol_copyMethodDescriptionList(p, required, instance, &n), found = {0};
  for (unsigned i = 0; i < n; i++)
    if (l[i].name == sel) found = l[i];
  free(l);
  p = canonical(p);
  for (uint64_t i = 0; !found.name && p && p->protocols && i < p->protocols->count; i++)
    found = protocol_getMethodDescription(p->protocols->list[i], sel, required, instance);
  return found;
}
static Property **protocol_copyPropertyList(Protocol *p, unsigned *count) {
  p = canonical(p);
  PtrList one = {NULL, p ? list(p->properties) : NULL};
  if (count) *count = 0;
  return one.ptr ? copy_properties(&one, count) : NULL;
}

static int objc_getClassList(ObjcClass **buf, int cap) {
  LOCK();
  int n = 0;
  for (size_t i = 0; i < classes.cap; i++)
    if (classes.k[i] && classes.v[i]) { if (buf && n < cap) buf[n] = classes.v[i]; n++; }
  UNLOCK();
  return n;
}
static ObjcClass **objc_copyClassList(unsigned *count) {
  int n = objc_getClassList(NULL, 0);
  ObjcClass **out = calloc((size_t)n + 1, sizeof *out);
  objc_getClassList(out, n);
  if (count) *count = (unsigned)n;
  return out;
}

// ---- Objects ----
id class_createInstance(ObjcClass *cls, size_t extra) {
  if (!cls) return NULL;
  realize(cls);
  size_t size = ((size_t)cls->rt->instance_size + 7) & ~7ul;
  Header *h = calloc(1, sizeof *h + size + extra);
  if (!h) apx_fail(134, "out of memory allocating %s", cls->rt->name);
  h->rc = 1;
  h->extra = size;
  id obj = h + 1;
  *(ObjcClass **)obj = cls;
  if (cls->rt->flags & RT_HAS_CXX) {
    ObjcClass *chain[64];
    int n = 0;
    for (ObjcClass *c = cls; c && n < 64; c = c->super)
      if (c->rt->cxx_construct) chain[n++] = c;
    while (n--) ((id(*)(id, SEL))chain[n]->rt->cxx_construct)(obj, ".cxx_construct");
  }
  return obj;
}
void *apx_extra_bytes(void *obj) { return (uint8_t *)obj + HDR(obj)->extra; }
void apx_class_set_immortal(void *cls) {
  realize(cls);
  ((ObjcClass *)cls)->rt->flags |= RT_IMMORTAL;
}
static inline uint32_t obj_flags(id o) {
  ObjcClass *c = *(ObjcClass **)o;
  if (!c || !c->rt) apx_fail(134, "retain or release of %p, which is not an object (released too often?)", o);
  if (!(c->rt->flags & RT_REALIZED)) realize(c);
  return c->rt->flags;
}

id _objc_rootRetain(id o) {
  if (o && !(obj_flags(o) & RT_IMMORTAL)) atomic_fetch_add_explicit(&HDR(o)->rc, 1, memory_order_relaxed);
  return o;
}
static int root_try_retain(id o) {
  if (obj_flags(o) & RT_IMMORTAL) return 1;
  if (atomic_load(&HDR(o)->flags) & OBJ_DEALLOCATING) return 0;
  uint32_t rc = atomic_load(&HDR(o)->rc);
  while (rc)
    if (atomic_compare_exchange_weak(&HDR(o)->rc, &rc, rc + 1)) return 1;
  return 0;
}
static void block_dispose(ApxBlock *b);
void _objc_rootRelease(id o) {
  if (!o) return;
  uint32_t f = obj_flags(o);
  if (f & RT_IMMORTAL) return;
  Header *h = HDR(o);
  if (atomic_fetch_sub_explicit(&h->rc, 1, memory_order_acq_rel) != 1) return;
  if (atomic_fetch_or(&h->flags, OBJ_DEALLOCATING) & OBJ_DEALLOCATING) return;  // balanced retain/release in dealloc
  if (f & RT_BLOCK) { block_dispose(o); return; }
  SELECTOR(s_dealloc, "dealloc");
  ((void (*)(id, SEL))objc_msgSend)(o, s_dealloc);
}
id objc_retain(id o) {
  if (!o) return NULL;
  if (obj_flags(o) & RT_CUSTOM_RR) { SELECTOR(s, "retain"); return ((id(*)(id, SEL))objc_msgSend)(o, s); }
  return _objc_rootRetain(o);
}
void objc_release(id o) {
  if (!o) return;
  if (obj_flags(o) & RT_CUSTOM_RR) { SELECTOR(s, "release"); ((void (*)(id, SEL))objc_msgSend)(o, s); return; }
  _objc_rootRelease(o);
}
static uintptr_t _objc_rootRetainCount(id o) { return obj_flags(o) & RT_IMMORTAL ? (uintptr_t)-1 : HDR(o)->rc; }

// ---- Autorelease pools ----
static __thread struct { id *v; size_t n, cap; } pool;
static void pool_add(id o) {
  if (pool.n == pool.cap) pool.v = realloc(pool.v, (pool.cap = pool.cap ? pool.cap * 2 : 256) * sizeof(id));
  pool.v[pool.n++] = o;
}
void *objc_autoreleasePoolPush(void) { pool_add(NULL); return (void *)pool.n; }
void objc_autoreleasePoolPop(void *token) {
  size_t to = (size_t)token;
  if (!to) return;
  while (pool.n >= to) {  // releasing may autorelease more
    id o = pool.v[--pool.n];
    if (o) objc_release(o);
  }
}
void apx_autorelease_thread_exit(void) { objc_autoreleasePoolPop((void *)1); free(pool.v); pool.v = NULL; pool.cap = 0; }
id _objc_rootAutorelease(id o) {
  if (o && !(obj_flags(o) & RT_IMMORTAL)) pool_add(o);
  return o;
}
id objc_autorelease(id o) {
  if (!o) return NULL;
  if (obj_flags(o) & RT_CUSTOM_RR) { SELECTOR(s, "autorelease"); return ((id(*)(id, SEL))objc_msgSend)(o, s); }
  return _objc_rootAutorelease(o);
}
static id objc_retainAutorelease(id o) { return objc_autorelease(objc_retain(o)); }
static id same_object(id o) { return o; }  // objc_unsafeClaimAutoreleasedReturnValue: +0 either way

static void objc_storeStrong(id *loc, id o) {
  id old = *loc;
  if (old == o) return;
  objc_retain(o);
  *loc = o;
  objc_release(old);
}

// ---- Weak references: object -> its locations ----
typedef struct WeakEntry { struct WeakEntry *next; id obj; id **locs; size_t n, cap; } WeakEntry;
#define WEAK_BUCKETS 4096
static WeakEntry *weak_table[WEAK_BUCKETS];
static pthread_mutex_t weak_lock = PTHREAD_MUTEX_INITIALIZER;
static WeakEntry **weak_find(id o) {
  WeakEntry **p = &weak_table[((uintptr_t)o >> 4) % WEAK_BUCKETS];
  while (*p && (*p)->obj != o) p = &(*p)->next;
  return p;
}
static void weak_unregister(id o, id *loc) {
  WeakEntry *e = o ? *weak_find(o) : NULL;
  for (size_t i = 0; e && i < e->n; i++)
    if (e->locs[i] == loc) { e->locs[i] = e->locs[--e->n]; return; }
}
static id weak_register(id o, id *loc) {  // weak_lock held; returns what to store
  if (!o) return NULL;
  if (obj_flags(o) & RT_IMMORTAL) return o;
  Header *h = HDR(o);
  if ((atomic_load(&h->flags) & OBJ_DEALLOCATING) || !atomic_load(&h->rc)) return NULL;
  WeakEntry **p = weak_find(o);
  if (!*p) { *p = calloc(1, sizeof **p); (*p)->obj = o; }
  WeakEntry *e = *p;
  if (e->n == e->cap) e->locs = realloc(e->locs, (e->cap = e->cap ? e->cap * 2 : 4) * sizeof *e->locs);
  e->locs[e->n++] = loc;
  atomic_fetch_or(&h->flags, OBJ_WEAK);
  return o;
}
static id objc_storeWeak(id *loc, id o) {
  pthread_mutex_lock(&weak_lock);
  weak_unregister(*loc, loc);
  o = *loc = weak_register(o, loc);
  pthread_mutex_unlock(&weak_lock);
  return o;
}
static id objc_initWeak(id *loc, id o) { *loc = NULL; return objc_storeWeak(loc, o); }
static void objc_destroyWeak(id *loc) { objc_storeWeak(loc, NULL); }
static id objc_loadWeakRetained(id *loc) {
  pthread_mutex_lock(&weak_lock);
  id o = *loc;
  if (o && !root_try_retain(o)) o = NULL;
  pthread_mutex_unlock(&weak_lock);
  return o;
}
static id objc_loadWeak(id *loc) { return objc_autorelease(objc_loadWeakRetained(loc)); }
static void objc_copyWeak(id *dst, id *src) {
  id o = objc_loadWeakRetained(src);
  objc_initWeak(dst, o);
  objc_release(o);
}
static void objc_moveWeak(id *dst, id *src) { objc_copyWeak(dst, src); objc_destroyWeak(src); }
static void weak_clear(id o) {
  pthread_mutex_lock(&weak_lock);
  WeakEntry **p = weak_find(o), *e = *p;
  if (e) {
    for (size_t i = 0; i < e->n; i++) *e->locs[i] = NULL;
    *p = e->next;
    free(e->locs);
    free(e);
  }
  pthread_mutex_unlock(&weak_lock);
}

// ---- Associated objects ----
typedef struct Assoc { struct Assoc *next; id obj; const void *key; id value; uintptr_t policy; } Assoc;
static Assoc *assoc_table[WEAK_BUCKETS];
static pthread_mutex_t assoc_lock = PTHREAD_MUTEX_INITIALIZER;
static void objc_setAssociatedObject(id o, const void *key, id value, uintptr_t policy) {
  if (!o) return;
  if (value && (policy & 0xff) == 3) { SELECTOR(s_copy, "copy"); value = ((id(*)(id, SEL))objc_msgSend)(value, s_copy); }
  else if (value && (policy & 0xff) == 1) objc_retain(value);
  id old = NULL;
  uintptr_t old_policy = 0;
  pthread_mutex_lock(&assoc_lock);
  Assoc **p = &assoc_table[((uintptr_t)o >> 4) % WEAK_BUCKETS];
  while (*p && ((*p)->obj != o || (*p)->key != key)) p = &(*p)->next;
  if (*p) {
    old = (*p)->value;
    old_policy = (*p)->policy;
    if (value) { (*p)->value = value; (*p)->policy = policy; }
    else { Assoc *gone = *p; *p = gone->next; free(gone); }
  } else if (value) {
    *p = malloc(sizeof **p);
    **p = (Assoc){NULL, o, key, value, policy};
    if (!(obj_flags(o) & RT_IMMORTAL)) atomic_fetch_or(&HDR(o)->flags, OBJ_ASSOC);
  }
  pthread_mutex_unlock(&assoc_lock);
  if (old && (old_policy & 1)) objc_release(old);
}
static id objc_getAssociatedObject(id o, const void *key) {
  if (!o) return NULL;
  pthread_mutex_lock(&assoc_lock);
  Assoc *a = assoc_table[((uintptr_t)o >> 4) % WEAK_BUCKETS];
  while (a && (a->obj != o || a->key != key)) a = a->next;
  id v = a ? a->value : NULL;
  bool retained = a && (a->policy & 1);
  if (retained) objc_retain(v);
  pthread_mutex_unlock(&assoc_lock);
  return retained ? objc_autorelease(v) : v;
}
static void objc_removeAssociatedObjects(id o) {
  for (;;) {
    pthread_mutex_lock(&assoc_lock);
    Assoc **p = &assoc_table[((uintptr_t)o >> 4) % WEAK_BUCKETS], *a;
    while (*p && (*p)->obj != o) p = &(*p)->next;
    if ((a = *p)) *p = a->next;
    pthread_mutex_unlock(&assoc_lock);
    if (!a) return;
    if (a->policy & 1) objc_release(a->value);
    free(a);
  }
}

void *objc_destructInstance(id o) {
  if (!o) return NULL;
  for (ObjcClass *c = *(ObjcClass **)o; c; c = c->super)
    if (c->rt->cxx_destruct) ((void (*)(id, SEL))c->rt->cxx_destruct)(o, ".cxx_destruct");
  uint32_t f = atomic_load(&HDR(o)->flags);
  if (f & OBJ_ASSOC) objc_removeAssociatedObjects(o);
  if (f & OBJ_WEAK) weak_clear(o);
  return o;
}
id object_dispose(id o) {
  if (!o) return NULL;
  objc_destructInstance(o);
  *(ObjcClass **)o = NULL;  // a later message fails with a clear report instead of running on freed memory
  free(HDR(o));
  return NULL;
}
void _objc_rootDealloc(id o) { object_dispose(o); }

// ---- Blocks ----
enum { BLOCK_HAS_COPY_DISPOSE = 1 << 25, BLOCK_IS_GLOBAL = 1 << 28 };
typedef struct { uintptr_t reserved, size; void (*copy)(void *, const void *); void (*dispose)(const void *); } BlockDesc;
void *_Block_copy(const void *block) {
  const ApxBlock *b = block;
  if (!b || (b->flags & BLOCK_IS_GLOBAL)) return (void *)b;
  if (b->isa == &_NSConcreteMallocBlock) return _objc_rootRetain((id)b);
  BlockDesc *d = b->descriptor;
  Header *h = malloc(sizeof *h + d->size);
  *h = (Header){.rc = 1};
  ApxBlock *n = (ApxBlock *)(h + 1);
  memcpy(n, b, d->size);
  n->isa = &_NSConcreteMallocBlock;
  if (b->flags & BLOCK_HAS_COPY_DISPOSE) d->copy(n, b);
  return n;
}
static void block_dispose(ApxBlock *b) {
  if (b->flags & BLOCK_HAS_COPY_DISPOSE) ((BlockDesc *)b->descriptor)->dispose(b);
  if (atomic_load(&HDR(b)->flags) & OBJ_WEAK) weak_clear(b);
  if (atomic_load(&HDR(b)->flags) & OBJ_ASSOC) objc_removeAssociatedObjects(b);
  free(HDR(b));
}
void _Block_release(const void *block) {
  if (block && ((ApxBlock *)block)->isa == &_NSConcreteMallocBlock) _objc_rootRelease((id)block);
}
static const char *_Block_signature(const void *block) {
  const ApxBlock *b = block;
  if (!b || !(b->flags & (1 << 30))) return NULL;
  void **d = (void **)b->descriptor;
  return d[(b->flags & BLOCK_HAS_COPY_DISPOSE) ? 4 : 2];
}
typedef struct Byref { void *isa; struct Byref *forwarding; int32_t flags; uint32_t size; void (*keep)(struct Byref *, struct Byref *); void (*destroy)(struct Byref *); } Byref;
enum { FIELD_OBJECT = 3, FIELD_BLOCK = 7, FIELD_BYREF = 8, FIELD_WEAK = 16, BYREF_CALLER = 128 };
static void _Block_object_assign(void *dst, const void *src, int flags) {
  void **d = dst;
  switch (flags & (BYREF_CALLER | FIELD_WEAK | FIELD_BYREF | 7)) {
    case FIELD_OBJECT: *d = objc_retain((id)src); break;
    case FIELD_BLOCK: *d = _Block_copy(src); break;
    case FIELD_BYREF:
    case FIELD_BYREF | FIELD_WEAK: {
      Byref *s = (Byref *)src;
      if (s->forwarding == s && !(s->flags & (1 << 24))) {  // still on the stack: move it; the count is in reserved flag bits
        Byref *n = malloc(s->size);
        memcpy(n, s, s->size);
        n->flags = (s->flags & ~0xffff) | (1 << 24) | 4;  // two references, counted by twos
        n->forwarding = s->forwarding = n;
        if (s->flags & BLOCK_HAS_COPY_DISPOSE) n->keep(n, s);
        *d = n;
      } else {
        atomic_fetch_add((_Atomic int32_t *)&s->forwarding->flags, 2);
        *d = s->forwarding;
      }
      break;
    }
    default: *d = (void *)src; break;  // __block variables in MRC code are not retained
  }
}
static void _Block_object_dispose(const void *obj, int flags) {
  switch (flags & (BYREF_CALLER | FIELD_WEAK | FIELD_BYREF | 7)) {
    case FIELD_OBJECT: objc_release((id)obj); break;
    case FIELD_BLOCK: _Block_release(obj); break;
    case FIELD_BYREF:
    case FIELD_BYREF | FIELD_WEAK: {
      Byref *b = ((Byref *)obj)->forwarding;
      if (!(b->flags & (1 << 24))) break;
      if ((atomic_fetch_sub((_Atomic int32_t *)&b->flags, 2) & 0xffff) == 2) {
        if (b->flags & BLOCK_HAS_COPY_DISPOSE) b->destroy(b);
        free(b);
      }
      break;
    }
  }
}
static void *imp_implementationWithBlock(void *b) { return apx_thunk_block(_Block_copy(b)); }
static void *imp_getBlock(void *imp) { return apx_thunk_block_get(imp); }
static int imp_removeBlock(void *imp) { (void)imp; return 0; }

// ---- What ARC and the compiler call ----
static id objc_alloc(ObjcClass *c) {
  if (!c) return NULL;
  SELECTOR(s, "alloc");
  return ((id(*)(id, SEL))objc_msgSend)((id)c, s);
}
static id objc_allocWithZone(ObjcClass *c) {
  SELECTOR(s, "allocWithZone:");
  return c ? ((id(*)(id, SEL, void *))objc_msgSend)((id)c, s, NULL) : NULL;
}
static id objc_alloc_init(ObjcClass *c) {
  SELECTOR(s, "init");
  return ((id(*)(id, SEL))objc_msgSend)(objc_alloc(c), s);
}
static id objc_opt_new(ObjcClass *c) {
  SELECTOR(s, "new");
  return c ? ((id(*)(id, SEL))objc_msgSend)((id)c, s) : NULL;
}
static id objc_opt_class(id o) {
  SELECTOR(s, "class");
  return ((id(*)(id, SEL))objc_msgSend)(o, s);
}
static id objc_opt_self(id o) { return o; }
static int objc_opt_respondsToSelector(id o, SEL sel) {
  SELECTOR(s, "respondsToSelector:");
  return o ? ((int (*)(id, SEL, SEL))objc_msgSend)(o, s, sel) & 1 : 0;
}
static int objc_opt_isKindOfClass(id o, ObjcClass *c) {
  SELECTOR(s, "isKindOfClass:");
  return o ? ((int (*)(id, SEL, ObjcClass *))objc_msgSend)(o, s, c) & 1 : 0;
}
static pthread_mutex_t atomic_lock = PTHREAD_MUTEX_INITIALIZER;
static id objc_getProperty(id self, SEL cmd, ptrdiff_t off, int atomic) {
  (void)cmd;
  if (!self) return NULL;
  id *slot = (id *)((uint8_t *)self + off);
  if (!atomic) return *slot;
  pthread_mutex_lock(&atomic_lock);
  id v = objc_retain(*slot);
  pthread_mutex_unlock(&atomic_lock);
  return objc_autorelease(v);
}
static void set_property(id self, ptrdiff_t off, id v, bool copy) {
  if (!self) return;
  if (copy && v) { SELECTOR(s, "copy"); v = ((id(*)(id, SEL))objc_msgSend)(v, s); }
  else objc_retain(v);
  pthread_mutex_lock(&atomic_lock);
  id *slot = (id *)((uint8_t *)self + off), old = *slot;
  *slot = v;
  pthread_mutex_unlock(&atomic_lock);
  objc_release(old);
}
static void objc_setProperty(id self, SEL cmd, ptrdiff_t off, id v, int atomic, signed char copy) {
  (void)cmd; (void)atomic;
  if (copy == 2 && v) {  // MUTABLE_COPY
    SELECTOR(s, "mutableCopy");
    v = ((id(*)(id, SEL))objc_msgSend)(v, s);
    set_property(self, off, v, false);
    objc_release(v);
    return;
  }
  set_property(self, off, v, copy != 0);
}
static void objc_setProperty_atomic(id self, SEL cmd, id v, ptrdiff_t off) { (void)cmd; set_property(self, off, v, false); }
static void objc_setProperty_atomic_copy(id self, SEL cmd, id v, ptrdiff_t off) { (void)cmd; set_property(self, off, v, true); }
static void objc_copyStruct(void *dst, const void *src, ptrdiff_t size, int atomic, int strong) {
  (void)atomic; (void)strong;
  pthread_mutex_lock(&atomic_lock);
  memmove(dst, src, (size_t)size);
  pthread_mutex_unlock(&atomic_lock);
}
// Foundation sets the handler, which throws NSGenericException.
static void (*mutation_handler)(id);
static void objc_setEnumerationMutationHandler(void (*h)(id)) { mutation_handler = h; }
static void objc_enumerationMutation(id o) {
  if (mutation_handler) mutation_handler(o);
  apx_fail(134, "a collection of class %s was changed while it was enumerated", object_getClassName(o));
}

typedef struct SyncEntry { struct SyncEntry *next; id obj; int users; pthread_mutex_t m; } SyncEntry;
static SyncEntry *sync_table[256];
static pthread_mutex_t sync_lock = PTHREAD_MUTEX_INITIALIZER;
static int objc_sync_enter(id o) {
  if (!o) return 0;
  pthread_mutex_lock(&sync_lock);
  SyncEntry **p = &sync_table[((uintptr_t)o >> 4) % 256];
  while (*p && (*p)->obj != o) p = &(*p)->next;
  if (!*p) {
    *p = calloc(1, sizeof **p);
    (*p)->obj = o;
    pthread_mutexattr_t a;
    pthread_mutexattr_init(&a);
    pthread_mutexattr_settype(&a, PTHREAD_MUTEX_RECURSIVE);
    pthread_mutex_init(&(*p)->m, &a);
  }
  SyncEntry *e = *p;
  e->users++;
  pthread_mutex_unlock(&sync_lock);
  return pthread_mutex_lock(&e->m);
}
static int objc_sync_exit(id o) {
  if (!o) return 0;
  pthread_mutex_lock(&sync_lock);
  SyncEntry **p = &sync_table[((uintptr_t)o >> 4) % 256];
  while (*p && (*p)->obj != o) p = &(*p)->next;
  SyncEntry *e = *p;
  int rc = e ? pthread_mutex_unlock(&e->m) : -1;
  if (e && !rc && --e->users == 0) { *p = e->next; pthread_mutex_destroy(&e->m); free(e); }
  pthread_mutex_unlock(&sync_lock);
  return rc;
}

// ---- Images ----
static void add_class(ObjcClass *cls, ApxImage *img) {
  ClassRO *ro = (ClassRO *)(cls->data & ~7ul);
  ObjcClass *meta = cls->isa;
  make_rt(cls, ro->name, false)->ro = ro;
  cls->rt->image = img;
  ClassRT *mrt = make_rt(meta, ro->name, true);
  mrt->ro = (ClassRO *)(meta->data & ~7ul);
  mrt->nonmeta = cls;
  mrt->image = img;
  void **slot = map_slot(&classes, ro->name, true);
  if (*slot) {
    char line[400];
    snprintf(line, sizeof line, "class %s is implemented in both %s and %s; the first is used by name", ro->name,
             ((ObjcClass *)*slot)->rt->image ? ((ObjcClass *)*slot)->rt->image->name : "?", img->name);
    apx_log(line);
  } else {
    *slot = cls;
  }
}

void apx_objc_add_image(ApxImage *img) {
  LOCK();
  SEL *sels = (SEL *)img->selrefs.addr;
  for (size_t i = 0; i < img->selrefs.size / 8; i++) sels[i] = sel_intern(sels[i], false);
  ObjcClass **cl = (ObjcClass **)img->classlist.addr;
  size_t classes_n = img->classlist.size / 8;
  for (size_t i = 0; i < classes_n; i++) add_class(cl[i], img);
  // __ARCLite__, which Xcode linked into every app that supported old systems, is only in the list of those with +load.
  ObjcClass **nl = (ObjcClass **)img->nlclslist.addr;
  for (size_t i = 0; i < img->nlclslist.size / 8; i++) {
    size_t k = 0;
    while (k < classes_n && cl[k] != nl[i]) k++;
    if (k == classes_n) add_class(nl[i], img);
  }
  if (!cls_NSObject && (cls_NSObject = objc_lookUpClass("NSObject"))) {
    cls_Protocol = objc_lookUpClass("Protocol");
    ObjcClass *base = objc_lookUpClass("NSBlock");
    ObjcClass *b[3] = {&_NSConcreteStackBlock, &_NSConcreteGlobalBlock, &_NSConcreteMallocBlock};
    static const char *const names[3] = {"__NSStackBlock__", "__NSGlobalBlock__", "__NSMallocBlock__"};
    for (int i = 0; i < 3; i++) {
      init_pair(b[i], &block_metas[i], base ? base : cls_NSObject, names[i]);
      objc_registerClassPair(b[i]);
      b[i]->rt->flags |= RT_BLOCK | (i < 2 ? RT_IMMORTAL : 0);
      b[i]->rt->flags &= ~(uint32_t)RT_CUSTOM_RR;
    }
    for (size_t i = 0; i < missing_classes.cap; i++) {
      ObjcClass *m = missing_classes.k[i] ? missing_classes.v[i] : NULL;
      if (m) { m->super = cls_NSObject; m->isa->super = cls_NSObject->isa; m->isa->isa = cls_NSObject->isa; }
    }
  }
  Protocol **pl = (Protocol **)img->protolist.addr;
  for (size_t i = 0; i < img->protolist.size / 8; i++) {
    pl[i]->isa = cls_Protocol;
    void **slot = map_slot(&protocols, pl[i]->name, true);
    if (!*slot) *slot = pl[i];
  }
  Protocol **pr = (Protocol **)img->protorefs.addr;
  for (size_t i = 0; i < img->protorefs.size / 8; i++) pr[i] = canonical(pr[i]);
  ApxSect cats[2] = {img->catlist, img->catlist2};
  for (int k = 0; k < 2; k++) {
    Category **c = (Category **)cats[k].addr;
    for (size_t i = 0; i < cats[k].size / 8; i++) {
      if (!c[i]->cls || !c[i]->cls->rt) continue;  // a category on a weakly linked class that is absent
      attach_category(c[i]->cls, c[i], false);
      attach_category(c[i]->cls->isa, c[i], true);
    }
  }
  UNLOCK();
}

static void load_class(ObjcClass *cls) {
  if (!cls || !cls->rt || (cls->rt->flags & RT_LOADED)) return;
  load_class(cls->super);
  cls->rt->flags |= RT_LOADED;
  realize(cls);
  // The class's own +load, not a category's: those run after all classes', from their own lists.
  ListHeader *l = cls->isa->rt->ro ? list(cls->isa->rt->ro->methods) : NULL;
  if (!l) return;
  MethodList *ml = cls->isa->rt->methods, *last = NULL;
  for (; ml; ml = ml->next) last = ml;
  SEL s = sel_registerName("load");
  for (uint32_t i = 0; last && i < last->count; i++)
    if (last->m[i].name == s) ((void (*)(id, SEL))last->m[i].imp)((id)cls, s);
}
void apx_objc_run_loads(ApxImage *img) {
  void *p = objc_autoreleasePoolPush();
  ObjcClass **cl = (ObjcClass **)img->nlclslist.addr;
  for (size_t i = 0; i < img->nlclslist.size / 8; i++) load_class(cl[i]);
  Category **c = (Category **)img->nlcatlist.addr;
  SEL s = sel_registerName("load");
  for (size_t i = 0; i < img->nlcatlist.size / 8; i++) {
    ListHeader *l = list(c[i]->cmethods);
    if (!l || !c[i]->cls || !c[i]->cls->rt) continue;
    ObjcClass tmp = {0};  // reads the list with add_methods
    ClassRT rt = {0};
    tmp.rt = &rt;
    add_methods(&tmp, l);
    for (uint32_t k = 0; rt.methods && k < rt.methods->count; k++)
      if (rt.methods->m[k].name == s) ((void (*)(id, SEL))rt.methods->m[k].imp)((id)c[i]->cls, s);
    free(rt.methods);
  }
  objc_autoreleasePoolPop(p);
}

void apx_objc_init(void) {
  pthread_mutexattr_t a;
  pthread_mutexattr_init(&a);
  pthread_mutexattr_settype(&a, PTHREAD_MUTEX_RECURSIVE);
  pthread_mutex_init(&rt_lock, &a);
}

extern void objc_msgSendSuper(void), objc_msgSendSuper2(void);
#define RR(n) extern void objc_retain_x##n(void), objc_release_x##n(void);
RR(0) RR(1) RR(2) RR(3) RR(4) RR(5) RR(6) RR(7) RR(8) RR(9) RR(10) RR(11) RR(12) RR(13) RR(14) RR(15)
RR(19) RR(20) RR(21) RR(22) RR(23) RR(24) RR(25) RR(26) RR(27) RR(28)
#undef RR

const ApxSym apx_syms_objc[] = {
    // SYMBOLS-BEGIN
    X(objc_msgSend) X(objc_msgSendSuper) X(objc_msgSendSuper2)
    X(objc_alloc) X(objc_allocWithZone) X(objc_alloc_init) X(objc_opt_new) X(objc_opt_class)
    X(objc_opt_self) X(objc_opt_respondsToSelector) X(objc_opt_isKindOfClass)
    X(objc_retain) X(objc_release) X(objc_autorelease) X(objc_retainAutorelease) X(objc_storeStrong)
    {"_objc_retainBlock", (void *)_Block_copy},
    {"_objc_autoreleaseReturnValue", (void *)objc_autorelease},
    {"_objc_retainAutoreleaseReturnValue", (void *)objc_retainAutorelease},
    {"_objc_retainAutoreleasedReturnValue", (void *)objc_retain},
    {"_objc_claimAutoreleasedReturnValue", (void *)objc_retain},
    {"_objc_unsafeClaimAutoreleasedReturnValue", (void *)same_object},
    X(objc_retain_x0) X(objc_retain_x1) X(objc_retain_x2) X(objc_retain_x3) X(objc_retain_x4) X(objc_retain_x5)
    X(objc_retain_x6) X(objc_retain_x7) X(objc_retain_x8) X(objc_retain_x9) X(objc_retain_x10) X(objc_retain_x11)
    X(objc_retain_x12) X(objc_retain_x13) X(objc_retain_x14) X(objc_retain_x15) X(objc_retain_x19) X(objc_retain_x20)
    X(objc_retain_x21) X(objc_retain_x22) X(objc_retain_x23) X(objc_retain_x24) X(objc_retain_x25) X(objc_retain_x26)
    X(objc_retain_x27) X(objc_retain_x28)
    X(objc_release_x0) X(objc_release_x1) X(objc_release_x2) X(objc_release_x3) X(objc_release_x4) X(objc_release_x5)
    X(objc_release_x6) X(objc_release_x7) X(objc_release_x8) X(objc_release_x9) X(objc_release_x10) X(objc_release_x11)
    X(objc_release_x12) X(objc_release_x13) X(objc_release_x14) X(objc_release_x15) X(objc_release_x19) X(objc_release_x20)
    X(objc_release_x21) X(objc_release_x22) X(objc_release_x23) X(objc_release_x24) X(objc_release_x25) X(objc_release_x26)
    X(objc_release_x27) X(objc_release_x28)
    X(objc_autoreleasePoolPush) X(objc_autoreleasePoolPop)
    X(objc_initWeak) X(objc_storeWeak) X(objc_loadWeak) X(objc_loadWeakRetained) X(objc_copyWeak) X(objc_moveWeak)
    X(objc_destroyWeak) {"_objc_initWeakOrNil", (void *)objc_initWeak}, {"_objc_storeWeakOrNil", (void *)objc_storeWeak},
    X(objc_getProperty) X(objc_setProperty) X(objc_setProperty_atomic) X(objc_setProperty_atomic_copy)
    {"_objc_setProperty_nonatomic", (void *)objc_setProperty_atomic},
    {"_objc_setProperty_nonatomic_copy", (void *)objc_setProperty_atomic_copy},
    X(objc_copyStruct) X(objc_enumerationMutation) X(objc_setEnumerationMutationHandler) X(objc_sync_enter) X(objc_sync_exit)
    X(objc_destructInstance) X(object_dispose) X(_objc_rootDealloc) X(_objc_rootRetain) X(_objc_rootRelease)
    X(_objc_rootAutorelease) X(_objc_rootRetainCount) {"__objc_rootTryRetain", (void *)root_try_retain},
    X(class_createInstance) X(objc_lookUpClass) {"_objc_getClass", (void *)objc_lookUpClass}, X(objc_getMetaClass)
    {"_objc_getRequiredClass", (void *)objc_lookUpClass},
    X(objc_getClassList) X(objc_copyClassList) X(object_getClass) X(object_setClass) X(object_getClassName)
    X(class_getName) X(class_getSuperclass) X(class_isMetaClass) X(class_getInstanceSize) X(class_getInstanceMethod)
    X(class_getClassMethod) X(class_respondsToSelector) X(class_getMethodImplementation) X(class_addMethod)
    X(class_replaceMethod) X(class_copyMethodList) X(method_getName) X(method_getImplementation)
    X(method_setImplementation) X(method_exchangeImplementations) X(method_getTypeEncoding)
    X(method_getNumberOfArguments) X(method_copyReturnType) X(method_copyArgumentType)
    X(class_copyIvarList) X(class_getInstanceVariable) X(class_addIvar) X(ivar_getName) X(ivar_getTypeEncoding)
    X(ivar_getOffset) X(object_getIvar) X(object_setIvar)
    X(class_copyPropertyList) X(class_getProperty) X(property_getName) X(property_getAttributes)
    X(property_copyAttributeValue)
    X(objc_getProtocol) X(protocol_isEqual) X(protocol_conformsToProtocol) X(protocol_getName)
    X(protocol_getMethodDescription) X(protocol_copyMethodDescriptionList) X(protocol_copyPropertyList)
    X(class_conformsToProtocol) X(class_addProtocol) X(class_copyProtocolList)
    X(objc_allocateClassPair) X(objc_registerClassPair) X(objc_disposeClassPair)
    X(sel_registerName) {"_sel_getUid", (void *)sel_registerName}, X(sel_getName) X(sel_isEqual)
    X(objc_setAssociatedObject) X(objc_getAssociatedObject) X(objc_removeAssociatedObjects)
    X(imp_implementationWithBlock) X(imp_getBlock) X(imp_removeBlock)
    X(_Block_copy) X(_Block_release) X(_Block_object_assign) X(_Block_object_dispose) X(_Block_signature)
    {"__NSConcreteStackBlock", &_NSConcreteStackBlock}, {"__NSConcreteGlobalBlock", &_NSConcreteGlobalBlock},
    {"__NSConcreteMallocBlock", &_NSConcreteMallocBlock},
    {"__objc_empty_cache", &empty_cache}, {"__objc_empty_vtable", &empty_cache},
    // SYMBOLS-END
    {NULL, NULL}};
