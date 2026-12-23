// Exceptions. Not implemented yet: a throw ends the process with the exception and a backtrace (objc.c). These are the
// symbols compiled code refers to for its landing pads.
#include "host.h"

static int objc_personality_v0(void) { apx_fail(134, "exception unwinding is not implemented"); }
static void unwind_resume(void) { apx_fail(134, "exception unwinding is not implemented"); }
static id objc_begin_catch(void *e) { (void)e; apx_fail(134, "exception unwinding is not implemented"); }
static void objc_end_catch(void) {}
static void *ehtype_vtable[8];
static struct { void *vtable; const char *name; ObjcClass *cls; } ehtype_id = {&ehtype_vtable[2], "id", NULL};

const ApxSym apx_syms_eh[] = {
    // SYMBOLS-BEGIN
    {"___objc_personality_v0", (void *)objc_personality_v0}, {"__Unwind_Resume", (void *)unwind_resume},
    X(objc_begin_catch) X(objc_end_catch) {"_objc_ehtype_vtable", ehtype_vtable}, {"_OBJC_EHTYPE_id", &ehtype_id},
    // SYMBOLS-END
    {NULL, NULL}};
