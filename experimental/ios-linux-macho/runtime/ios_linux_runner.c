// Clean-room Linux ARM64 Mach-O .ipa loader, mini-ObjC runtime (with blocks, ivar sliding,
// Darwin stack-varargs), mini-UIKit/Foundation runtime, software RGBA/PNG renderer,
// and apksim --control TCP server.
// Loads and executes genuine Xcode-compiled arm64 PLATFORM_IOS Mach-O executables inside
// a Linux ARM64 container (or x86_64 Linux via QEMU user-mode binfmt_misc).
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <netinet/in.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <zlib.h>

// Assembly trampolines in objc_msgSend_arm64.S
extern void *apksim_objc_msgSend(void *self, const char *sel, ...);
extern void *apksim_objc_msgSendSuper2(void *super_ptr, const char *sel, ...);
extern void apksim_objc_noop_ret(void);

// Captures caller's SP before objc_msgSend for Apple Darwin ARM64 stack-passed varargs.
void *apksim_darwin_va_sp = NULL;

// Stack protector symbols for Mach-O code compiled with -fstack-protector
uintptr_t g_apksim_stack_chk_guard = 0x595a424137363534ULL;
static void imp_stack_chk_fail(void) {
  fprintf(stderr, "[ios-linux] FATAL: stack canary corrupted\n");
  _exit(134);
}

// ---- Mini-ObjC Runtime ----
typedef struct ApksimMethod {
  const char *sel;
  void *imp;
} ApksimMethod;

typedef struct ApksimClass {
  // First 5 fields match Apple's 40-byte objc_class ABI.
  struct ApksimClass *isa;
  struct ApksimClass *superclass;
  void *cache;
  void *vtable;
  void *data;
  // Runtime metadata appended safely after Apple's 40-byte header.
  const char *name;
  size_t instance_size;
  ApksimMethod *methods;
  size_t method_count;
  size_t method_cap;
  ApksimMethod *class_methods;
  size_t class_method_count;
  size_t class_method_cap;
  bool is_metaclass;
  struct ApksimClass *instance_class;
} ApksimClass;

typedef struct ApksimObject {
  ApksimClass *isa;
} ApksimObject;

typedef struct {
  void *receiver;
  ApksimClass *current_class;
} ApksimObjcSuper;

// Apple Objective-C Block ABI
typedef struct {
  uintptr_t reserved;
  uintptr_t size;
} AppleBlockDescriptor;

typedef struct {
  void *isa;
  int32_t flags;
  int32_t reserved;
  void (*invoke)(void *, ...);
  AppleBlockDescriptor *descriptor;
} AppleBlockLiteral;

static ApksimClass *g_classes[256];
static size_t g_class_count = 0;

static ApksimClass *g_cls_NSObject;
static ApksimClass *g_cls_NSString;
static ApksimClass *g_cls_NSArray;
static ApksimClass *g_cls_NSMutableArray;
static ApksimClass *g_cls_NSUserDefaults;
static ApksimClass *g_cls_UIResponder;
static ApksimClass *g_cls_UIView;
static ApksimClass *g_cls_UILabel;
static ApksimClass *g_cls_UIButton;
static ApksimClass *g_cls_UITextField;
static ApksimClass *g_cls_UISwitch;
static ApksimClass *g_cls_UIScrollView;
static ApksimClass *g_cls_UIWindow;
static ApksimClass *g_cls_UIViewController;
static ApksimClass *g_cls_UINavigationController;
static ApksimClass *g_cls_UIAlertController;
static ApksimClass *g_cls_UIAlertAction;
static ApksimClass *g_cls_UIColor;
static ApksimClass *g_cls_UIFont;
static ApksimClass *g_cls_UIScreen;
static ApksimClass *g_cls_CALayer;
static ApksimClass *g_cls_StackBlock;
static ApksimClass *g_cls_GlobalBlock;
static ApksimClass *g_cls_MallocBlock;
static void *g_objc_empty_cache_sym = NULL;

// Apple __cfstring ABI struct in __DATA_CONST,__cfstring
typedef struct {
  void *isa;
  uintptr_t flags;
  const char *cstr;
  uintptr_t length;
} AppleCFString;

typedef struct {
  ApksimClass *isa;
  char *utf8;
  size_t len;
} ApksimString;

typedef struct {
  ApksimClass *isa;
  void **items;
  size_t count;
  size_t cap;
} ApksimArray;

typedef struct {
  char *key;
  char *val;
} ApksimKV;

typedef struct {
  ApksimClass *isa;
  ApksimKV *entries;
  size_t count;
  size_t cap;
} ApksimDefaults;

typedef struct {
  ApksimClass *isa;
  double r, g, b, a;
} ApksimColor;

typedef struct {
  ApksimClass *isa;
  double size;
  bool bold;
} ApksimFont;

typedef struct {
  double x, y;
} CGPoint;

typedef struct {
  double w, h;
} CGSize;

typedef struct {
  double x, y, w, h;
} CGRect;

typedef struct ApksimView ApksimView;
typedef struct ApksimViewController ApksimViewController;

typedef struct {
  ApksimClass *isa;
  ApksimView *view;
  double corner_radius;
  double border_width;
} ApksimLayer;

struct ApksimView {
  ApksimClass *isa;
  CGRect frame;
  ApksimColor *bg_color;
  ApksimView *superview;
  ApksimView *subviews[128];
  size_t subview_count;
  ApksimLayer *layer;
  bool hidden;
  int64_t tag;
  double alpha;
  // UILabel / UIButton / UITextField fields
  char *text;
  char *placeholder;
  ApksimColor *text_color;
  ApksimFont *font;
  int64_t text_alignment;  // 0=left, 1=center, 2=right
  // UIControl target/action (UIButton, UITextField, UISwitch)
  void *target;
  const char *action_sel;
  uint64_t control_events;
  // UISwitch
  bool is_on;
  ApksimColor *on_tint_color;
  // UIScrollView
  CGSize content_size;
  CGPoint content_offset;
  // UIWindow rootViewController
  void *root_vc;
  // Optional accessibility label / alert action hook
  void *alert_action;
};

struct ApksimViewController {
  ApksimClass *isa;
  ApksimView *view;
  bool view_loaded;
  char *title;
  ApksimViewController *nav_controller;
  // UINavigationController stack
  ApksimViewController *stack[16];
  size_t stack_count;
  // UIAlertController fields
  char *alert_message;
  void *alert_actions[8];
  size_t alert_action_count;
};

typedef struct {
  ApksimClass *isa;
  char *title;
  int64_t style;
  AppleBlockLiteral *handler;
} ApksimAlertAction;

static ApksimView *g_key_window = NULL;
static void *g_app_delegate = NULL;
static ApksimView *g_focused_field = NULL;
static ApksimViewController *g_presented_alert = NULL;
static ApksimDefaults *g_std_defaults = NULL;
static ApksimObject *g_main_screen = NULL;
static bool g_dark_appearance = true;
static int g_control_port = 7600;
static char g_bundle_id[256] = "dev.apksim.DemoApp";
static char g_exec_name[256] = "DemoApp";
static char g_data_dir[512] = "";
static int g_frame_count = 0;

// ---- ObjC Class Registry & Dispatch ----
static ApksimClass *make_host_class(const char *name, ApksimClass *super_cls, size_t inst_size) {
  ApksimClass *meta = (ApksimClass *)calloc(1, sizeof(ApksimClass));
  ApksimClass *cls = (ApksimClass *)calloc(1, sizeof(ApksimClass));
  meta->name = name;
  meta->is_metaclass = true;
  meta->instance_class = cls;
  meta->superclass = super_cls ? super_cls->isa : NULL;
  cls->isa = meta;
  cls->superclass = super_cls;
  cls->name = name;
  cls->instance_size = inst_size;
  if (g_class_count < 256) g_classes[g_class_count++] = cls;
  return cls;
}

static bool class_is_kind_of(ApksimClass *cls, ApksimClass *target) {
  for (ApksimClass *c = cls; c != NULL; c = c->superclass) {
    if (c == target) return true;
  }
  return false;
}

static void class_add_imp(ApksimClass *cls, const char *sel, void *imp) {
  if (cls->method_count == cls->method_cap) {
    cls->method_cap = cls->method_cap ? cls->method_cap * 2 : 16;
    cls->methods = (ApksimMethod *)realloc(cls->methods, cls->method_cap * sizeof(ApksimMethod));
  }
  cls->methods[cls->method_count++] = (ApksimMethod){sel, imp};
}

static void class_add_class_imp(ApksimClass *cls, const char *sel, void *imp) {
  if (cls->class_method_count == cls->class_method_cap) {
    cls->class_method_cap = cls->class_method_cap ? cls->class_method_cap * 2 : 16;
    cls->class_methods = (ApksimMethod *)realloc(cls->class_methods, cls->class_method_cap * sizeof(ApksimMethod));
  }
  cls->class_methods[cls->class_method_count++] = (ApksimMethod){sel, imp};
}

static ApksimClass *find_class_by_name(const char *name) {
  if (!name) return NULL;
  for (size_t i = 0; i < g_class_count; i++) {
    if (g_classes[i]->name && strcmp(g_classes[i]->name, name) == 0) {
      return g_classes[i];
    }
  }
  return NULL;
}

static void *lookup_method_in_class(ApksimClass *cls, const char *sel, bool is_class_call) {
  for (ApksimClass *c = cls; c != NULL; c = c->superclass) {
    if (is_class_call) {
      for (size_t i = 0; i < c->class_method_count; i++) {
        if (strcmp(c->class_methods[i].sel, sel) == 0) return c->class_methods[i].imp;
      }
    } else {
      for (size_t i = 0; i < c->method_count; i++) {
        if (strcmp(c->methods[i].sel, sel) == 0) return c->methods[i].imp;
      }
    }
  }
  return NULL;
}

static bool ptr_is_class(void *obj) {
  for (size_t i = 0; i < g_class_count; i++) {
    if ((void *)g_classes[i] == obj) return true;
  }
  return false;
}

void *apksim_objc_lookup_imp(void *self, const char *sel) {
  if (!self || !sel) return NULL;
  if (ptr_is_class(self)) {
    ApksimClass *cls = (ApksimClass *)self;
    void *imp = lookup_method_in_class(cls, sel, true);
    if (!imp) imp = lookup_method_in_class(g_cls_NSObject, sel, false);
    if (!imp) fprintf(stderr, "[ios-linux] WARN unimplemented +[%s %s]\n", cls->name ? cls->name : "?", sel);
    return imp;
  }
  ApksimObject *obj = (ApksimObject *)self;
  ApksimClass *cls = obj->isa;
  if (!cls) return NULL;
  void *imp = lookup_method_in_class(cls, sel, false);
  if (!imp) fprintf(stderr, "[ios-linux] WARN unimplemented -[%s %s]\n", cls->name ? cls->name : "?", sel);
  return imp;
}

void *apksim_objc_lookup_super2(void *super_ptr, const char *sel) {
  if (!super_ptr || !sel) return NULL;
  ApksimObjcSuper *sup = (ApksimObjcSuper *)super_ptr;
  ApksimClass *cur = sup->current_class;
  if (!cur) return NULL;
  if (!ptr_is_class(cur) && cur->vtable && ptr_is_class(cur->vtable)) cur = (ApksimClass *)cur->vtable;
  if (!cur->superclass) return NULL;
  return lookup_method_in_class(cur->superclass, sel, false);
}

// ---- ObjC Helper Functions Exported to Loaded Mach-O ----
static void *imp_objc_alloc(ApksimClass *cls) {
  if (!cls) return NULL;
  if (!ptr_is_class(cls) && cls->vtable && ptr_is_class(cls->vtable)) cls = (ApksimClass *)cls->vtable;
  size_t sz = cls->instance_size < sizeof(ApksimObject) ? sizeof(ApksimObject) : cls->instance_size;
  ApksimObject *obj = (ApksimObject *)calloc(1, sz);
  obj->isa = cls;
  if (class_is_kind_of(cls, g_cls_UIView)) {
    ((ApksimView *)obj)->alpha = 1.0;
  }
  return obj;
}

static void *imp_objc_alloc_init(ApksimClass *cls) {
  void *obj = imp_objc_alloc(cls);
  if (!obj) return NULL;
  return apksim_objc_msgSend(obj, "init");
}

static void *imp_objc_opt_class(void *obj) {
  if (!obj) return NULL;
  if (ptr_is_class(obj)) return obj;
  return ((ApksimObject *)obj)->isa;
}

static void *imp_objc_opt_new(ApksimClass *cls) {
  return imp_objc_alloc_init(cls);
}

static bool imp_objc_opt_respondsToSelector(void *obj, const char *sel) {
  if (!obj || !sel) return false;
  if (ptr_is_class(obj)) return lookup_method_in_class((ApksimClass *)obj, sel, true) != NULL;
  return lookup_method_in_class(((ApksimObject *)obj)->isa, sel, false) != NULL;
}

static void imp_objc_storeStrong(void **location, void *obj) {
  if (location) *location = obj;
}

static void *imp_objc_initWeak(void **location, void *obj) {
  if (location) *location = obj;
  return obj;
}

static void imp_objc_copyWeak(void **dst, void **src) {
  if (dst && src) *dst = *src;
}

static void imp_objc_destroyWeak(void **location) {
  if (location) *location = NULL;
}

static void *imp_objc_loadWeakRetained(void **location) {
  return location ? *location : NULL;
}

static void *imp_objc_getProperty(void *self, const char *sel, ptrdiff_t offset, bool atomic) {
  (void)sel; (void)atomic;
  return *(void **)((uint8_t *)self + offset);
}

static void imp_objc_setProperty_nonatomic_copy(void *self, const char *sel, void *val, ptrdiff_t offset) {
  (void)sel;
  *(void **)((uint8_t *)self + offset) = val;
}

// Copy Apple stack blocks onto the heap so capturing closures outlive their stack frames!
static void *imp_block_copy(void *blk_ptr) {
  if (!blk_ptr) return NULL;
  AppleBlockLiteral *blk = (AppleBlockLiteral *)blk_ptr;
  if (blk->isa == g_cls_StackBlock && blk->descriptor && blk->descriptor->size >= sizeof(AppleBlockLiteral)) {
    size_t sz = (size_t)blk->descriptor->size;
    AppleBlockLiteral *copy = (AppleBlockLiteral *)malloc(sz);
    if (!copy) return blk_ptr;
    memcpy(copy, blk, sz);
    copy->isa = g_cls_MallocBlock;
    return copy;
  }
  return blk_ptr;
}

static void imp_block_release(void *blk_ptr) { (void)blk_ptr; }
static void *imp_autoreleasePoolPush(void) { return (void *)1; }
static void imp_autoreleasePoolPop(void *ctx) { (void)ctx; }
static void imp_objc_enumerationMutation(void *obj) { (void)obj; }

// ---- NSString (handles both Apple __cfstring literals and heap ApksimString) ----
static const char *str_to_cstr(void *obj) {
  if (!obj) return "";
  ApksimObject *o = (ApksimObject *)obj;
  if (o->isa == g_cls_NSString) {
    AppleCFString *cf = (AppleCFString *)obj;
    if ((cf->flags & 0xff000000ULL) == 0 && (cf->flags & 0x7c0ULL) == 0x7c0ULL && cf->cstr) {
      return cf->cstr;
    }
    ApksimString *s = (ApksimString *)obj;
    return s->utf8 ? s->utf8 : "";
  }
  return "";
}

static ApksimString *make_nsstring(const char *s) {
  ApksimString *obj = (ApksimString *)imp_objc_alloc(g_cls_NSString);
  obj->utf8 = strdup(s ? s : "");
  obj->len = strlen(obj->utf8);
  return obj;
}

static void *imp_NSStringFromClass(ApksimClass *cls) {
  return make_nsstring(cls && cls->name ? cls->name : "");
}

static void *nsstring_stringWithFormat(void *self, const char *sel, void *fmtObj) {
  (void)self; (void)sel;
  const char *fmt = str_to_cstr(fmtObj);
  const uint64_t *va = (const uint64_t *)apksim_darwin_va_sp;
  size_t va_idx = 0;
  char out[1024];
  size_t pos = 0;

  for (const char *p = fmt; *p && pos + 2 < sizeof(out); ) {
    if (*p != '%') { out[pos++] = *p++; continue; }
    p++;
    if (*p == '%') { out[pos++] = '%'; p++; continue; }
    bool is_long = false;
    while (*p == '-' || *p == '+' || *p == ' ' || *p == '0' || (*p >= '0' && *p <= '9') || *p == '.') p++;
    if (*p == 'l') { is_long = true; p++; if (*p == 'l') p++; }
    else if (*p == 'z') { is_long = true; p++; }
    char spec = *p ? *p++ : '\0';
    uint64_t raw = va ? va[va_idx++] : 0;
    int n = 0;
    if (spec == 'd' || spec == 'i') {
      n = is_long ? snprintf(out + pos, sizeof(out) - pos, "%ld", (long)raw)
                  : snprintf(out + pos, sizeof(out) - pos, "%d", (int)raw);
    } else if (spec == 'u') {
      n = is_long ? snprintf(out + pos, sizeof(out) - pos, "%lu", (unsigned long)raw)
                  : snprintf(out + pos, sizeof(out) - pos, "%u", (unsigned)raw);
    } else if (spec == 'x' || spec == 'X') {
      n = snprintf(out + pos, sizeof(out) - pos, "%lx", (unsigned long)raw);
    } else if (spec == 's') {
      n = snprintf(out + pos, sizeof(out) - pos, "%s", raw ? (const char *)(uintptr_t)raw : "(null)");
    } else if (spec == '@') {
      n = snprintf(out + pos, sizeof(out) - pos, "%s", str_to_cstr((void *)(uintptr_t)raw));
    } else if (spec == 'f') {
      double dval = 0.0;
      memcpy(&dval, &raw, sizeof(double));
      n = snprintf(out + pos, sizeof(out) - pos, "%.2f", dval);
    }
    if (n > 0) pos += (size_t)n < sizeof(out) - pos ? (size_t)n : sizeof(out) - pos - 1;
  }
  out[pos] = '\0';
  return make_nsstring(out);
}

static void *nsstring_withUTF8(void *self, const char *sel, const char *cstr) {
  (void)self; (void)sel;
  return make_nsstring(cstr ? cstr : "");
}
static const char *nsstring_utf8(void *self, const char *sel) {
  (void)sel;
  return str_to_cstr(self);
}
static uint64_t nsstring_length(void *self, const char *sel) {
  (void)sel;
  return (uint64_t)strlen(str_to_cstr(self));
}
static bool nsstring_isEqualToString(void *self, const char *sel, void *other) {
  (void)sel;
  return strcmp(str_to_cstr(self), str_to_cstr(other)) == 0;
}
static void *nsstring_appending(void *self, const char *sel, void *other) {
  (void)sel;
  const char *a = str_to_cstr(self), *b = str_to_cstr(other);
  size_t la = strlen(a), lb = strlen(b);
  char *buf = (char *)malloc(la + lb + 1);
  memcpy(buf, a, la);
  memcpy(buf + la, b, lb + 1);
  ApksimString *res = make_nsstring(buf);
  free(buf);
  return res;
}
static int64_t nsstring_intValue(void *self, const char *sel) {
  (void)sel;
  return strtoll(str_to_cstr(self), NULL, 10);
}
static void *nsstring_copy(void *self, const char *sel) {
  (void)sel;
  return make_nsstring(str_to_cstr(self));
}

// ---- NSArray / NSMutableArray ----
static void array_append(ApksimArray *arr, void *obj) {
  if (!arr || !obj) return;
  if (arr->count == arr->cap) {
    arr->cap = arr->cap ? arr->cap * 2 : 8;
    arr->items = (void **)realloc(arr->items, arr->cap * sizeof(void *));
  }
  arr->items[arr->count++] = obj;
}
static void *nsarray_array(void *self, const char *sel) {
  (void)sel;
  return imp_objc_alloc((ApksimClass *)self);
}
static void *nsarray_withObjectsCount(void *self, const char *sel, void **objs, uint64_t count) {
  (void)sel;
  ApksimArray *arr = (ApksimArray *)imp_objc_alloc((ApksimClass *)self);
  for (uint64_t i = 0; i < count; i++) array_append(arr, objs[i]);
  return arr;
}
static uint64_t nsarray_count(void *self, const char *sel) {
  (void)sel;
  return ((ApksimArray *)self)->count;
}
static void *nsarray_objectAtIndex(void *self, const char *sel, uint64_t idx) {
  (void)sel;
  ApksimArray *arr = (ApksimArray *)self;
  return idx < arr->count ? arr->items[idx] : NULL;
}
static void *nsarray_lastObject(void *self, const char *sel) {
  (void)sel;
  ApksimArray *arr = (ApksimArray *)self;
  return arr->count > 0 ? arr->items[arr->count - 1] : NULL;
}
static void *nsarray_firstObject(void *self, const char *sel) {
  (void)sel;
  ApksimArray *arr = (ApksimArray *)self;
  return arr->count > 0 ? arr->items[0] : NULL;
}
static void nsmutarray_addObject(void *self, const char *sel, void *obj) {
  (void)sel;
  array_append((ApksimArray *)self, obj);
}
static void nsmutarray_removeAll(void *self, const char *sel) {
  (void)sel;
  ((ApksimArray *)self)->count = 0;
}
static void nsmutarray_removeAtIndex(void *self, const char *sel, uint64_t idx) {
  (void)sel;
  ApksimArray *arr = (ApksimArray *)self;
  if (idx >= arr->count) return;
  for (size_t i = idx; i + 1 < arr->count; i++) arr->items[i] = arr->items[i + 1];
  arr->count--;
}

// ---- NSUserDefaults (persisted to disk inside container data dir) ----
static void defaults_path(char *out, size_t cap) {
  if (g_data_dir[0]) {
    snprintf(out, cap, "%s/defaults.txt", g_data_dir);
  } else {
    snprintf(out, cap, "/tmp/apksim-defaults-%s.txt", g_bundle_id);
  }
}

static void defaults_load(ApksimDefaults *d) {
  char path[600];
  defaults_path(path, sizeof(path));
  FILE *f = fopen(path, "r");
  if (!f) return;
  char line[1024];
  while (fgets(line, sizeof(line), f)) {
    line[strcspn(line, "\r\n")] = 0;
    char *eq = strchr(line, '=');
    if (!eq) continue;
    *eq = 0;
    if (d->count == d->cap) {
      d->cap = d->cap ? d->cap * 2 : 16;
      d->entries = (ApksimKV *)realloc(d->entries, d->cap * sizeof(ApksimKV));
    }
    d->entries[d->count++] = (ApksimKV){strdup(line), strdup(eq + 1)};
  }
  fclose(f);
}

static void defaults_save(ApksimDefaults *d) {
  if (g_data_dir[0]) mkdir(g_data_dir, 0755);
  char path[600];
  defaults_path(path, sizeof(path));
  FILE *f = fopen(path, "w");
  if (!f) return;
  for (size_t i = 0; i < d->count; i++) {
    fprintf(f, "%s=%s\n", d->entries[i].key, d->entries[i].val);
  }
  fclose(f);
}

static void defaults_set_kv(ApksimDefaults *d, const char *k, const char *v) {
  for (size_t i = 0; i < d->count; i++) {
    if (strcmp(d->entries[i].key, k) == 0) {
      free(d->entries[i].val);
      d->entries[i].val = strdup(v);
      defaults_save(d);
      return;
    }
  }
  if (d->count == d->cap) {
    d->cap = d->cap ? d->cap * 2 : 16;
    d->entries = (ApksimKV *)realloc(d->entries, d->cap * sizeof(ApksimKV));
  }
  d->entries[d->count++] = (ApksimKV){strdup(k), strdup(v)};
  defaults_save(d);
}

static const char *defaults_get_kv(ApksimDefaults *d, const char *k) {
  for (size_t i = 0; i < d->count; i++) {
    if (strcmp(d->entries[i].key, k) == 0) return d->entries[i].val;
  }
  return NULL;
}

static void *nsdefaults_standard(void *self, const char *sel) {
  (void)self; (void)sel;
  if (!g_std_defaults) {
    g_std_defaults = (ApksimDefaults *)imp_objc_alloc(g_cls_NSUserDefaults);
    defaults_load(g_std_defaults);
  }
  return g_std_defaults;
}
static void nsdefaults_setObject(void *self, const char *sel, void *val, void *key) {
  (void)sel;
  defaults_set_kv((ApksimDefaults *)self, str_to_cstr(key), str_to_cstr(val));
}
static void *nsdefaults_stringForKey(void *self, const char *sel, void *key) {
  (void)sel;
  const char *v = defaults_get_kv((ApksimDefaults *)self, str_to_cstr(key));
  return v ? make_nsstring(v) : NULL;
}
static void nsdefaults_setInt(void *self, const char *sel, int64_t val, void *key) {
  (void)sel;
  char buf[64];
  snprintf(buf, sizeof(buf), "%lld", (long long)val);
  defaults_set_kv((ApksimDefaults *)self, str_to_cstr(key), buf);
}
static int64_t nsdefaults_intForKey(void *self, const char *sel, void *key) {
  (void)sel;
  const char *v = defaults_get_kv((ApksimDefaults *)self, str_to_cstr(key));
  return v ? strtoll(v, NULL, 10) : 0;
}
static void nsdefaults_setBool(void *self, const char *sel, bool val, void *key) {
  (void)sel;
  defaults_set_kv((ApksimDefaults *)self, str_to_cstr(key), val ? "1" : "0");
}
static bool nsdefaults_boolForKey(void *self, const char *sel, void *key) {
  (void)sel;
  const char *v = defaults_get_kv((ApksimDefaults *)self, str_to_cstr(key));
  return v && strcmp(v, "1") == 0;
}
static bool nsdefaults_sync(void *self, const char *sel) {
  (void)sel;
  defaults_save((ApksimDefaults *)self);
  return true;
}

// ---- Host UIKit Method Implementations ----
static void *nsobject_init(void *self, const char *sel) { (void)sel; return self; }
static void *nsobject_class(void *self, const char *sel) { (void)sel; return imp_objc_opt_class(self); }
static void *nsobject_alloc(void *self, const char *sel) { (void)sel; return imp_objc_alloc((ApksimClass *)self); }
static void *nsobject_new(void *self, const char *sel) { (void)sel; return imp_objc_alloc_init((ApksimClass *)self); }

static ApksimColor *make_color(double r, double g, double b, double a) {
  ApksimColor *c = (ApksimColor *)imp_objc_alloc(g_cls_UIColor);
  c->r = r; c->g = g; c->b = b; c->a = a;
  return c;
}
static void *uicolor_rgba(void *s, const char *sel, double r, double g, double b, double a) { (void)s; (void)sel; return make_color(r, g, b, a); }
static void *uicolor_white(void *s, const char *sel) { (void)s; (void)sel; return make_color(1, 1, 1, 1); }
static void *uicolor_black(void *s, const char *sel) { (void)s; (void)sel; return make_color(0, 0, 0, 1); }
static void *uicolor_clear(void *s, const char *sel) { (void)s; (void)sel; return make_color(0, 0, 0, 0); }
static void *uicolor_sysbg(void *s, const char *sel) {
  (void)s; (void)sel;
  return g_dark_appearance ? make_color(0.07, 0.08, 0.12, 1) : make_color(0.96, 0.97, 0.99, 1);
}
static void *uicolor_secsysbg(void *s, const char *sel) {
  (void)s; (void)sel;
  return g_dark_appearance ? make_color(0.13, 0.15, 0.22, 1) : make_color(0.89, 0.91, 0.95, 1);
}
static void *uicolor_label(void *s, const char *sel) {
  (void)s; (void)sel;
  return g_dark_appearance ? make_color(0.95, 0.96, 0.99, 1) : make_color(0.08, 0.09, 0.14, 1);
}
static void *uicolor_seclabel(void *s, const char *sel) {
  (void)s; (void)sel;
  return g_dark_appearance ? make_color(0.62, 0.68, 0.82, 1) : make_color(0.35, 0.40, 0.52, 1);
}
static void *uicolor_blue(void *s, const char *sel) { (void)s; (void)sel; return make_color(0.18, 0.49, 0.98, 1); }
static void *uicolor_green(void *s, const char *sel) { (void)s; (void)sel; return make_color(0.20, 0.72, 0.44, 1); }
static void *uicolor_red(void *s, const char *sel) { (void)s; (void)sel; return make_color(0.86, 0.28, 0.32, 1); }
static void *uicolor_orange(void *s, const char *sel) { (void)s; (void)sel; return make_color(0.95, 0.55, 0.15, 1); }
static void *uicolor_gray(void *s, const char *sel) { (void)s; (void)sel; return make_color(0.55, 0.58, 0.65, 1); }

static void *uifont_sys(void *s, const char *sel, double sz) {
  (void)s; (void)sel;
  ApksimFont *f = (ApksimFont *)imp_objc_alloc(g_cls_UIFont);
  f->size = sz; f->bold = false;
  return f;
}
static void *uifont_bold(void *s, const char *sel, double sz) {
  (void)s; (void)sel;
  ApksimFont *f = (ApksimFont *)imp_objc_alloc(g_cls_UIFont);
  f->size = sz; f->bold = true;
  return f;
}

static void *uiscreen_main(void *s, const char *sel) {
  (void)s; (void)sel;
  if (!g_main_screen) g_main_screen = (ApksimObject *)imp_objc_alloc(g_cls_UIScreen);
  return g_main_screen;
}
static CGRect uiscreen_bounds(void *s, const char *sel) {
  (void)s; (void)sel;
  return (CGRect){0, 0, 393, 852};
}
static double uiscreen_scale(void *s, const char *sel) {
  (void)s; (void)sel;
  return 2.0;
}

static void *uiview_initWithFrame(void *self, const char *sel, double x, double y, double w, double h) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  v->frame = (CGRect){x, y, w, h};
  v->alpha = 1.0;
  v->layer = (ApksimLayer *)imp_objc_alloc(g_cls_CALayer);
  v->layer->view = v;
  if (v->isa == g_cls_UISwitch) {
    if (v->frame.w < 1) v->frame.w = 51;
    if (v->frame.h < 1) v->frame.h = 31;
    v->on_tint_color = make_color(0.20, 0.78, 0.35, 1.0);
  }
  return v;
}
static void uiview_setFrame(void *self, const char *sel, double x, double y, double w, double h) {
  (void)sel;
  ((ApksimView *)self)->frame = (CGRect){x, y, w, h};
}
static CGRect uiview_frame(void *self, const char *sel) {
  (void)sel;
  return ((ApksimView *)self)->frame;
}
static CGRect uiview_bounds(void *self, const char *sel) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  return (CGRect){0, 0, v->frame.w, v->frame.h};
}
static void uiview_setBg(void *self, const char *sel, ApksimColor *c) {
  (void)sel;
  ((ApksimView *)self)->bg_color = c;
}
static void *uiview_bg(void *self, const char *sel) {
  (void)sel;
  return ((ApksimView *)self)->bg_color;
}
static void uiview_addSubview(void *self, const char *sel, ApksimView *sub) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  if (!sub || v->subview_count >= 128) return;
  v->subviews[v->subview_count++] = sub;
  sub->superview = v;
}
static void uiview_removeFromSuperview(void *self, const char *sel) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  ApksimView *p = v->superview;
  if (!p) return;
  for (size_t i = 0; i < p->subview_count; i++) {
    if (p->subviews[i] == v) {
      for (size_t j = i; j + 1 < p->subview_count; j++) p->subviews[j] = p->subviews[j + 1];
      p->subview_count--;
      break;
    }
  }
  v->superview = NULL;
}
static void *uiview_subviews(void *self, const char *sel) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  ApksimArray *arr = (ApksimArray *)imp_objc_alloc(g_cls_NSArray);
  for (size_t i = 0; i < v->subview_count; i++) array_append(arr, v->subviews[i]);
  return arr;
}
static void *uiview_superview(void *self, const char *sel) {
  (void)sel;
  return ((ApksimView *)self)->superview;
}
static void uiview_setHidden(void *self, const char *sel, bool h) { (void)sel; ((ApksimView *)self)->hidden = h; }
static bool uiview_isHidden(void *self, const char *sel) { (void)sel; return ((ApksimView *)self)->hidden; }
static void uiview_setTag(void *self, const char *sel, int64_t t) { (void)sel; ((ApksimView *)self)->tag = t; }
static int64_t uiview_tag(void *self, const char *sel) { (void)sel; return ((ApksimView *)self)->tag; }
static void uiview_setAlpha(void *self, const char *sel, double a) { (void)sel; ((ApksimView *)self)->alpha = a; }
static ApksimView *view_with_tag_rec(ApksimView *v, int64_t t) {
  if (!v) return NULL;
  if (v->tag == t) return v;
  for (size_t i = 0; i < v->subview_count; i++) {
    ApksimView *found = view_with_tag_rec(v->subviews[i], t);
    if (found) return found;
  }
  return NULL;
}
static void *uiview_viewWithTag(void *self, const char *sel, int64_t t) {
  (void)sel;
  return view_with_tag_rec((ApksimView *)self, t);
}
static void *uiview_layer(void *self, const char *sel) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  if (!v->layer) {
    v->layer = (ApksimLayer *)imp_objc_alloc(g_cls_CALayer);
    v->layer->view = v;
  }
  return v->layer;
}
static void calayer_setCornerRadius(void *self, const char *sel, double r) { (void)sel; ((ApksimLayer *)self)->corner_radius = r; }
static void calayer_setBorderWidth(void *self, const char *sel, double w) { (void)sel; ((ApksimLayer *)self)->border_width = w; }
static void calayer_setMasks(void *self, const char *sel, bool m) { (void)self; (void)sel; (void)m; }

static void uilabel_setText(void *self, const char *sel, void *str) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  free(v->text);
  v->text = strdup(str_to_cstr(str));
}
static void *uilabel_text(void *self, const char *sel) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  return make_nsstring(v->text ? v->text : "");
}
static void uilabel_setTextColor(void *self, const char *sel, ApksimColor *c) { (void)sel; ((ApksimView *)self)->text_color = c; }
static void uilabel_setFont(void *self, const char *sel, ApksimFont *f) { (void)sel; ((ApksimView *)self)->font = f; }
static void uilabel_setAlignment(void *self, const char *sel, int64_t align) { (void)sel; ((ApksimView *)self)->text_alignment = align; }
static void uilabel_setNumberOfLines(void *self, const char *sel, int64_t n) { (void)self; (void)sel; (void)n; }

static void *uibutton_buttonWithType(void *self, const char *sel, int64_t type) {
  (void)self; (void)sel; (void)type;
  ApksimView *b = (ApksimView *)imp_objc_alloc(g_cls_UIButton);
  b->layer = (ApksimLayer *)imp_objc_alloc(g_cls_CALayer);
  b->layer->view = b;
  b->layer->corner_radius = 12.0;
  b->text_alignment = 1;
  return b;
}
static void uibutton_setTitle(void *self, const char *sel, void *title, uint64_t state) {
  (void)sel; (void)state;
  ApksimView *b = (ApksimView *)self;
  free(b->text);
  b->text = strdup(str_to_cstr(title));
}
static void uibutton_setTitleColor(void *self, const char *sel, ApksimColor *c, uint64_t state) {
  (void)sel; (void)state;
  ((ApksimView *)self)->text_color = c;
}
static void uicontrol_addTarget(void *self, const char *sel, void *target, const char *action, uint64_t events) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  v->target = target;
  v->action_sel = action;
  v->control_events = events;
}

// UITextField
static void uitextfield_setPlaceholder(void *self, const char *sel, void *str) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  free(v->placeholder);
  v->placeholder = strdup(str_to_cstr(str));
}
static void *uitextfield_placeholder(void *self, const char *sel) {
  (void)sel;
  ApksimView *v = (ApksimView *)self;
  return make_nsstring(v->placeholder ? v->placeholder : "");
}
static void uitextfield_setBorderStyle(void *self, const char *sel, int64_t bs) {
  (void)sel; (void)bs;
  ApksimView *v = (ApksimView *)self;
  if (v->layer) { v->layer->corner_radius = 10.0; v->layer->border_width = 1.5; }
}
static bool uitextfield_becomeFirstResponder(void *self, const char *sel) {
  (void)sel;
  g_focused_field = (ApksimView *)self;
  return true;
}
static bool uitextfield_resignFirstResponder(void *self, const char *sel) {
  (void)sel;
  if (g_focused_field == (ApksimView *)self) g_focused_field = NULL;
  return true;
}

// UISwitch
static void uiswitch_setOn(void *self, const char *sel, bool on) {
  (void)sel;
  ((ApksimView *)self)->is_on = on;
}
static void uiswitch_setOnAnimated(void *self, const char *sel, bool on, bool anim) {
  (void)sel; (void)anim;
  ((ApksimView *)self)->is_on = on;
}
static bool uiswitch_isOn(void *self, const char *sel) {
  (void)sel;
  return ((ApksimView *)self)->is_on;
}
static void uiswitch_setOnTintColor(void *self, const char *sel, ApksimColor *c) {
  (void)sel;
  ((ApksimView *)self)->on_tint_color = c;
}

// UIScrollView
static void uiscroll_setContentSize(void *self, const char *sel, double w, double h) {
  (void)sel;
  ((ApksimView *)self)->content_size = (CGSize){w, h};
}
static void uiscroll_setContentOffset(void *self, const char *sel, double x, double y) {
  (void)sel;
  ((ApksimView *)self)->content_offset = (CGPoint){x, y};
}
static CGPoint uiscroll_contentOffset(void *self, const char *sel) {
  (void)sel;
  return ((ApksimView *)self)->content_offset;
}

// UIViewController & UINavigationController & UIAlertController
static void *uivc_view(void *self, const char *sel) {
  (void)sel;
  ApksimViewController *vc = (ApksimViewController *)self;
  if (!vc->view) {
    vc->view = (ApksimView *)uiview_initWithFrame(imp_objc_alloc(g_cls_UIView), "initWithFrame:", 0, 0, 393, 852);
  }
  if (!vc->view_loaded) {
    vc->view_loaded = true;
    apksim_objc_msgSend(vc, "viewDidLoad");
  }
  return vc->view;
}
static void uivc_viewDidLoad(void *self, const char *sel) { (void)self; (void)sel; }
static void uivc_viewWillAppear(void *self, const char *sel, bool anim) { (void)self; (void)sel; (void)anim; }
static void uivc_setTitle(void *self, const char *sel, void *t) {
  (void)sel;
  ApksimViewController *vc = (ApksimViewController *)self;
  free(vc->title);
  vc->title = strdup(str_to_cstr(t));
}
static void *uivc_title(void *self, const char *sel) {
  (void)sel;
  ApksimViewController *vc = (ApksimViewController *)self;
  return make_nsstring(vc->title ? vc->title : "");
}
static void *uivc_navController(void *self, const char *sel) {
  (void)sel;
  return ((ApksimViewController *)self)->nav_controller;
}
static void uivc_presentVC(void *self, const char *sel, ApksimViewController *vc, bool anim, void *comp) {
  (void)self; (void)sel; (void)anim;
  if (vc && class_is_kind_of(vc->isa, g_cls_UIAlertController)) {
    g_presented_alert = vc;
  }
  if (comp) {
    AppleBlockLiteral *blk = (AppleBlockLiteral *)comp;
    if (blk->invoke) blk->invoke(blk);
  }
}
static void uivc_dismissVC(void *self, const char *sel, bool anim, void *comp) {
  (void)self; (void)sel; (void)anim;
  g_presented_alert = NULL;
  if (comp) {
    AppleBlockLiteral *blk = (AppleBlockLiteral *)comp;
    if (blk->invoke) blk->invoke(blk);
  }
}

static void nav_sync_view(ApksimViewController *nav) {
  if (!nav->view) {
    nav->view = (ApksimView *)uiview_initWithFrame(imp_objc_alloc(g_cls_UIView), "initWithFrame:", 0, 0, 393, 852);
  }
  nav->view->subview_count = 0;
  if (nav->stack_count == 0) return;
  ApksimViewController *top = nav->stack[nav->stack_count - 1];
  ApksimView *topView = (ApksimView *)apksim_objc_msgSend(top, "view");
  if (topView) uiview_addSubview(nav->view, "addSubview:", topView);

  // Render an interactive iOS navigation bar at y=44..88
  ApksimView *bar = (ApksimView *)uiview_initWithFrame(imp_objc_alloc(g_cls_UIView), "initWithFrame:", 0, 44, 393, 44);
  bar->bg_color = g_dark_appearance ? make_color(0.09, 0.11, 0.17, 0.96) : make_color(0.92, 0.94, 0.98, 0.96);
  if (bar->layer) bar->layer->corner_radius = 0;
  if (top->title && top->title[0]) {
    ApksimView *tl = (ApksimView *)uiview_initWithFrame(imp_objc_alloc(g_cls_UILabel), "initWithFrame:", 90, 4, 213, 36);
    tl->text = strdup(top->title);
    tl->text_alignment = 1;
    tl->text_color = g_dark_appearance ? make_color(1, 1, 1, 1) : make_color(0.08, 0.10, 0.15, 1);
    tl->font = (ApksimFont *)uifont_bold(NULL, NULL, 17);
    uiview_addSubview(bar, "addSubview:", tl);
  }
  if (nav->stack_count > 1) {
    ApksimView *backBtn = (ApksimView *)uibutton_buttonWithType(NULL, NULL, 1);
    backBtn->frame = (CGRect){10, 6, 82, 32};
    backBtn->text = strdup("< Back");
    backBtn->text_color = make_color(0.28, 0.62, 1.0, 1.0);
    backBtn->font = (ApksimFont *)uifont_bold(NULL, NULL, 15);
    backBtn->target = nav;
    backBtn->action_sel = "popViewControllerAnimated:";
    uiview_addSubview(bar, "addSubview:", backBtn);
  }
  uiview_addSubview(nav->view, "addSubview:", bar);
}

static void *uinav_initWithRootVC(void *self, const char *sel, ApksimViewController *root) {
  (void)sel;
  ApksimViewController *nav = (ApksimViewController *)self;
  nav->stack_count = 0;
  if (root) {
    root->nav_controller = nav;
    nav->stack[nav->stack_count++] = root;
  }
  nav_sync_view(nav);
  return nav;
}
static void uinav_pushVC(void *self, const char *sel, ApksimViewController *vc, bool anim) {
  (void)sel; (void)anim;
  ApksimViewController *nav = (ApksimViewController *)self;
  if (!vc || nav->stack_count >= 16) return;
  vc->nav_controller = nav;
  nav->stack[nav->stack_count++] = vc;
  nav_sync_view(nav);
  apksim_objc_msgSend(vc, "viewWillAppear:", (int)anim);
}
static void *uinav_popVC(void *self, const char *sel, bool anim) {
  (void)sel; (void)anim;
  ApksimViewController *nav = (ApksimViewController *)self;
  if (nav->stack_count <= 1) return NULL;
  ApksimViewController *popped = nav->stack[--nav->stack_count];
  nav_sync_view(nav);
  apksim_objc_msgSend(nav->stack[nav->stack_count - 1], "viewWillAppear:", (int)anim);
  return popped;
}
static void *uinav_topVC(void *self, const char *sel) {
  (void)sel;
  ApksimViewController *nav = (ApksimViewController *)self;
  return nav->stack_count > 0 ? nav->stack[nav->stack_count - 1] : NULL;
}
static void *uinav_viewControllers(void *self, const char *sel) {
  (void)sel;
  ApksimViewController *nav = (ApksimViewController *)self;
  ApksimArray *arr = (ApksimArray *)imp_objc_alloc(g_cls_NSArray);
  for (size_t i = 0; i < nav->stack_count; i++) array_append(arr, nav->stack[i]);
  return arr;
}

// UIAlertController & UIAlertAction
static void *uialert_create(void *self, const char *sel, void *title, void *msg, int64_t style) {
  (void)self; (void)sel; (void)style;
  ApksimViewController *ac = (ApksimViewController *)imp_objc_alloc(g_cls_UIAlertController);
  ac->title = strdup(str_to_cstr(title));
  ac->alert_message = strdup(str_to_cstr(msg));
  return ac;
}
static void uialert_addAction(void *self, const char *sel, void *action) {
  (void)sel;
  ApksimViewController *ac = (ApksimViewController *)self;
  if (action && ac->alert_action_count < 8) ac->alert_actions[ac->alert_action_count++] = action;
}
static void *uialertaction_create(void *self, const char *sel, void *title, int64_t style, void *handler) {
  (void)self; (void)sel;
  ApksimAlertAction *act = (ApksimAlertAction *)imp_objc_alloc(g_cls_UIAlertAction);
  act->title = strdup(str_to_cstr(title));
  act->style = style;
  act->handler = (AppleBlockLiteral *)imp_block_copy(handler);
  return act;
}

static void uiwindow_setRootVC(void *self, const char *sel, void *vc) {
  (void)sel;
  ApksimView *win = (ApksimView *)self;
  win->root_vc = vc;
  win->subview_count = 0;
  if (vc) {
    ApksimView *rootView = (ApksimView *)apksim_objc_msgSend(vc, "view");
    if (rootView) uiview_addSubview(win, "addSubview:", rootView);
  }
}
static void *uiwindow_rootVC(void *self, const char *sel) { (void)sel; return ((ApksimView *)self)->root_vc; }
static void uiwindow_makeKeyAndVisible(void *self, const char *sel) { (void)sel; g_key_window = (ApksimView *)self; }

static void init_uikit_classes(void) {
  g_cls_NSObject = make_host_class("NSObject", NULL, sizeof(ApksimObject));
  class_add_imp(g_cls_NSObject, "init", (void *)nsobject_init);
  class_add_imp(g_cls_NSObject, "class", (void *)nsobject_class);
  class_add_class_imp(g_cls_NSObject, "alloc", (void *)nsobject_alloc);
  class_add_class_imp(g_cls_NSObject, "new", (void *)nsobject_new);
  class_add_class_imp(g_cls_NSObject, "class", (void *)nsobject_class);

  g_cls_StackBlock = make_host_class("__NSStackBlock__", g_cls_NSObject, sizeof(AppleBlockLiteral));
  g_cls_GlobalBlock = make_host_class("__NSGlobalBlock__", g_cls_NSObject, sizeof(AppleBlockLiteral));
  g_cls_MallocBlock = make_host_class("__NSMallocBlock__", g_cls_NSObject, sizeof(AppleBlockLiteral));

  g_cls_NSString = make_host_class("NSString", g_cls_NSObject, sizeof(ApksimString));
  class_add_class_imp(g_cls_NSString, "stringWithFormat:", (void *)nsstring_stringWithFormat);
  class_add_class_imp(g_cls_NSString, "stringWithUTF8String:", (void *)nsstring_withUTF8);
  class_add_imp(g_cls_NSString, "UTF8String", (void *)nsstring_utf8);
  class_add_imp(g_cls_NSString, "length", (void *)nsstring_length);
  class_add_imp(g_cls_NSString, "isEqualToString:", (void *)nsstring_isEqualToString);
  class_add_imp(g_cls_NSString, "stringByAppendingString:", (void *)nsstring_appending);
  class_add_imp(g_cls_NSString, "integerValue", (void *)nsstring_intValue);
  class_add_imp(g_cls_NSString, "copy", (void *)nsstring_copy);

  g_cls_NSArray = make_host_class("NSArray", g_cls_NSObject, sizeof(ApksimArray));
  class_add_class_imp(g_cls_NSArray, "array", (void *)nsarray_array);
  class_add_class_imp(g_cls_NSArray, "arrayWithObjects:count:", (void *)nsarray_withObjectsCount);
  class_add_imp(g_cls_NSArray, "count", (void *)nsarray_count);
  class_add_imp(g_cls_NSArray, "objectAtIndex:", (void *)nsarray_objectAtIndex);
  class_add_imp(g_cls_NSArray, "objectAtIndexedSubscript:", (void *)nsarray_objectAtIndex);
  class_add_imp(g_cls_NSArray, "lastObject", (void *)nsarray_lastObject);
  class_add_imp(g_cls_NSArray, "firstObject", (void *)nsarray_firstObject);

  g_cls_NSMutableArray = make_host_class("NSMutableArray", g_cls_NSArray, sizeof(ApksimArray));
  class_add_imp(g_cls_NSMutableArray, "addObject:", (void *)nsmutarray_addObject);
  class_add_imp(g_cls_NSMutableArray, "removeAllObjects", (void *)nsmutarray_removeAll);
  class_add_imp(g_cls_NSMutableArray, "removeObjectAtIndex:", (void *)nsmutarray_removeAtIndex);

  g_cls_NSUserDefaults = make_host_class("NSUserDefaults", g_cls_NSObject, sizeof(ApksimDefaults));
  class_add_class_imp(g_cls_NSUserDefaults, "standardUserDefaults", (void *)nsdefaults_standard);
  class_add_imp(g_cls_NSUserDefaults, "setObject:forKey:", (void *)nsdefaults_setObject);
  class_add_imp(g_cls_NSUserDefaults, "objectForKey:", (void *)nsdefaults_stringForKey);
  class_add_imp(g_cls_NSUserDefaults, "stringForKey:", (void *)nsdefaults_stringForKey);
  class_add_imp(g_cls_NSUserDefaults, "setInteger:forKey:", (void *)nsdefaults_setInt);
  class_add_imp(g_cls_NSUserDefaults, "integerForKey:", (void *)nsdefaults_intForKey);
  class_add_imp(g_cls_NSUserDefaults, "setBool:forKey:", (void *)nsdefaults_setBool);
  class_add_imp(g_cls_NSUserDefaults, "boolForKey:", (void *)nsdefaults_boolForKey);
  class_add_imp(g_cls_NSUserDefaults, "synchronize", (void *)nsdefaults_sync);

  g_cls_UIColor = make_host_class("UIColor", g_cls_NSObject, sizeof(ApksimColor));
  class_add_class_imp(g_cls_UIColor, "colorWithRed:green:blue:alpha:", (void *)uicolor_rgba);
  class_add_class_imp(g_cls_UIColor, "whiteColor", (void *)uicolor_white);
  class_add_class_imp(g_cls_UIColor, "blackColor", (void *)uicolor_black);
  class_add_class_imp(g_cls_UIColor, "clearColor", (void *)uicolor_clear);
  class_add_class_imp(g_cls_UIColor, "systemBackgroundColor", (void *)uicolor_sysbg);
  class_add_class_imp(g_cls_UIColor, "secondarySystemBackgroundColor", (void *)uicolor_secsysbg);
  class_add_class_imp(g_cls_UIColor, "labelColor", (void *)uicolor_label);
  class_add_class_imp(g_cls_UIColor, "secondaryLabelColor", (void *)uicolor_seclabel);
  class_add_class_imp(g_cls_UIColor, "systemBlueColor", (void *)uicolor_blue);
  class_add_class_imp(g_cls_UIColor, "systemGreenColor", (void *)uicolor_green);
  class_add_class_imp(g_cls_UIColor, "systemRedColor", (void *)uicolor_red);
  class_add_class_imp(g_cls_UIColor, "systemOrangeColor", (void *)uicolor_orange);
  class_add_class_imp(g_cls_UIColor, "systemGrayColor", (void *)uicolor_gray);

  g_cls_UIFont = make_host_class("UIFont", g_cls_NSObject, sizeof(ApksimFont));
  class_add_class_imp(g_cls_UIFont, "systemFontOfSize:", (void *)uifont_sys);
  class_add_class_imp(g_cls_UIFont, "boldSystemFontOfSize:", (void *)uifont_bold);
  class_add_class_imp(g_cls_UIFont, "monospacedSystemFontOfSize:weight:", (void *)uifont_sys);

  g_cls_CALayer = make_host_class("CALayer", g_cls_NSObject, sizeof(ApksimLayer));
  class_add_imp(g_cls_CALayer, "setCornerRadius:", (void *)calayer_setCornerRadius);
  class_add_imp(g_cls_CALayer, "setBorderWidth:", (void *)calayer_setBorderWidth);
  class_add_imp(g_cls_CALayer, "setMasksToBounds:", (void *)calayer_setMasks);

  g_cls_UIResponder = make_host_class("UIResponder", g_cls_NSObject, sizeof(ApksimObject));
  g_cls_UIScreen = make_host_class("UIScreen", g_cls_NSObject, sizeof(ApksimObject));
  class_add_class_imp(g_cls_UIScreen, "mainScreen", (void *)uiscreen_main);
  class_add_imp(g_cls_UIScreen, "bounds", (void *)uiscreen_bounds);
  class_add_imp(g_cls_UIScreen, "scale", (void *)uiscreen_scale);

  g_cls_UIView = make_host_class("UIView", g_cls_UIResponder, sizeof(ApksimView));
  class_add_imp(g_cls_UIView, "initWithFrame:", (void *)uiview_initWithFrame);
  class_add_imp(g_cls_UIView, "setFrame:", (void *)uiview_setFrame);
  class_add_imp(g_cls_UIView, "frame", (void *)uiview_frame);
  class_add_imp(g_cls_UIView, "bounds", (void *)uiview_bounds);
  class_add_imp(g_cls_UIView, "setBackgroundColor:", (void *)uiview_setBg);
  class_add_imp(g_cls_UIView, "backgroundColor", (void *)uiview_bg);
  class_add_imp(g_cls_UIView, "addSubview:", (void *)uiview_addSubview);
  class_add_imp(g_cls_UIView, "removeFromSuperview", (void *)uiview_removeFromSuperview);
  class_add_imp(g_cls_UIView, "subviews", (void *)uiview_subviews);
  class_add_imp(g_cls_UIView, "superview", (void *)uiview_superview);
  class_add_imp(g_cls_UIView, "setHidden:", (void *)uiview_setHidden);
  class_add_imp(g_cls_UIView, "isHidden", (void *)uiview_isHidden);
  class_add_imp(g_cls_UIView, "setTag:", (void *)uiview_setTag);
  class_add_imp(g_cls_UIView, "tag", (void *)uiview_tag);
  class_add_imp(g_cls_UIView, "viewWithTag:", (void *)uiview_viewWithTag);
  class_add_imp(g_cls_UIView, "setAlpha:", (void *)uiview_setAlpha);
  class_add_imp(g_cls_UIView, "layer", (void *)uiview_layer);

  g_cls_UILabel = make_host_class("UILabel", g_cls_UIView, sizeof(ApksimView));
  class_add_imp(g_cls_UILabel, "setText:", (void *)uilabel_setText);
  class_add_imp(g_cls_UILabel, "text", (void *)uilabel_text);
  class_add_imp(g_cls_UILabel, "setTextColor:", (void *)uilabel_setTextColor);
  class_add_imp(g_cls_UILabel, "setFont:", (void *)uilabel_setFont);
  class_add_imp(g_cls_UILabel, "setTextAlignment:", (void *)uilabel_setAlignment);
  class_add_imp(g_cls_UILabel, "setNumberOfLines:", (void *)uilabel_setNumberOfLines);

  g_cls_UIButton = make_host_class("UIButton", g_cls_UIView, sizeof(ApksimView));
  class_add_class_imp(g_cls_UIButton, "buttonWithType:", (void *)uibutton_buttonWithType);
  class_add_imp(g_cls_UIButton, "setTitle:forState:", (void *)uibutton_setTitle);
  class_add_imp(g_cls_UIButton, "setTitleColor:forState:", (void *)uibutton_setTitleColor);
  class_add_imp(g_cls_UIButton, "addTarget:action:forControlEvents:", (void *)uicontrol_addTarget);

  g_cls_UITextField = make_host_class("UITextField", g_cls_UIView, sizeof(ApksimView));
  class_add_imp(g_cls_UITextField, "setText:", (void *)uilabel_setText);
  class_add_imp(g_cls_UITextField, "text", (void *)uilabel_text);
  class_add_imp(g_cls_UITextField, "setPlaceholder:", (void *)uitextfield_setPlaceholder);
  class_add_imp(g_cls_UITextField, "placeholder", (void *)uitextfield_placeholder);
  class_add_imp(g_cls_UITextField, "setTextColor:", (void *)uilabel_setTextColor);
  class_add_imp(g_cls_UITextField, "setFont:", (void *)uilabel_setFont);
  class_add_imp(g_cls_UITextField, "setBorderStyle:", (void *)uitextfield_setBorderStyle);
  class_add_imp(g_cls_UITextField, "becomeFirstResponder", (void *)uitextfield_becomeFirstResponder);
  class_add_imp(g_cls_UITextField, "resignFirstResponder", (void *)uitextfield_resignFirstResponder);
  class_add_imp(g_cls_UITextField, "addTarget:action:forControlEvents:", (void *)uicontrol_addTarget);

  g_cls_UISwitch = make_host_class("UISwitch", g_cls_UIView, sizeof(ApksimView));
  class_add_imp(g_cls_UISwitch, "setOn:", (void *)uiswitch_setOn);
  class_add_imp(g_cls_UISwitch, "setOn:animated:", (void *)uiswitch_setOnAnimated);
  class_add_imp(g_cls_UISwitch, "isOn", (void *)uiswitch_isOn);
  class_add_imp(g_cls_UISwitch, "setOnTintColor:", (void *)uiswitch_setOnTintColor);
  class_add_imp(g_cls_UISwitch, "addTarget:action:forControlEvents:", (void *)uicontrol_addTarget);

  g_cls_UIScrollView = make_host_class("UIScrollView", g_cls_UIView, sizeof(ApksimView));
  class_add_imp(g_cls_UIScrollView, "setContentSize:", (void *)uiscroll_setContentSize);
  class_add_imp(g_cls_UIScrollView, "setContentOffset:", (void *)uiscroll_setContentOffset);
  class_add_imp(g_cls_UIScrollView, "contentOffset", (void *)uiscroll_contentOffset);

  g_cls_UIWindow = make_host_class("UIWindow", g_cls_UIView, sizeof(ApksimView));
  class_add_imp(g_cls_UIWindow, "setRootViewController:", (void *)uiwindow_setRootVC);
  class_add_imp(g_cls_UIWindow, "rootViewController", (void *)uiwindow_rootVC);
  class_add_imp(g_cls_UIWindow, "makeKeyAndVisible", (void *)uiwindow_makeKeyAndVisible);

  g_cls_UIViewController = make_host_class("UIViewController", g_cls_UIResponder, sizeof(ApksimViewController));
  class_add_imp(g_cls_UIViewController, "view", (void *)uivc_view);
  class_add_imp(g_cls_UIViewController, "viewDidLoad", (void *)uivc_viewDidLoad);
  class_add_imp(g_cls_UIViewController, "viewWillAppear:", (void *)uivc_viewWillAppear);
  class_add_imp(g_cls_UIViewController, "setTitle:", (void *)uivc_setTitle);
  class_add_imp(g_cls_UIViewController, "title", (void *)uivc_title);
  class_add_imp(g_cls_UIViewController, "navigationController", (void *)uivc_navController);
  class_add_imp(g_cls_UIViewController, "presentViewController:animated:completion:", (void *)uivc_presentVC);
  class_add_imp(g_cls_UIViewController, "dismissViewControllerAnimated:completion:", (void *)uivc_dismissVC);

  g_cls_UINavigationController = make_host_class("UINavigationController", g_cls_UIViewController, sizeof(ApksimViewController));
  class_add_imp(g_cls_UINavigationController, "initWithRootViewController:", (void *)uinav_initWithRootVC);
  class_add_imp(g_cls_UINavigationController, "pushViewController:animated:", (void *)uinav_pushVC);
  class_add_imp(g_cls_UINavigationController, "popViewControllerAnimated:", (void *)uinav_popVC);
  class_add_imp(g_cls_UINavigationController, "topViewController", (void *)uinav_topVC);
  class_add_imp(g_cls_UINavigationController, "viewControllers", (void *)uinav_viewControllers);

  g_cls_UIAlertController = make_host_class("UIAlertController", g_cls_UIViewController, sizeof(ApksimViewController));
  class_add_class_imp(g_cls_UIAlertController, "alertControllerWithTitle:message:preferredStyle:", (void *)uialert_create);
  class_add_imp(g_cls_UIAlertController, "addAction:", (void *)uialert_addAction);

  g_cls_UIAlertAction = make_host_class("UIAlertAction", g_cls_NSObject, sizeof(ApksimAlertAction));
  class_add_class_imp(g_cls_UIAlertAction, "actionWithTitle:style:handler:", (void *)uialertaction_create);
}

// ---- Embedded 5x7 ASCII Font & 2D RGBA Software Renderer + PNG Writer ----
static const uint8_t FONT5X7[96][5] = {
  {0x00,0x00,0x00,0x00,0x00},{0x00,0x00,0x5f,0x00,0x00},{0x00,0x07,0x00,0x07,0x00},{0x14,0x7f,0x14,0x7f,0x14},
  {0x24,0x2a,0x7f,0x2a,0x12},{0x23,0x13,0x08,0x64,0x62},{0x36,0x49,0x55,0x22,0x50},{0x00,0x05,0x03,0x00,0x00},
  {0x00,0x1c,0x22,0x41,0x00},{0x00,0x41,0x22,0x1c,0x00},{0x14,0x08,0x3e,0x08,0x14},{0x08,0x08,0x3e,0x08,0x08},
  {0x00,0x50,0x30,0x00,0x00},{0x08,0x08,0x08,0x08,0x08},{0x00,0x60,0x60,0x00,0x00},{0x20,0x10,0x08,0x04,0x02},
  {0x3e,0x51,0x49,0x45,0x3e},{0x00,0x42,0x7f,0x40,0x00},{0x42,0x61,0x51,0x49,0x46},{0x21,0x41,0x45,0x4b,0x31},
  {0x18,0x14,0x12,0x7f,0x10},{0x27,0x45,0x45,0x45,0x39},{0x3c,0x4a,0x49,0x49,0x30},{0x01,0x71,0x09,0x05,0x03},
  {0x36,0x49,0x49,0x49,0x36},{0x06,0x49,0x49,0x29,0x1e},{0x00,0x36,0x36,0x00,0x00},{0x00,0x56,0x36,0x00,0x00},
  {0x08,0x14,0x22,0x41,0x00},{0x14,0x14,0x14,0x14,0x14},{0x00,0x41,0x22,0x14,0x08},{0x02,0x01,0x51,0x09,0x06},
  {0x32,0x49,0x79,0x41,0x3e},{0x7e,0x11,0x11,0x11,0x7e},{0x7f,0x49,0x49,0x49,0x36},{0x3e,0x41,0x41,0x41,0x22},
  {0x7f,0x41,0x41,0x22,0x1c},{0x7f,0x49,0x49,0x49,0x41},{0x7f,0x09,0x09,0x09,0x01},{0x3e,0x41,0x49,0x49,0x7a},
  {0x7f,0x08,0x08,0x08,0x7f},{0x00,0x41,0x7f,0x41,0x00},{0x20,0x40,0x41,0x3f,0x01},{0x7f,0x08,0x14,0x22,0x41},
  {0x7f,0x40,0x40,0x40,0x40},{0x7f,0x02,0x0c,0x02,0x7f},{0x7f,0x04,0x08,0x10,0x7f},{0x3e,0x41,0x41,0x41,0x3e},
  {0x7f,0x09,0x09,0x09,0x06},{0x3e,0x41,0x51,0x21,0x5e},{0x7f,0x09,0x19,0x29,0x46},{0x46,0x49,0x49,0x49,0x31},
  {0x01,0x01,0x7f,0x01,0x01},{0x3f,0x40,0x40,0x40,0x3f},{0x1f,0x20,0x40,0x20,0x1f},{0x3f,0x40,0x38,0x40,0x3f},
  {0x63,0x14,0x08,0x14,0x63},{0x07,0x08,0x70,0x08,0x07},{0x61,0x51,0x49,0x45,0x43},{0x00,0x7f,0x41,0x41,0x00},
  {0x02,0x04,0x08,0x10,0x20},{0x00,0x41,0x41,0x7f,0x00},{0x04,0x02,0x01,0x02,0x04},{0x40,0x40,0x40,0x40,0x40},
  {0x00,0x01,0x02,0x04,0x00},{0x20,0x54,0x54,0x54,0x78},{0x7f,0x48,0x44,0x44,0x38},{0x38,0x44,0x44,0x44,0x20},
  {0x38,0x44,0x44,0x48,0x7f},{0x38,0x54,0x54,0x54,0x18},{0x08,0x7e,0x09,0x01,0x02},{0x0c,0x52,0x52,0x52,0x3e},
  {0x7f,0x08,0x04,0x04,0x78},{0x00,0x44,0x7d,0x40,0x00},{0x20,0x40,0x44,0x3d,0x00},{0x7f,0x10,0x28,0x44,0x00},
  {0x00,0x41,0x7f,0x40,0x00},{0x7c,0x04,0x18,0x04,0x78},{0x7c,0x08,0x04,0x04,0x78},{0x38,0x44,0x44,0x44,0x38},
  {0x7c,0x14,0x14,0x14,0x08},{0x08,0x14,0x14,0x18,0x7c},{0x7c,0x08,0x04,0x04,0x08},{0x48,0x54,0x54,0x54,0x20},
  {0x04,0x3f,0x44,0x40,0x20},{0x3c,0x40,0x40,0x20,0x7c},{0x1c,0x20,0x40,0x20,0x1c},{0x3c,0x40,0x30,0x40,0x3c},
  {0x44,0x28,0x10,0x28,0x44},{0x0c,0x50,0x50,0x50,0x3c},{0x44,0x64,0x54,0x4c,0x44},{0x00,0x08,0x36,0x41,0x00},
  {0x00,0x00,0x7f,0x00,0x00},{0x00,0x41,0x36,0x08,0x00},{0x10,0x08,0x08,0x10,0x08},{0x00,0x00,0x00,0x00,0x00},
};

#define FB_W 786
#define FB_H 1704
#define FB_SCALE 2.0
static uint8_t g_fb[FB_W * FB_H * 4];

static void fb_blend_px(int x, int y, uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
  if (x < 0 || y < 0 || x >= FB_W || y >= FB_H || a == 0) return;
  uint8_t *p = &g_fb[(y * FB_W + x) * 4];
  if (a == 255) { p[0] = r; p[1] = g; p[2] = b; p[3] = 255; return; }
  uint32_t inv = 255 - a;
  p[0] = (uint8_t)((r * a + p[0] * inv) / 255);
  p[1] = (uint8_t)((g * a + p[1] * inv) / 255);
  p[2] = (uint8_t)((b * a + p[2] * inv) / 255);
  p[3] = 255;
}

static void fb_fill_round_rect_clip(int x0, int y0, int w, int h, int rad,
                                    int cx0, int cy0, int cx1, int cy1,
                                    uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
  if (w <= 0 || h <= 0 || a == 0) return;
  if (rad > w / 2) rad = w / 2;
  if (rad > h / 2) rad = h / 2;
  int sy0 = y0 < cy0 ? cy0 : y0, sy1 = (y0 + h) > cy1 ? cy1 : (y0 + h);
  int sx0 = x0 < cx0 ? cx0 : x0, sx1 = (x0 + w) > cx1 ? cx1 : (x0 + w);
  for (int y = sy0; y < sy1; y++) {
    for (int x = sx0; x < sx1; x++) {
      if (rad > 0) {
        int dx = 0, dy = 0;
        if (x < x0 + rad) dx = (x0 + rad) - x;
        else if (x >= x0 + w - rad) dx = x - (x0 + w - rad - 1);
        if (y < y0 + rad) dy = (y0 + rad) - y;
        else if (y >= y0 + h - rad) dy = y - (y0 + h - rad - 1);
        if (dx * dx + dy * dy > rad * rad) continue;
      }
      fb_blend_px(x, y, r, g, b, a);
    }
  }
}

static void fb_stroke_round_rect(int x0, int y0, int w, int h, int thick, uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
  fb_fill_round_rect_clip(x0, y0, w, thick, 0, 0, 0, FB_W, FB_H, r, g, b, a);
  fb_fill_round_rect_clip(x0, y0 + h - thick, w, thick, 0, 0, 0, FB_W, FB_H, r, g, b, a);
  fb_fill_round_rect_clip(x0, y0, thick, h, 0, 0, 0, FB_W, FB_H, r, g, b, a);
  fb_fill_round_rect_clip(x0 + w - thick, y0, thick, h, 0, 0, 0, FB_W, FB_H, r, g, b, a);
}

static void fb_draw_text_clip(const char *s, int x0, int y0, int w, int h, int scale, int align,
                              int cx0, int cy0, int cx1, int cy1, uint8_t r, uint8_t g, uint8_t b) {
  if (!s || !*s) return;
  if (scale < 1) scale = 1;
  int len = (int)strlen(s);
  int tw = len * 6 * scale - scale;
  int th = 7 * scale;
  int sx = x0;
  if (align == 1) sx = x0 + (w - tw) / 2;
  else if (align == 2) sx = x0 + w - tw;
  int sy = y0 + (h - th) / 2;
  for (int i = 0; i < len; i++) {
    unsigned char ch = (unsigned char)s[i];
    if (ch < 32 || ch > 127) ch = '?';
    const uint8_t *col = FONT5X7[ch - 32];
    for (int cx = 0; cx < 5; cx++) {
      for (int cy = 0; cy < 7; cy++) {
        if (col[cx] & (1u << cy)) {
          for (int dx = 0; dx < scale; dx++) {
            for (int dy = 0; dy < scale; dy++) {
              int px = sx + (i * 6 + cx) * scale + dx;
              int py = sy + cy * scale + dy;
              if (px >= cx0 && px < cx1 && py >= cy0 && py < cy1) {
                fb_blend_px(px, py, r, g, b, 255);
              }
            }
          }
        }
      }
    }
  }
}

static void render_view_rec(ApksimView *v, double ox, double oy, int cx0, int cy0, int cx1, int cy1) {
  if (!v || v->hidden || v->alpha <= 0.01) return;
  double ax = ox + v->frame.x;
  double ay = oy + v->frame.y;
  int px = (int)llround(ax * FB_SCALE);
  int py = (int)llround(ay * FB_SCALE);
  int pw = (int)llround(v->frame.w * FB_SCALE);
  int ph = (int)llround(v->frame.h * FB_SCALE);
  int rad = v->layer ? (int)llround(v->layer->corner_radius * FB_SCALE) : 0;
  if (v->isa == g_cls_UIView && v->frame.w < 390 && rad == 0) rad = 24;

  if (v->isa == g_cls_UISwitch) {
    uint8_t br = v->is_on && v->on_tint_color ? (uint8_t)llround(v->on_tint_color->r * 255.0) : 90;
    uint8_t bg = v->is_on && v->on_tint_color ? (uint8_t)llround(v->on_tint_color->g * 255.0) : 96;
    uint8_t bb = v->is_on && v->on_tint_color ? (uint8_t)llround(v->on_tint_color->b * 255.0) : 112;
    fb_fill_round_rect_clip(px, py, pw, ph, ph / 2, cx0, cy0, cx1, cy1, br, bg, bb, 255);
    int ksz = ph - 8;
    int kx = v->is_on ? (px + pw - ksz - 4) : (px + 4);
    fb_fill_round_rect_clip(kx, py + 4, ksz, ksz, ksz / 2, cx0, cy0, cx1, cy1, 255, 255, 255, 255);
    return;
  }

  if (v->bg_color && v->bg_color->a > 0.01) {
    fb_fill_round_rect_clip(px, py, pw, ph, rad, cx0, cy0, cx1, cy1,
                            (uint8_t)llround(v->bg_color->r * 255.0),
                            (uint8_t)llround(v->bg_color->g * 255.0),
                            (uint8_t)llround(v->bg_color->b * 255.0),
                            (uint8_t)llround(v->bg_color->a * v->alpha * 255.0));
  } else if (v->isa == g_cls_UITextField) {
    uint8_t bg = g_dark_appearance ? 32 : 246;
    fb_fill_round_rect_clip(px, py, pw, ph, rad > 0 ? rad : 16, cx0, cy0, cx1, cy1, bg, bg + 4, bg + 10, 255);
  }

  if (v->isa == g_cls_UITextField) {
    bool foc = (v == g_focused_field);
    fb_stroke_round_rect(px, py, pw, ph, foc ? 4 : 2, foc ? 64 : 110, foc ? 148 : 120, foc ? 255 : 140, 255);
  }

  const char *display_txt = (v->text && v->text[0]) ? v->text :
                            ((v->isa == g_cls_UITextField && v->placeholder && v->placeholder[0]) ? v->placeholder : NULL);
  if (display_txt) {
    bool is_placeholder = !(v->text && v->text[0]);
    uint8_t tr = 255, tg = 255, tb = 255;
    if (is_placeholder) {
      tr = 135; tg = 142; tb = 160;
    } else if (v->text_color) {
      tr = (uint8_t)llround(v->text_color->r * 255.0);
      tg = (uint8_t)llround(v->text_color->g * 255.0);
      tb = (uint8_t)llround(v->text_color->b * 255.0);
    } else if (!g_dark_appearance && v->isa != g_cls_UIButton) {
      tr = 20; tg = 24; tb = 36;
    }
    int fscale = 4;
    if (v->font) {
      fscale = (int)llround((v->font->size * FB_SCALE) / 9.5);
      if (fscale < 2) fscale = 2;
      if (fscale > 8) fscale = 8;
    }
    int pad = (v->isa == g_cls_UITextField) ? 20 : 8;
    fb_draw_text_clip(display_txt, px + pad, py, pw - pad * 2, ph, fscale, (int)v->text_alignment,
                      cx0, cy0, cx1, cy1, tr, tg, tb);
  }

  int ncx0 = cx0, ncy0 = cy0, ncx1 = cx1, ncy1 = cy1;
  double child_ox = ax, child_oy = ay;
  if (v->isa == g_cls_UIScrollView) {
    if (px > ncx0) ncx0 = px;
    if (py > ncy0) ncy0 = py;
    if (px + pw < ncx1) ncx1 = px + pw;
    if (py + ph < ncy1) ncy1 = py + ph;
    child_ox -= v->content_offset.x;
    child_oy -= v->content_offset.y;
  }
  for (size_t i = 0; i < v->subview_count; i++) {
    render_view_rec(v->subviews[i], child_ox, child_oy, ncx0, ncy0, ncx1, ncy1);
  }
}

static void get_alert_action_rect(size_t idx, size_t total, int *x, int *y, int *w, int *h) {
  int box_w = 560, box_x = (FB_W - box_w) / 2;
  int btn_y = 920;
  int btn_h = 84;
  if (total == 2) {
    *w = box_w / 2 - 2;
    *x = box_x + (int)idx * (*w + 4);
    *y = btn_y;
    *h = btn_h;
  } else {
    *w = box_w;
    *x = box_x;
    *y = btn_y + (int)idx * (btn_h + 2);
    *h = btn_h;
  }
}

static void render_alert_overlay(void) {
  if (!g_presented_alert) return;
  fb_fill_round_rect_clip(0, 0, FB_W, FB_H, 0, 0, 0, FB_W, FB_H, 0, 0, 0, 145);
  int box_w = 560, box_x = (FB_W - box_w) / 2, box_y = 660;
  size_t n = g_presented_alert->alert_action_count;
  int extra = n > 2 ? (int)(n - 1) * 86 : 0;
  int box_h = 344 + extra;
  fb_fill_round_rect_clip(box_x, box_y, box_w, box_h, 32, 0, 0, FB_W, FB_H, 36, 40, 54, 250);
  if (g_presented_alert->title) {
    fb_draw_text_clip(g_presented_alert->title, box_x + 24, box_y + 32, box_w - 48, 60, 4, 1, 0, 0, FB_W, FB_H, 255, 255, 255);
  }
  if (g_presented_alert->alert_message) {
    fb_draw_text_clip(g_presented_alert->alert_message, box_x + 24, box_y + 110, box_w - 48, 120, 3, 1, 0, 0, FB_W, FB_H, 195, 205, 225);
  }
  for (size_t i = 0; i < n; i++) {
    ApksimAlertAction *act = (ApksimAlertAction *)g_presented_alert->alert_actions[i];
    int ax, ay, aw, ah;
    get_alert_action_rect(i, n, &ax, &ay, &aw, &ah);
    fb_fill_round_rect_clip(ax, ay, aw, ah, 12, 0, 0, FB_W, FB_H, 48, 54, 72, 255);
    uint8_t r = act->style == 2 ? 255 : 90, g = act->style == 2 ? 95 : 175, b = act->style == 2 ? 105 : 255;
    fb_draw_text_clip(act->title, ax, ay, aw, ah, 3, 1, 0, 0, FB_W, FB_H, r, g, b);
  }
}

static void render_framebuffer(void) {
  memset(g_fb, 0, sizeof(g_fb));
  if (g_key_window) {
    render_view_rec(g_key_window, 0, 0, 0, 0, FB_W, FB_H);
  }
  render_alert_overlay();
  fb_fill_round_rect_clip(FB_W / 2 - 90, 22, 180, 44, 22, 0, 0, FB_W, FB_H, 0, 0, 0, 255);
  uint8_t sr = g_dark_appearance ? 220 : 30, sg = g_dark_appearance ? 225 : 35, sb = g_dark_appearance ? 235 : 48;
  fb_draw_text_clip("9:41", 40, 24, 120, 40, 4, 0, 0, 0, FB_W, FB_H, sr, sg, sb);
  fb_draw_text_clip("LINUX ARM64", FB_W - 260, 24, 230, 40, 3, 2, 0, 0, FB_W, FB_H, 60, 195, 115);
  g_frame_count++;
}

static void write_be32(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)(v >> 24); p[1] = (uint8_t)(v >> 16);
  p[2] = (uint8_t)(v >> 8);  p[3] = (uint8_t)(v);
}

static bool write_png(const char *path) {
  render_framebuffer();
  size_t raw_len = (size_t)FB_H * (1 + (size_t)FB_W * 4);
  uint8_t *raw = (uint8_t *)malloc(raw_len);
  if (!raw) return false;
  for (int y = 0; y < FB_H; y++) {
    uint8_t *row = raw + (size_t)y * (1 + (size_t)FB_W * 4);
    row[0] = 0;
    memcpy(row + 1, g_fb + (size_t)y * FB_W * 4, (size_t)FB_W * 4);
  }
  uLongf comp_len = compressBound((uLong)raw_len);
  uint8_t *comp = (uint8_t *)malloc(comp_len);
  if (!comp || compress2(comp, &comp_len, raw, (uLong)raw_len, 6) != Z_OK) {
    free(raw); free(comp); return false;
  }
  free(raw);

  FILE *f = fopen(path, "wb");
  if (!f) { free(comp); return false; }
  static const uint8_t sig[8] = {137, 80, 78, 71, 13, 10, 26, 10};
  fwrite(sig, 1, 8, f);

  uint8_t ihdr[13];
  write_be32(ihdr + 0, FB_W);
  write_be32(ihdr + 4, FB_H);
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;

  #define WRITE_CHUNK(TAG, DATA, LEN) do { \
    uint8_t hdr[8]; write_be32(hdr, (uint32_t)(LEN)); memcpy(hdr + 4, (TAG), 4); \
    fwrite(hdr, 1, 8, f); \
    if ((LEN) > 0) fwrite((DATA), 1, (LEN), f); \
    uint32_t crc = (uint32_t)crc32(0, (const Bytef *)(TAG), 4); \
    if ((LEN) > 0) crc = (uint32_t)crc32(crc, (const Bytef *)(DATA), (uInt)(LEN)); \
    uint8_t cb[4]; write_be32(cb, crc); fwrite(cb, 1, 4, f); \
  } while (0)

  WRITE_CHUNK("IHDR", ihdr, 13);
  WRITE_CHUNK("IDAT", comp, comp_len);
  WRITE_CHUNK("IEND", "", 0);
  #undef WRITE_CHUNK

  fclose(f);
  free(comp);
  return true;
}

// ---- Accessibility Tree & Input Dispatch ----
static void walk_nodes_rec(ApksimView *v, double ox, double oy, char *buf, size_t cap, size_t *off) {
  if (!v || v->hidden) return;
  double ax = ox + v->frame.x, ay = oy + v->frame.y;
  int l = (int)llround(ax * FB_SCALE), t = (int)llround(ay * FB_SCALE);
  int r = (int)llround((ax + v->frame.w) * FB_SCALE), b = (int)llround((ay + v->frame.h) * FB_SCALE);
  bool clickable = (v->isa == g_cls_UIButton && v->target && v->action_sel) ||
                   v->isa == g_cls_UITextField || v->isa == g_cls_UISwitch;
  const char *role = v->isa == g_cls_UIButton ? "Button" :
                     v->isa == g_cls_UILabel ? "StaticText" :
                     v->isa == g_cls_UITextField ? "TextField" :
                     v->isa == g_cls_UISwitch ? "Switch" :
                     (v->isa ? v->isa->name : "UIView");
  const char *txt = (v->text && v->text[0]) ? v->text :
                    (v->isa == g_cls_UITextField && v->placeholder ? v->placeholder :
                    (v->isa == g_cls_UISwitch ? (v->is_on ? "ON" : "OFF") : NULL));
  if (clickable || (txt && txt[0]) || v->isa == g_cls_UIWindow) {
    int n = snprintf(buf + *off, cap - *off, "[%d,%d,%d,%d] %s%s%s%srole=\"%s\" %s; ",
                     l, t, r, b,
                     clickable ? "clickable " : "",
                     (txt && txt[0]) ? "text=\"" : "",
                     (txt && txt[0]) ? txt : "",
                     (txt && txt[0]) ? "\" " : "",
                     role,
                     clickable ? "actions=\"click\" " : "");
    if (n > 0 && *off + (size_t)n < cap) *off += (size_t)n;
  }
  double cox = ax, coy = ay;
  if (v->isa == g_cls_UIScrollView) { cox -= v->content_offset.x; coy -= v->content_offset.y; }
  for (size_t i = 0; i < v->subview_count; i++) walk_nodes_rec(v->subviews[i], cox, coy, buf, cap, off);
}

static void walk_alert_nodes(char *buf, size_t cap, size_t *off) {
  if (!g_presented_alert) return;
  int n = snprintf(buf + *off, cap - *off, "[113,660,673,1004] text=\"%s\" role=\"Alert\" ; ",
                   g_presented_alert->title ? g_presented_alert->title : "");
  if (n > 0 && *off + (size_t)n < cap) *off += (size_t)n;
  if (g_presented_alert->alert_message && g_presented_alert->alert_message[0]) {
    n = snprintf(buf + *off, cap - *off, "[137,770,649,890] text=\"%s\" role=\"StaticText\" ; ",
                 g_presented_alert->alert_message);
    if (n > 0 && *off + (size_t)n < cap) *off += (size_t)n;
  }
  size_t cnt = g_presented_alert->alert_action_count;
  for (size_t i = 0; i < cnt; i++) {
    ApksimAlertAction *act = (ApksimAlertAction *)g_presented_alert->alert_actions[i];
    int ax, ay, aw, ah;
    get_alert_action_rect(i, cnt, &ax, &ay, &aw, &ah);
    n = snprintf(buf + *off, cap - *off, "[%d,%d,%d,%d] clickable text=\"%s\" role=\"Button\" actions=\"click\" ; ",
                 ax, ay, ax + aw, ay + ah, act->title ? act->title : "");
    if (n > 0 && *off + (size_t)n < cap) *off += (size_t)n;
  }
}

static void activate_control(ApksimView *v) {
  if (!v) return;
  if (v->isa == g_cls_UITextField) {
    g_focused_field = v;
    return;
  }
  if (v->isa == g_cls_UISwitch) {
    v->is_on = !v->is_on;
    if (v->target && v->action_sel) apksim_objc_msgSend(v->target, v->action_sel, v);
    return;
  }
  if (v->isa == g_cls_UIButton && v->target && v->action_sel) {
    if (strcmp(v->action_sel, "popViewControllerAnimated:") == 0) {
      apksim_objc_msgSend(v->target, v->action_sel, 1);
    } else {
      apksim_objc_msgSend(v->target, v->action_sel, v);
    }
  }
}

static ApksimView *hit_control_at(ApksimView *v, double ox, double oy, double px, double py) {
  if (!v || v->hidden) return NULL;
  double ax = ox + v->frame.x, ay = oy + v->frame.y;
  double cox = ax, coy = ay;
  if (v->isa == g_cls_UIScrollView) { cox -= v->content_offset.x; coy -= v->content_offset.y; }
  for (size_t i = v->subview_count; i > 0; i--) {
    ApksimView *hit = hit_control_at(v->subviews[i - 1], cox, coy, px, py);
    if (hit) return hit;
  }
  bool interactive = (v->isa == g_cls_UIButton && v->target && v->action_sel) ||
                     v->isa == g_cls_UITextField || v->isa == g_cls_UISwitch;
  if (interactive) {
    double x = px / FB_SCALE, y = py / FB_SCALE;
    if (x >= ax && x <= ax + v->frame.w && y >= ay && y <= ay + v->frame.h) return v;
  }
  return NULL;
}

static ApksimView *find_control_by_text(ApksimView *v, double ox, double oy, const char *q, int *cx, int *cy) {
  if (!v || v->hidden) return NULL;
  double ax = ox + v->frame.x, ay = oy + v->frame.y;
  bool interactive = (v->isa == g_cls_UIButton && v->target && v->action_sel) ||
                     v->isa == g_cls_UITextField || v->isa == g_cls_UISwitch;
  const char *hay = (v->text && v->text[0]) ? v->text :
                    (v->placeholder && v->placeholder[0] ? v->placeholder :
                    (v->isa == g_cls_UISwitch ? (v->is_on ? "ON" : "OFF") : NULL));
  if (interactive && hay && strcasestr(hay, q)) {
    *cx = (int)llround((ax + v->frame.w * 0.5) * FB_SCALE);
    *cy = (int)llround((ay + v->frame.h * 0.5) * FB_SCALE);
    return v;
  }
  double cox = ax, coy = ay;
  if (v->isa == g_cls_UIScrollView) { cox -= v->content_offset.x; coy -= v->content_offset.y; }
  for (size_t i = 0; i < v->subview_count; i++) {
    ApksimView *hit = find_control_by_text(v->subviews[i], cox, coy, q, cx, cy);
    if (hit) return hit;
  }
  return NULL;
}

static ApksimView *find_scrollview(ApksimView *v) {
  if (!v || v->hidden) return NULL;
  if (v->isa == g_cls_UIScrollView) return v;
  for (size_t i = 0; i < v->subview_count; i++) {
    ApksimView *sv = find_scrollview(v->subviews[i]);
    if (sv) return sv;
  }
  return NULL;
}

static bool invoke_alert_action(ApksimAlertAction *act) {
  g_presented_alert = NULL;
  if (act && act->handler && act->handler->invoke) {
    ((void (*)(void *, void *))act->handler->invoke)(act->handler, act);
  }
  return true;
}

// ---- apksim --control TCP Server Loop (inside UIApplicationMain!) ----
static int imp_UIApplicationMain(int argc, char *argv[], void *principalClass, void *delegateClassName) {
  (void)argc; (void)argv; (void)principalClass;
  const char *delName = str_to_cstr(delegateClassName);
  fprintf(stderr, "[ios-linux] UIApplicationMain(delegate=%s)\n", delName);
  ApksimClass *delCls = find_class_by_name(delName);
  if (!delCls) {
    fprintf(stderr, "[ios-linux] ERROR: delegate class '%s' not registered\n", delName);
    return 1;
  }
  g_app_delegate = imp_objc_alloc_init(delCls);
  apksim_objc_msgSend(g_app_delegate, "application:didFinishLaunchingWithOptions:", NULL, NULL);
  render_framebuffer();

  int sfd = socket(AF_INET, SOCK_STREAM, 0);
  int one = 1;
  setsockopt(sfd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
  struct sockaddr_in addr;
  memset(&addr, 0, sizeof(addr));
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_ANY);
  addr.sin_port = htons((uint16_t)g_control_port);
  if (bind(sfd, (struct sockaddr *)&addr, sizeof(addr)) != 0 || listen(sfd, 16) != 0) {
    perror("bind/listen");
    return 1;
  }
  socklen_t alen = sizeof(addr);
  getsockname(sfd, (struct sockaddr *)&addr, &alen);
  g_control_port = ntohs(addr.sin_port);
  fprintf(stderr, "[apksim] control port %d\n", g_control_port);
  fflush(stderr);

  bool running = true;
  while (running) {
    int cfd = accept(sfd, NULL, NULL);
    if (cfd < 0) continue;
    char line[4096];
    ssize_t n = read(cfd, line, sizeof(line) - 1);
    if (n > 0) {
      line[n] = '\0';
      while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r')) line[--n] = '\0';
      char reply[32768];
      reply[0] = '\0';

      if (strcmp(line, "ping") == 0) {
        snprintf(reply, sizeof(reply), "pong");
      } else if (strcmp(line, "display") == 0) {
        snprintf(reply, sizeof(reply), "%dx%d @2x", FB_W, FB_H);
      } else if (strcmp(line, "stats") == 0) {
        snprintf(reply, sizeof(reply), "frames=%d pid=%d width=%d height=%d platform=ios backend=linux-macho bundleId=%s",
                 g_frame_count, (int)getpid(), FB_W, FB_H, g_bundle_id);
      } else if (strcmp(line, "nodes") == 0 || strcmp(line, "viewtree") == 0) {
        size_t off = 0;
        if (g_presented_alert) walk_alert_nodes(reply, sizeof(reply), &off);
        else walk_nodes_rec(g_key_window, 0, 0, reply, sizeof(reply), &off);
      } else if (strncmp(line, "tap-text ", 9) == 0) {
        const char *q = line + 9;
        if (g_presented_alert) {
          bool matched = false;
          size_t cnt = g_presented_alert->alert_action_count;
          for (size_t i = 0; i < cnt; i++) {
            ApksimAlertAction *act = (ApksimAlertAction *)g_presented_alert->alert_actions[i];
            if (act->title && strcasestr(act->title, q)) {
              int ax, ay, aw, ah;
              get_alert_action_rect(i, cnt, &ax, &ay, &aw, &ah);
              invoke_alert_action(act);
              render_framebuffer();
              snprintf(reply, sizeof(reply), "tapped %d,%d", ax + aw / 2, ay + ah / 2);
              matched = true;
              break;
            }
          }
          if (!matched) snprintf(reply, sizeof(reply), "not found: %s", q);
        } else {
          int cx = 0, cy = 0;
          ApksimView *ctrl = find_control_by_text(g_key_window, 0, 0, q, &cx, &cy);
          if (ctrl) {
            activate_control(ctrl);
            render_framebuffer();
            snprintf(reply, sizeof(reply), "tapped %d,%d", cx, cy);
          } else {
            snprintf(reply, sizeof(reply), "not found: %s", q);
          }
        }
      } else if (strncmp(line, "tap ", 4) == 0) {
        double tx = 0, ty = 0;
        if (sscanf(line + 4, "%lf %lf", &tx, &ty) == 2) {
          if (g_presented_alert) {
            size_t cnt = g_presented_alert->alert_action_count;
            for (size_t i = 0; i < cnt; i++) {
              int ax, ay, aw, ah;
              get_alert_action_rect(i, cnt, &ax, &ay, &aw, &ah);
              if (tx >= ax && tx <= ax + aw && ty >= ay && ty <= ay + ah) {
                invoke_alert_action((ApksimAlertAction *)g_presented_alert->alert_actions[i]);
                break;
              }
            }
            render_framebuffer();
          } else {
            ApksimView *ctrl = hit_control_at(g_key_window, 0, 0, tx, ty);
            if (ctrl) {
              activate_control(ctrl);
              render_framebuffer();
            }
          }
          snprintf(reply, sizeof(reply), "ok");
        } else {
          snprintf(reply, sizeof(reply), "error: tap X Y");
        }
      } else if (strncmp(line, "type ", 5) == 0) {
        const char *txt = line + 5;
        if (!g_focused_field) {
          int cx = 0, cy = 0;
          g_focused_field = find_control_by_text(g_key_window, 0, 0, "", &cx, &cy);
          if (g_focused_field && g_focused_field->isa != g_cls_UITextField) g_focused_field = NULL;
        }
        if (g_focused_field) {
          const char *cur = g_focused_field->text ? g_focused_field->text : "";
          size_t l1 = strlen(cur), l2 = strlen(txt);
          char *buf = (char *)malloc(l1 + l2 + 1);
          memcpy(buf, cur, l1);
          memcpy(buf + l1, txt, l2 + 1);
          free(g_focused_field->text);
          g_focused_field->text = buf;
          if (g_focused_field->target && g_focused_field->action_sel) {
            apksim_objc_msgSend(g_focused_field->target, g_focused_field->action_sel, g_focused_field);
          }
          render_framebuffer();
          snprintf(reply, sizeof(reply), "ok");
        } else {
          snprintf(reply, sizeof(reply), "error: no focused UITextField");
        }
      } else if (strcmp(line, "back") == 0) {
        if (g_presented_alert) {
          g_presented_alert = NULL;
          render_framebuffer();
          snprintf(reply, sizeof(reply), "ok");
        } else if (g_key_window && g_key_window->root_vc &&
                   class_is_kind_of(((ApksimObject *)g_key_window->root_vc)->isa, g_cls_UINavigationController)) {
          apksim_objc_msgSend(g_key_window->root_vc, "popViewControllerAnimated:", 1);
          render_framebuffer();
          snprintf(reply, sizeof(reply), "ok");
        } else {
          snprintf(reply, sizeof(reply), "ok");
        }
      } else if (strncmp(line, "swipe ", 6) == 0) {
        double x1 = 0, y1 = 0, x2 = 0, y2 = 0;
        if (sscanf(line + 6, "%lf %lf %lf %lf", &x1, &y1, &x2, &y2) == 4) {
          ApksimView *sv = find_scrollview(g_key_window);
          if (sv) {
            double dy = (y1 - y2) / FB_SCALE;
            sv->content_offset.y += dy;
            double max_y = sv->content_size.h - sv->frame.h;
            if (max_y < 0) max_y = 0;
            if (sv->content_offset.y < 0) sv->content_offset.y = 0;
            if (sv->content_offset.y > max_y) sv->content_offset.y = max_y;
            render_framebuffer();
          }
          snprintf(reply, sizeof(reply), "ok");
        } else {
          snprintf(reply, sizeof(reply), "error: swipe X1 Y1 X2 Y2");
        }
      } else if (strncmp(line, "appearance ", 11) == 0) {
        g_dark_appearance = (strcmp(line + 11, "dark") == 0);
        render_framebuffer();
        snprintf(reply, sizeof(reply), "ok");
      } else if (strncmp(line, "shot ", 5) == 0) {
        snprintf(reply, sizeof(reply), "%s", write_png(line + 5) ? "ok" : "error: shot failed");
      } else if (strcmp(line, "quit") == 0) {
        snprintf(reply, sizeof(reply), "ok");
        running = false;
      } else {
        snprintf(reply, sizeof(reply), "unknown command: %s", line);
      }
      strcat(reply, "\n");
      ssize_t nw = write(cfd, reply, strlen(reply));
      (void)nw;
    }
    close(cfd);
  }
  close(sfd);
  return 0;
}

// ---- Symbol Resolver for Mach-O Chained Fixups ----
static void *resolve_symbol(const char *sym) {
  if (strcmp(sym, "_objc_msgSend") == 0) return (void *)apksim_objc_msgSend;
  if (strcmp(sym, "_objc_msgSendSuper2") == 0) return (void *)apksim_objc_msgSendSuper2;
  if (strcmp(sym, "_objc_alloc") == 0) return (void *)imp_objc_alloc;
  if (strcmp(sym, "_objc_alloc_init") == 0) return (void *)imp_objc_alloc_init;
  if (strcmp(sym, "_objc_opt_class") == 0) return (void *)imp_objc_opt_class;
  if (strcmp(sym, "_objc_opt_new") == 0) return (void *)imp_objc_opt_new;
  if (strcmp(sym, "_objc_opt_respondsToSelector") == 0) return (void *)imp_objc_opt_respondsToSelector;
  if (strcmp(sym, "_objc_storeStrong") == 0) return (void *)imp_objc_storeStrong;
  if (strcmp(sym, "_objc_initWeak") == 0) return (void *)imp_objc_initWeak;
  if (strcmp(sym, "_objc_copyWeak") == 0) return (void *)imp_objc_copyWeak;
  if (strcmp(sym, "_objc_destroyWeak") == 0) return (void *)imp_objc_destroyWeak;
  if (strcmp(sym, "_objc_loadWeakRetained") == 0) return (void *)imp_objc_loadWeakRetained;
  if (strcmp(sym, "_objc_getProperty") == 0) return (void *)imp_objc_getProperty;
  if (strcmp(sym, "_objc_setProperty_nonatomic_copy") == 0) return (void *)imp_objc_setProperty_nonatomic_copy;
  if (strcmp(sym, "_objc_retainBlock") == 0 || strcmp(sym, "__Block_copy") == 0) return (void *)imp_block_copy;
  if (strcmp(sym, "__Block_release") == 0) return (void *)imp_block_release;
  if (strcmp(sym, "__NSConcreteStackBlock") == 0) return (void *)g_cls_StackBlock;
  if (strcmp(sym, "__NSConcreteGlobalBlock") == 0) return (void *)g_cls_GlobalBlock;
  if (strcmp(sym, "_objc_enumerationMutation") == 0) return (void *)imp_objc_enumerationMutation;
  if (strcmp(sym, "_objc_autoreleasePoolPush") == 0) return (void *)imp_autoreleasePoolPush;
  if (strcmp(sym, "_objc_autoreleasePoolPop") == 0) return (void *)imp_autoreleasePoolPop;
  if (strcmp(sym, "___stack_chk_guard") == 0) return (void *)&g_apksim_stack_chk_guard;
  if (strcmp(sym, "___stack_chk_fail") == 0) return (void *)imp_stack_chk_fail;
  if (strcmp(sym, "_objc_retain") == 0 || strcmp(sym, "_objc_release") == 0 ||
      strncmp(sym, "_objc_release_x", 15) == 0 ||
      strncmp(sym, "_objc_retain_x", 14) == 0 ||
      strcmp(sym, "_objc_retainAutoreleasedReturnValue") == 0 ||
      strcmp(sym, "_objc_retainAutoreleaseReturnValue") == 0 ||
      strcmp(sym, "_objc_claimAutoreleasedReturnValue") == 0 ||
      strcmp(sym, "_objc_autoreleaseReturnValue") == 0) {
    return (void *)apksim_objc_noop_ret;
  }
  if (strcmp(sym, "_NSStringFromClass") == 0) return (void *)imp_NSStringFromClass;
  if (strcmp(sym, "_UIApplicationMain") == 0) return (void *)imp_UIApplicationMain;
  if (strcmp(sym, "___CFConstantStringClassReference") == 0) return (void *)g_cls_NSString;
  if (strcmp(sym, "__objc_empty_cache") == 0) return (void *)&g_objc_empty_cache_sym;
  if (strncmp(sym, "_OBJC_CLASS_$_", 14) == 0) {
    ApksimClass *c = find_class_by_name(sym + 14);
    if (c) return (void *)c;
  }
  if (strncmp(sym, "_OBJC_METACLASS_$_", 18) == 0) {
    ApksimClass *c = find_class_by_name(sym + 18);
    if (c) return (void *)c->isa;
  }
  fprintf(stderr, "[ios-linux] WARN unresolved Mach-O import: %s\n", sym);
  return (void *)apksim_objc_noop_ret;
}

// ---- ARM64 Mach-O Structures & Loader ----
#define MH_MAGIC_64 0xfeedfacfu
#define LC_SEGMENT_64 0x19u
#define LC_MAIN 0x80000028u
#define LC_DYLD_CHAINED_FIXUPS 0x80000034u

typedef struct { uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved; } MachHeader64;
typedef struct { uint32_t cmd, cmdsize; } LoadCmd;
typedef struct {
  uint32_t cmd, cmdsize;
  char segname[16];
  uint64_t vmaddr, vmsize, fileoff, filesize;
  uint32_t maxprot, initprot, nsects, flags;
} Segment64;
typedef struct {
  char sectname[16], segname[16];
  uint64_t addr, size;
  uint32_t offset, align, reloff, nreloc, flags, r1, r2, r3;
} Section64;
typedef struct { uint32_t cmd, cmdsize; uint64_t entryoff, stacksize; } EntryPointCmd;
typedef struct { uint32_t cmd, cmdsize, dataoff, datasize; } LinkeditDataCmd;
typedef struct {
  uint32_t fixups_version, starts_offset, imports_offset, symbols_offset;
  uint32_t imports_count, imports_format, symbols_format;
} ChainedFixupsHeader;
typedef struct {
  uint32_t size;
  uint16_t page_size, pointer_format;
  uint64_t segment_offset;
  uint32_t max_valid_pointer;
  uint16_t page_count;
  uint16_t page_start[1];
} ChainedStartsInSeg;

typedef struct {
  uint32_t flags, instanceStart, instanceSize, reserved;
  void *ivarLayout;
  const char *name;
  void *baseMethods;
  void *baseProtocols;
  void *ivars;
  void *weakIvarLayout;
  void *baseProperties;
} AppleClassRO;
typedef struct { uint32_t entsizeAndFlags, count; } AppleMethodList;
typedef struct { int32_t nameOffset, typesOffset, impOffset; } AppleRelMethod;
typedef struct { uint32_t entsize, count; } AppleIvarList;
typedef struct { uint32_t *offset; const char *name, *type; uint32_t alignment, size; } AppleIvar;

static void register_macho_objc_classes(uint8_t *base, uint64_t text_vm, Section64 *classlist) {
  if (!classlist || classlist->size == 0) return;
  uint64_t *ptrs = (uint64_t *)(base + (classlist->addr - text_vm));
  size_t count = classlist->size / 8;

  for (size_t i = 0; i < count; i++) {
    ApksimClass *raw = (ApksimClass *)(uintptr_t)ptrs[i];
    if (!raw) continue;
    AppleClassRO *ro = (AppleClassRO *)((uintptr_t)raw->data & ~7ULL);
    if (!ro || !ro->name) continue;

    ApksimClass *super_cls = raw->superclass;
    if (super_cls && !ptr_is_class(super_cls) && super_cls->vtable && ptr_is_class(super_cls->vtable)) {
      super_cls = (ApksimClass *)super_cls->vtable;
    }
    size_t delta = 0;
    if (super_cls && super_cls->instance_size > ro->instanceStart) {
      delta = super_cls->instance_size - ro->instanceStart;
    }
    if (ro->ivars && delta > 0) {
      AppleIvarList *il = (AppleIvarList *)ro->ivars;
      uint8_t *ip = (uint8_t *)(il + 1);
      for (uint32_t k = 0; k < il->count; k++) {
        AppleIvar *iv = (AppleIvar *)(ip + k * il->entsize);
        if (iv->offset) *iv->offset += (uint32_t)delta;
      }
    }

    ApksimClass *cls = make_host_class(ro->name, super_cls, ro->instanceSize + delta);
    if (ro->baseMethods) {
      AppleMethodList *ml = (AppleMethodList *)ro->baseMethods;
      bool is_rel = (ml->entsizeAndFlags & 0x80000000u) != 0;
      bool is_direct = (ml->entsizeAndFlags & 0x40000000u) != 0;
      uint32_t entsize = ml->entsizeAndFlags & 0x0000ffffu;
      uint8_t *mp = (uint8_t *)(ml + 1);
      for (uint32_t m = 0; m < ml->count; m++) {
        if (is_rel) {
          AppleRelMethod *rm = (AppleRelMethod *)(mp + m * entsize);
          uint8_t *name_target = (uint8_t *)&rm->nameOffset + rm->nameOffset;
          const char *sel = is_direct ? (const char *)name_target : *(const char **)name_target;
          void *imp = (void *)((uint8_t *)&rm->impOffset + rm->impOffset);
          if (sel && imp) class_add_imp(cls, sel, imp);
        }
      }
    }
    fprintf(stderr, "[ios-linux] registered Mach-O ObjC class '%s' (super=%s, %zu methods, instSize=%zu, ivarDelta=+%zu)\n",
            cls->name, super_cls ? super_cls->name : "none", cls->method_count, cls->instance_size, delta);

    ptrs[i] = (uint64_t)(uintptr_t)cls;
    raw->vtable = cls;
  }
}

static void patch_classrefs(uint8_t *base, uint64_t text_vm, Section64 *sec, Section64 *classlist) {
  if (!sec || !classlist || sec->size == 0) return;
  uint64_t *refs = (uint64_t *)(base + (sec->addr - text_vm));
  size_t n = sec->size / 8;
  for (size_t i = 0; i < n; i++) {
    void *p = (void *)(uintptr_t)refs[i];
    if (!p || ptr_is_class(p)) continue;
    ApksimClass *raw = (ApksimClass *)p;
    if (raw->vtable && ptr_is_class(raw->vtable)) {
      refs[i] = (uint64_t)(uintptr_t)raw->vtable;
    }
  }
}

static bool load_and_run_macho(const char *macho_path) {
  FILE *f = fopen(macho_path, "rb");
  if (!f) { perror("fopen macho"); return false; }
  fseek(f, 0, SEEK_END);
  long fsize = ftell(f);
  fseek(f, 0, SEEK_SET);
  uint8_t *filebuf = (uint8_t *)malloc((size_t)fsize);
  if (!filebuf || fread(filebuf, 1, (size_t)fsize, f) != (size_t)fsize) {
    fclose(f); free(filebuf); return false;
  }
  fclose(f);

  MachHeader64 *mh = (MachHeader64 *)filebuf;
  if (mh->magic != MH_MAGIC_64) {
    fprintf(stderr, "[ios-linux] ERROR: not 64-bit Mach-O (magic=0x%x)\n", mh->magic);
    return false;
  }

  uint64_t text_vm = 0, max_vm = 0, entryoff = 0;
  LinkeditDataCmd fixups_cmd = {0};
  Segment64 segs[16];
  size_t seg_count = 0;
  Section64 sec_classlist = {0}, sec_classrefs = {0}, sec_superrefs = {0};

  uint8_t *lp = filebuf + sizeof(MachHeader64);
  for (uint32_t i = 0; i < mh->ncmds; i++) {
    LoadCmd *lc = (LoadCmd *)lp;
    if (lc->cmd == LC_SEGMENT_64) {
      Segment64 *seg = (Segment64 *)lp;
      if (strcmp(seg->segname, "__PAGEZERO") != 0 && strcmp(seg->segname, "__LINKEDIT") != 0) {
        if (strcmp(seg->segname, "__TEXT") == 0) text_vm = seg->vmaddr;
        if (seg->vmaddr + seg->vmsize > max_vm) max_vm = seg->vmaddr + seg->vmsize;
        if (seg_count < 16) segs[seg_count++] = *seg;
        Section64 *s = (Section64 *)(seg + 1);
        for (uint32_t j = 0; j < seg->nsects; j++) {
          if (strncmp(s[j].sectname, "__objc_classlist", 16) == 0) sec_classlist = s[j];
          else if (strncmp(s[j].sectname, "__objc_classrefs", 16) == 0) sec_classrefs = s[j];
          else if (strncmp(s[j].sectname, "__objc_superrefs", 16) == 0) sec_superrefs = s[j];
        }
      }
    } else if (lc->cmd == LC_MAIN) {
      entryoff = ((EntryPointCmd *)lp)->entryoff;
    } else if (lc->cmd == LC_DYLD_CHAINED_FIXUPS) {
      fixups_cmd = *(LinkeditDataCmd *)lp;
    }
    lp += lc->cmdsize;
  }

  size_t total_vm = (size_t)(max_vm - text_vm);
  uint8_t *base = (uint8_t *)mmap(NULL, total_vm, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  if (base == MAP_FAILED) { perror("mmap"); return false; }

  for (size_t i = 0; i < seg_count; i++) {
    if (segs[i].filesize > 0) {
      memcpy(base + (segs[i].vmaddr - text_vm), filebuf + segs[i].fileoff, (size_t)segs[i].filesize);
    }
  }

  if (fixups_cmd.datasize > 0) {
    uint8_t *fx = filebuf + fixups_cmd.dataoff;
    ChainedFixupsHeader *hdr = (ChainedFixupsHeader *)fx;
    uint32_t *imports = (uint32_t *)(fx + hdr->imports_offset);
    const char *symtab = (const char *)(fx + hdr->symbols_offset);

    void **resolved = (void **)calloc(hdr->imports_count, sizeof(void *));
    for (uint32_t i = 0; i < hdr->imports_count; i++) {
      uint32_t name_off = imports[i] >> 9;
      resolved[i] = resolve_symbol(symtab + name_off);
    }

    uint32_t *starts_img = (uint32_t *)(fx + hdr->starts_offset);
    uint32_t nsegs = starts_img[0];
    int binds = 0, rebases = 0;
    for (uint32_t s = 0; s < nsegs; s++) {
      uint32_t seg_off = starts_img[1 + s];
      if (seg_off == 0) continue;
      ChainedStartsInSeg *ss = (ChainedStartsInSeg *)(fx + hdr->starts_offset + seg_off);
      for (uint16_t p = 0; p < ss->page_count; p++) {
        uint16_t start = ss->page_start[p];
        if (start == 0xFFFFu) continue;
        uint8_t *cur = base + ss->segment_offset + (size_t)p * ss->page_size + start;
        for (;;) {
          uint64_t val = *(uint64_t *)cur;
          uint64_t is_bind = (val >> 63) & 1ULL;
          uint64_t next = (val >> 51) & 0xFFFULL;
          if (is_bind) {
            uint32_t ord = (uint32_t)(val & 0xFFFFFFULL);
            int8_t addend = (int8_t)((val >> 24) & 0xFFULL);
            void *addr = (ord < hdr->imports_count) ? resolved[ord] : NULL;
            *(uint64_t *)cur = (uint64_t)((uintptr_t)addr + (intptr_t)addend);
            binds++;
          } else {
            uint64_t target = val & 0xFFFFFFFFFULL;
            if (ss->pointer_format == 6) {
              *(uint64_t *)cur = (uint64_t)(uintptr_t)(base + target);
            } else {
              *(uint64_t *)cur = (uint64_t)(uintptr_t)(base + (target - text_vm));
            }
            rebases++;
          }
          if (next == 0) break;
          cur += next * 4;
        }
      }
    }
    free(resolved);
    fprintf(stderr, "[ios-linux] applied LC_DYLD_CHAINED_FIXUPS: %d binds, %d rebases\n", binds, rebases);
  }

  register_macho_objc_classes(base, text_vm, &sec_classlist);
  patch_classrefs(base, text_vm, &sec_classrefs, &sec_classlist);
  patch_classrefs(base, text_vm, &sec_superrefs, &sec_classlist);

  for (size_t i = 0; i < seg_count; i++) {
    if (strcmp(segs[i].segname, "__TEXT") == 0) {
      uint8_t *taddr = base + (segs[i].vmaddr - text_vm);
      __builtin___clear_cache((char *)taddr, (char *)(taddr + segs[i].vmsize));
      if (mprotect(taddr, (size_t)segs[i].vmsize, PROT_READ | PROT_EXEC) != 0) {
        perror("mprotect RX");
        return false;
      }
    }
  }

  typedef int (*MainFn)(int, char **);
  MainFn entry = (MainFn)(base + entryoff);
  fprintf(stderr, "[ios-linux] jumping to real ARM64 Mach-O main() at %p (entryoff=0x%lx)...\n",
          (void *)entry, (unsigned long)entryoff);
  fflush(stderr);

  char *fake_argv[] = {g_exec_name, NULL};
  int rc = entry(1, fake_argv);
  free(filebuf);
  return rc == 0;
}

static bool extract_ipa_and_find_binary(const char *ipa_path, char *out_bin, size_t cap) {
  char tmpdir[] = "/tmp/apksim-ipa-XXXXXX";
  if (!mkdtemp(tmpdir)) return false;

  pid_t pid = fork();
  if (pid == 0) {
    int devnull = open("/dev/null", O_WRONLY);
    if (devnull >= 0) { dup2(devnull, 1); dup2(devnull, 2); close(devnull); }
    execlp("unzip", "unzip", "-oq", ipa_path, "-d", tmpdir, NULL);
    _exit(127);
  }
  int st = 0;
  waitpid(pid, &st, 0);
  if (!WIFEXITED(st) || WEXITSTATUS(st) != 0) return false;

  char cmd[1024];
  snprintf(cmd, sizeof(cmd),
           "python3 -c 'import glob,plistlib,os; "
           "pl=glob.glob(\"%s/Payload/*.app/Info.plist\")[0]; "
           "d=plistlib.load(open(pl,\"rb\")); "
           "app=os.path.dirname(pl); "
           "print(d[\"CFBundleExecutable\"]); print(d.get(\"CFBundleIdentifier\",\"unknown\")); print(os.path.join(app,d[\"CFBundleExecutable\"]))'",
           tmpdir);
  FILE *pf = popen(cmd, "r");
  if (!pf) return false;
  char line1[256] = {0}, line2[256] = {0}, line3[1024] = {0};
  bool ok = fgets(line1, sizeof(line1), pf) && fgets(line2, sizeof(line2), pf) && fgets(line3, sizeof(line3), pf);
  pclose(pf);
  if (!ok) return false;
  line1[strcspn(line1, "\r\n")] = 0;
  line2[strcspn(line2, "\r\n")] = 0;
  line3[strcspn(line3, "\r\n")] = 0;
  snprintf(g_exec_name, sizeof(g_exec_name), "%s", line1);
  snprintf(g_bundle_id, sizeof(g_bundle_id), "%s", line2);
  snprintf(out_bin, cap, "%s", line3);
  return access(out_bin, R_OK) == 0;
}

int main(int argc, char **argv) {
  const char *target = NULL;
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--control") == 0 && i + 1 < argc) {
      g_control_port = atoi(argv[++i]);
    } else if (strcmp(argv[i], "--data") == 0 && i + 1 < argc) {
      snprintf(g_data_dir, sizeof(g_data_dir), "%s", argv[++i]);
    } else if (argv[i][0] != '-') {
      target = argv[i];
    }
  }
  if (!target) {
    fprintf(stderr, "usage: apksim-ios-linux [--control PORT] [--data DIR] APP.ipa\n");
    return 2;
  }

  init_uikit_classes();

  char bin_path[1024] = {0};
  if (strstr(target, ".ipa") || strstr(target, ".zip")) {
    if (!extract_ipa_and_find_binary(target, bin_path, sizeof(bin_path))) {
      fprintf(stderr, "[ios-linux] ERROR: failed to unpack .ipa: %s\n", target);
      return 1;
    }
    fprintf(stderr, "[ios-linux] unpacked .ipa: bundleId=%s exec=%s\n", g_bundle_id, bin_path);
  } else {
    snprintf(bin_path, sizeof(bin_path), "%s", target);
  }

  return load_and_run_macho(bin_path) ? 0 : 1;
}
