#ifndef APX_OS_OBJECT_H
#define APX_OS_OBJECT_H
#include <objc/objc.h>
// Dispatch objects are Objective-C objects for Objective-C code, which ARC then counts.
#ifndef OS_OBJECT_USE_OBJC
#ifdef __OBJC__
#define OS_OBJECT_USE_OBJC 1
#else
#define OS_OBJECT_USE_OBJC 0
#endif
#endif
#ifndef OS_OBJECT_USE_OBJC_RETAIN_RELEASE
#if OS_OBJECT_USE_OBJC && __has_feature(objc_arc)
#define OS_OBJECT_USE_OBJC_RETAIN_RELEASE 1
#else
#define OS_OBJECT_USE_OBJC_RETAIN_RELEASE 0
#endif
#endif
#if OS_OBJECT_USE_OBJC
#define OS_OBJECT_DECL(name) @protocol OS_##name @end typedef NSObject<OS_##name> *name##_t
#endif
#endif
