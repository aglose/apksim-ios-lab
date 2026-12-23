#ifndef APX_CXX_MATH_H
#define APX_CXX_MATH_H
#include_next <math.h>
// Functions in C++, from <cmath>.
#undef isnan
#undef isinf
#undef isfinite
#undef signbit
#define HUGE_VALL __builtin_huge_vall()
#define FP_NAN 1
#define FP_INFINITE 2
#define FP_ZERO 3
#define FP_NORMAL 4
#define FP_SUBNORMAL 5
#define FP_ILOGB0 (-2147483647 - 1)
#define FP_ILOGBNAN (-2147483647 - 1)
#define MATH_ERRNO 1
#define MATH_ERREXCEPT 2
#define math_errhandling 2
typedef float float_t;
typedef double double_t;
__BEGIN_DECLS
long double acosl(long double), asinl(long double), atanl(long double), cosl(long double), sinl(long double), tanl(long
    double), acoshl(long double), asinhl(long double), atanhl(long double), coshl(long double), sinhl(long double),
    tanhl(long double), expl(long double), exp2l(long double), expm1l(long double), logl(long double), log10l(long double),
    log2l(long double), log1pl(long double), logbl(long double), cbrtl(long double), fabsl(long double), sqrtl(long double),
    erfl(long double), erfcl(long double), lgammal(long double), tgammal(long double), ceill(long double), floorl(long
    double), nearbyintl(long double), rintl(long double), roundl(long double), truncl(long double);
long double atan2l(long double, long double), powl(long double, long double), hypotl(long double, long double),
    fmodl(long double, long double), remainderl(long double, long double), copysignl(long double, long double), fdiml(long
    double, long double), fmaxl(long double, long double), fminl(long double, long double), nextafterl(long double, long
    double);
long double fmal(long double, long double, long double), modfl(long double, long double *), frexpl(long double, int *),
    ldexpl(long double, int), scalbnl(long double, int);
long double scalblnl(long double, long), nexttowardl(long double, long double), remquol(long double, long double, int
    *), nanl(const char *);
double scalbln(double, long), nexttoward(double, long double), remquo(double, double, int *), nan(const char *);
float scalblnf(float, long), nexttowardf(float, long double), remquof(float, float, int *), nanf(const char *);
int ilogb(double), ilogbf(float), ilogbl(long double);
long lroundl(long double), lrintl(long double);
long long llroundl(long double), llrintl(long double);
__END_DECLS
#endif
