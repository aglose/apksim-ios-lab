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
#endif
