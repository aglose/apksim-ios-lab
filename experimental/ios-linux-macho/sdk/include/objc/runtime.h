#ifndef APX_OBJC_RUNTIME_H
#define APX_OBJC_RUNTIME_H
#include <objc/NSObjCRuntime.h>
#include <sys/types.h>
typedef struct objc_method *Method;
typedef struct objc_ivar *Ivar;
typedef struct objc_category *Category;
typedef struct objc_property *objc_property_t;
#ifdef __OBJC__
@class Protocol;
#else
typedef struct objc_object Protocol;
#endif
struct objc_method_description { SEL name; char *types; };
typedef struct { const char *name, *value; } objc_property_attribute_t;
typedef uintptr_t objc_AssociationPolicy;
enum { OBJC_ASSOCIATION_ASSIGN = 0, OBJC_ASSOCIATION_RETAIN_NONATOMIC = 1, OBJC_ASSOCIATION_COPY_NONATOMIC = 3, OBJC_ASSOCIATION_RETAIN = 01401, OBJC_ASSOCIATION_COPY = 01403 };
__BEGIN_DECLS
Class objc_getClass(const char *), objc_lookUpClass(const char *), objc_getMetaClass(const char *), object_getClass(id), object_setClass(id, Class);
Class *objc_copyClassList(unsigned *);
int objc_getClassList(Class *, int);
const char *object_getClassName(id), *class_getName(Class), *sel_getName(SEL), *method_getTypeEncoding(Method), *ivar_getName(Ivar), *ivar_getTypeEncoding(Ivar), *property_getName(objc_property_t), *property_getAttributes(objc_property_t), *protocol_getName(Protocol *);
Class class_getSuperclass(Class);
BOOL class_isMetaClass(Class), class_respondsToSelector(Class, SEL), class_conformsToProtocol(Class, Protocol *), class_addMethod(Class, SEL, IMP, const char *), class_addProtocol(Class, Protocol *), class_addIvar(Class, const char *, size_t, uint8_t, const char *), sel_isEqual(SEL, SEL), protocol_isEqual(Protocol *, Protocol *), protocol_conformsToProtocol(Protocol *, Protocol *);
size_t class_getInstanceSize(Class);
Method class_getInstanceMethod(Class, SEL), class_getClassMethod(Class, SEL);
Method *class_copyMethodList(Class, unsigned *);
IMP class_getMethodImplementation(Class, SEL), class_replaceMethod(Class, SEL, IMP, const char *), method_getImplementation(Method), method_setImplementation(Method, IMP);
SEL method_getName(Method), sel_registerName(const char *), sel_getUid(const char *);
unsigned method_getNumberOfArguments(Method);
char *method_copyReturnType(Method), *method_copyArgumentType(Method, unsigned), *property_copyAttributeValue(objc_property_t, const char *);
void method_exchangeImplementations(Method, Method);
Ivar class_getInstanceVariable(Class, const char *), *class_copyIvarList(Class, unsigned *);
ptrdiff_t ivar_getOffset(Ivar);
id object_getIvar(id, Ivar);
void object_setIvar(id, Ivar, id);
objc_property_t class_getProperty(Class, const char *), *class_copyPropertyList(Class, unsigned *), *protocol_copyPropertyList(Protocol *, unsigned *);
Protocol *objc_getProtocol(const char *);
Protocol *__unsafe_unretained *class_copyProtocolList(Class, unsigned *);
struct objc_method_description protocol_getMethodDescription(Protocol *, SEL, BOOL required, BOOL instance), *protocol_copyMethodDescriptionList(Protocol *, BOOL, BOOL, unsigned *);
id class_createInstance(Class, size_t extra);
Class objc_allocateClassPair(Class super, const char *name, size_t extra);
void objc_registerClassPair(Class), objc_disposeClassPair(Class);
void objc_setAssociatedObject(id, const void *key, id value, objc_AssociationPolicy);
id objc_getAssociatedObject(id, const void *key);
void objc_removeAssociatedObjects(id);
IMP imp_implementationWithBlock(id);
id imp_getBlock(IMP);
BOOL imp_removeBlock(IMP);
int objc_sync_enter(id _Nonnull obj), objc_sync_exit(id _Nonnull obj);
void objc_enumerationMutation(id);
void objc_setEnumerationMutationHandler(void (*)(id));
void *objc_autoreleasePoolPush(void);
void objc_autoreleasePoolPop(void *);
// The rest of Apple's list.
BOOL object_isClass(id), class_addProperty(Class, const char *name, const objc_property_attribute_t *, unsigned count), sel_isMapped(SEL);
void class_replaceProperty(Class, const char *name, const objc_property_attribute_t *, unsigned count);
objc_property_attribute_t *property_copyAttributeList(objc_property_t, unsigned *);
Ivar class_getClassVariable(Class, const char *);
const char *class_getImageName(Class), **objc_copyImageNames(unsigned *), **objc_copyClassNamesForImage(const char *image, unsigned *);
const uint8_t *class_getIvarLayout(Class), *class_getWeakIvarLayout(Class);
void class_setIvarLayout(Class, const uint8_t *), class_setWeakIvarLayout(Class, const uint8_t *), object_setIvarWithStrongDefault(id, Ivar, id);
int class_getVersion(Class);
void class_setVersion(Class, int);
Class class_setSuperclass(Class, Class), objc_duplicateClass(Class, const char *name, size_t extra), objc_getRequiredClass(const char *), objc_getFutureClass(const char *);
typedef BOOL (*objc_hook_getClass)(const char *name, Class *out);
void objc_setHook_getClass(objc_hook_getClass, objc_hook_getClass *old);
void objc_enumerateClasses(const void *image, const char *name_prefix, Protocol *conforming_to, Class subclassing, __attribute__((noescape)) void (^)(Class, BOOL *stop));
void method_getReturnType(Method, char *, size_t), method_getArgumentType(Method, unsigned, char *, size_t);
struct objc_method_description *method_getDescription(Method);
Protocol *__unsafe_unretained *objc_copyProtocolList(unsigned *), *__unsafe_unretained *protocol_copyProtocolList(Protocol *, unsigned *);
objc_property_t protocol_getProperty(Protocol *, const char *name, BOOL required, BOOL instance), *protocol_copyPropertyList2(Protocol *, unsigned *, BOOL required, BOOL instance);
Protocol *objc_allocateProtocol(const char *) __attribute__((ns_returns_retained));
void objc_registerProtocol(Protocol *), protocol_addMethodDescription(Protocol *, SEL, const char *types, BOOL required, BOOL instance), protocol_addProtocol(Protocol *, Protocol *), protocol_addProperty(Protocol *, const char *name, const objc_property_attribute_t *, unsigned count, BOOL required, BOOL instance);
#if !defined(__OBJC__) || !__has_feature(objc_arc)
id object_copy(id, size_t);
Ivar object_getInstanceVariable(id, const char *, void **), object_setInstanceVariable(id, const char *, void *);
void *object_getIndexedIvars(id);
#endif
__END_DECLS
#endif
