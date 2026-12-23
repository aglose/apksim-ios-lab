#ifndef CGBASE_H
#define CGBASE_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
typedef double CGFloat;
#define CGFLOAT_TYPE double
#define CGFLOAT_IS_DOUBLE 1
#define CGFLOAT_MIN 2.2250738585072014e-308
#define CGFLOAT_MAX 1.7976931348623157e+308
#define CGFLOAT_EPSILON 2.2204460492503131e-16
#ifdef __cplusplus
#define CG_EXTERN extern "C"
#else
#define CG_EXTERN extern
#endif
#define CG_INLINE static inline
#endif
