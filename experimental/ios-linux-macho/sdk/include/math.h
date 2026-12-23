#ifndef APX_MATH_H
#define APX_MATH_H
#include <sys/cdefs.h>
#define M_E 2.71828182845904523536
#define M_LN2 0.693147180559945309417
#define M_LN10 2.30258509299404568402
#define M_PI 3.14159265358979323846
#define M_PI_2 1.57079632679489661923
#define M_PI_4 0.785398163397448309616
#define M_1_PI 0.318309886183790671538
#define M_SQRT2 1.41421356237309504880
#define M_SQRT1_2 0.707106781186547524401
#define HUGE_VAL __builtin_huge_val()
#define HUGE_VALF __builtin_huge_valf()
#define INFINITY __builtin_inff()
#define NAN __builtin_nanf("")
#define isnan(x) __builtin_isnan(x)
#define isinf(x) __builtin_isinf(x)
#define isfinite(x) __builtin_isfinite(x)
#define signbit(x) __builtin_signbit(x)
__BEGIN_DECLS
double acos(double); float acosf(float);
double asin(double); float asinf(float);
double atan(double); float atanf(float);
double cos(double); float cosf(float);
double sin(double); float sinf(float);
double tan(double); float tanf(float);
double acosh(double); float acoshf(float);
double asinh(double); float asinhf(float);
double atanh(double); float atanhf(float);
double cosh(double); float coshf(float);
double sinh(double); float sinhf(float);
double tanh(double); float tanhf(float);
double exp(double); float expf(float);
double exp2(double); float exp2f(float);
double expm1(double); float expm1f(float);
double log(double); float logf(float);
double log10(double); float log10f(float);
double log2(double); float log2f(float);
double log1p(double); float log1pf(float);
double logb(double); float logbf(float);
double cbrt(double); float cbrtf(float);
double fabs(double); float fabsf(float);
double sqrt(double); float sqrtf(float);
double erf(double); float erff(float);
double erfc(double); float erfcf(float);
double lgamma(double); float lgammaf(float);
double tgamma(double); float tgammaf(float);
double ceil(double); float ceilf(float);
double floor(double); float floorf(float);
double nearbyint(double); float nearbyintf(float);
double rint(double); float rintf(float);
double round(double); float roundf(float);
double trunc(double); float truncf(float);
double atan2(double, double); float atan2f(float, float);
double pow(double, double); float powf(float, float);
double hypot(double, double); float hypotf(float, float);
double fmod(double, double); float fmodf(float, float);
double remainder(double, double); float remainderf(float, float);
double copysign(double, double); float copysignf(float, float);
double fdim(double, double); float fdimf(float, float);
double fmax(double, double); float fmaxf(float, float);
double fmin(double, double); float fminf(float, float);
double nextafter(double, double); float nextafterf(float, float);
double fma(double, double, double); float fmaf(float, float, float);
double modf(double, double *); float modff(float, float *);
double frexp(double, int *); float frexpf(float, int *);
double ldexp(double, int); float ldexpf(float, int);
double scalbn(double, int); float scalbnf(float, int);
long lround(double), lrint(double), lroundf(float), lrintf(float);
long long llround(double), llrint(double), llroundf(float), llrintf(float);
struct __double2 { double __sinval, __cosval; };
struct __double2 __sincos_stret(double), __sincospi_stret(double);
__END_DECLS
#endif
