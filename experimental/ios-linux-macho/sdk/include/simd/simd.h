// Vectors, matrices and quaternions of floats and doubles: the types and the functions that scenes and AR math use most. Everything is inline.
#ifndef APX_SIMD_H
#define APX_SIMD_H
#include <math.h>
#include <stdbool.h>
#define APX_SIMD static inline __attribute__((__always_inline__, __overloadable__, __const__))
typedef __attribute__((__ext_vector_type__(2))) int vector_int2;
typedef __attribute__((__ext_vector_type__(3))) int vector_int3;
typedef __attribute__((__ext_vector_type__(4))) int vector_int4;
typedef __attribute__((__ext_vector_type__(2))) unsigned vector_uint2;
typedef __attribute__((__ext_vector_type__(3))) unsigned vector_uint3;
typedef __attribute__((__ext_vector_type__(4))) unsigned vector_uint4;
typedef __attribute__((__ext_vector_type__(2))) float vector_float2;
typedef __attribute__((__ext_vector_type__(3))) float vector_float3;
typedef __attribute__((__ext_vector_type__(4))) float vector_float4;
typedef __attribute__((__ext_vector_type__(2))) double vector_double2;
typedef __attribute__((__ext_vector_type__(3))) double vector_double3;
typedef __attribute__((__ext_vector_type__(4))) double vector_double4;
typedef vector_int2 simd_int2; typedef vector_int3 simd_int3; typedef vector_int4 simd_int4;
typedef vector_uint2 simd_uint2; typedef vector_uint3 simd_uint3; typedef vector_uint4 simd_uint4;
typedef vector_float2 simd_float2; typedef vector_float3 simd_float3; typedef vector_float4 simd_float4;
typedef vector_double2 simd_double2; typedef vector_double3 simd_double3; typedef vector_double4 simd_double4;
// Matrices are kept by columns.
typedef struct { simd_float2 columns[2]; } simd_float2x2;
typedef struct { simd_float3 columns[3]; } simd_float3x3;
typedef struct { simd_float4 columns[4]; } simd_float4x4;
typedef struct { simd_double3 columns[3]; } simd_double3x3;
typedef struct { simd_double4 columns[4]; } simd_double4x4;
typedef simd_float2x2 matrix_float2x2; typedef simd_float3x3 matrix_float3x3; typedef simd_float4x4 matrix_float4x4;
typedef simd_double3x3 matrix_double3x3; typedef simd_double4x4 matrix_double4x4;
typedef struct { simd_float4 vector; } simd_quatf;  // x, y and z are the imaginary part, w the real one
typedef struct { simd_double4 vector; } simd_quatd;

#define APX_SIMD_SCALAR(S, V2, V3, V4, Q, SQRT, SIN, COS, ACOS) \
  APX_SIMD S simd_reduce_add(V2 v) { return v.x + v.y; } \
  APX_SIMD S simd_reduce_add(V3 v) { return v.x + v.y + v.z; } \
  APX_SIMD S simd_reduce_add(V4 v) { return v.x + v.y + v.z + v.w; } \
  APX_SIMD S simd_dot(V2 a, V2 b) { return simd_reduce_add(a * b); } \
  APX_SIMD S simd_dot(V3 a, V3 b) { return simd_reduce_add(a * b); } \
  APX_SIMD S simd_dot(V4 a, V4 b) { return simd_reduce_add(a * b); } \
  APX_SIMD S simd_length_squared(V2 v) { return simd_dot(v, v); } \
  APX_SIMD S simd_length_squared(V3 v) { return simd_dot(v, v); } \
  APX_SIMD S simd_length_squared(V4 v) { return simd_dot(v, v); } \
  APX_SIMD S simd_length(V2 v) { return SQRT(simd_dot(v, v)); } \
  APX_SIMD S simd_length(V3 v) { return SQRT(simd_dot(v, v)); } \
  APX_SIMD S simd_length(V4 v) { return SQRT(simd_dot(v, v)); } \
  APX_SIMD S simd_distance(V2 a, V2 b) { return simd_length(a - b); } \
  APX_SIMD S simd_distance(V3 a, V3 b) { return simd_length(a - b); } \
  APX_SIMD S simd_distance(V4 a, V4 b) { return simd_length(a - b); } \
  APX_SIMD V2 simd_normalize(V2 v) { return v / simd_length(v); } \
  APX_SIMD V3 simd_normalize(V3 v) { return v / simd_length(v); } \
  APX_SIMD V4 simd_normalize(V4 v) { return v / simd_length(v); } \
  APX_SIMD V3 simd_cross(V3 a, V3 b) { return a.yzx * b.zxy - a.zxy * b.yzx; } \
  APX_SIMD V2 simd_mix(V2 a, V2 b, V2 t) { return a + (b - a) * t; } \
  APX_SIMD V3 simd_mix(V3 a, V3 b, V3 t) { return a + (b - a) * t; } \
  APX_SIMD V4 simd_mix(V4 a, V4 b, V4 t) { return a + (b - a) * t; } \
  APX_SIMD V3 simd_reflect(V3 x, V3 n) { return x - 2 * simd_dot(x, n) * n; } \
  APX_SIMD Q simd_quaternion(S ix, S iy, S iz, S r) { return (Q){{ix, iy, iz, r}}; } \
  APX_SIMD Q simd_quaternion(V4 v) { return (Q){v}; } \
  APX_SIMD Q simd_quaternion(S angle, V3 axis) { \
    S s = SIN(angle / 2); \
    return (Q){{axis.x * s, axis.y * s, axis.z * s, COS(angle / 2)}}; \
  } \
  APX_SIMD Q simd_quaternion(V3 from, V3 to) { /* the shortest turn between two unit vectors */ \
    V3 half = from + to; \
    if (simd_length_squared(half) < (S)1e-10) { /* half a turn, about any axis at right angles */ \
      V3 a = from.x * from.x < (S)0.5 ? (V3){1, 0, 0} : (V3){0, 1, 0}; \
      a = simd_normalize(simd_cross(from, a)); \
      return (Q){{a.x, a.y, a.z, 0}}; \
    } \
    half = simd_normalize(half); \
    V3 c = simd_cross(from, half); \
    return (Q){{c.x, c.y, c.z, simd_dot(from, half)}}; \
  } \
  APX_SIMD S simd_real(Q q) { return q.vector.w; } \
  APX_SIMD V3 simd_imag(Q q) { return q.vector.xyz; } \
  APX_SIMD S simd_length(Q q) { return simd_length(q.vector); } \
  APX_SIMD S simd_dot(Q a, Q b) { return simd_dot(a.vector, b.vector); } \
  APX_SIMD Q simd_normalize(Q q) { return (Q){simd_normalize(q.vector)}; } \
  APX_SIMD Q simd_conjugate(Q q) { return (Q){{-q.vector.x, -q.vector.y, -q.vector.z, q.vector.w}}; } \
  APX_SIMD Q simd_inverse(Q q) { return (Q){simd_conjugate(q).vector / simd_length_squared(q.vector)}; } \
  APX_SIMD S simd_angle(Q q) { S w = q.vector.w; return 2 * ACOS(w > 1 ? 1 : w < -1 ? -1 : w); } \
  APX_SIMD V3 simd_axis(Q q) { return simd_normalize(q.vector.xyz); } \
  APX_SIMD Q simd_mul(Q a, Q b) { \
    V3 u = a.vector.xyz, v = b.vector.xyz, i = a.vector.w * v + b.vector.w * u + simd_cross(u, v); \
    return (Q){{i.x, i.y, i.z, a.vector.w * b.vector.w - simd_dot(u, v)}}; \
  } \
  APX_SIMD V3 simd_act(Q q, V3 v) { \
    V3 u = q.vector.xyz, t = 2 * simd_cross(u, v); \
    return v + q.vector.w * t + simd_cross(u, t); \
  } \
  APX_SIMD Q simd_slerp(Q a, Q b, S t) { \
    S d = simd_dot(a.vector, b.vector); \
    V4 to = d < 0 ? -b.vector : b.vector; \
    d = d < 0 ? -d : d; \
    if (d > (S)0.9995) return (Q){simd_normalize(a.vector + (to - a.vector) * t)}; \
    S angle = ACOS(d), s = SIN(angle); \
    return (Q){a.vector * (SIN((1 - t) * angle) / s) + to * (SIN(t * angle) / s)}; \
  }
APX_SIMD_SCALAR(float, simd_float2, simd_float3, simd_float4, simd_quatf, sqrtf, sinf, cosf, acosf)
APX_SIMD_SCALAR(double, simd_double2, simd_double3, simd_double4, simd_quatd, sqrt, sin, cos, acos)

#define APX_SIMD_MATRIX(S, V3, V4, M3, M4, Q, SQRT) \
  APX_SIMD M3 simd_matrix(V3 a, V3 b, V3 c) { return (M3){{a, b, c}}; } \
  APX_SIMD M4 simd_matrix(V4 a, V4 b, V4 c, V4 d) { return (M4){{a, b, c, d}}; } \
  APX_SIMD M3 simd_matrix_from_rows(V3 a, V3 b, V3 c) { return (M3){{{a.x, b.x, c.x}, {a.y, b.y, c.y}, {a.z, b.z, c.z}}}; } \
  APX_SIMD M4 simd_matrix_from_rows(V4 a, V4 b, V4 c, V4 d) { \
    return (M4){{{a.x, b.x, c.x, d.x}, {a.y, b.y, c.y, d.y}, {a.z, b.z, c.z, d.z}, {a.w, b.w, c.w, d.w}}}; \
  } \
  APX_SIMD M3 simd_transpose(M3 m) { return simd_matrix_from_rows(m.columns[0], m.columns[1], m.columns[2]); } \
  APX_SIMD M4 simd_transpose(M4 m) { return simd_matrix_from_rows(m.columns[0], m.columns[1], m.columns[2], m.columns[3]); } \
  APX_SIMD V3 simd_mul(M3 m, V3 v) { return m.columns[0] * v.x + m.columns[1] * v.y + m.columns[2] * v.z; } \
  APX_SIMD V4 simd_mul(M4 m, V4 v) { return m.columns[0] * v.x + m.columns[1] * v.y + m.columns[2] * v.z + m.columns[3] * v.w; } \
  APX_SIMD V3 simd_mul(V3 v, M3 m) { return (V3){simd_dot(v, m.columns[0]), simd_dot(v, m.columns[1]), simd_dot(v, m.columns[2])}; } \
  APX_SIMD V4 simd_mul(V4 v, M4 m) { return (V4){simd_dot(v, m.columns[0]), simd_dot(v, m.columns[1]), simd_dot(v, m.columns[2]), simd_dot(v, m.columns[3])}; } \
  APX_SIMD M3 simd_mul(M3 a, M3 b) { return (M3){{simd_mul(a, b.columns[0]), simd_mul(a, b.columns[1]), simd_mul(a, b.columns[2])}}; } \
  APX_SIMD M4 simd_mul(M4 a, M4 b) { return (M4){{simd_mul(a, b.columns[0]), simd_mul(a, b.columns[1]), simd_mul(a, b.columns[2]), simd_mul(a, b.columns[3])}}; } \
  APX_SIMD M3 simd_mul(S s, M3 m) { return (M3){{m.columns[0] * s, m.columns[1] * s, m.columns[2] * s}}; } \
  APX_SIMD M4 simd_mul(S s, M4 m) { return (M4){{m.columns[0] * s, m.columns[1] * s, m.columns[2] * s, m.columns[3] * s}}; } \
  APX_SIMD S simd_determinant(M3 m) { return simd_dot(m.columns[0], simd_cross(m.columns[1], m.columns[2])); } \
  APX_SIMD M3 simd_inverse(M3 m) { \
    V3 a = simd_cross(m.columns[1], m.columns[2]), b = simd_cross(m.columns[2], m.columns[0]), c = simd_cross(m.columns[0], m.columns[1]); \
    return simd_mul(1 / simd_dot(m.columns[0], a), simd_matrix_from_rows(a, b, c)); \
  } \
  /* the parts above and below the diagonal of 2x2 blocks: six determinants of each pair of rows */ \
  static inline __attribute__((__always_inline__, __overloadable__)) S apx_simd_minors(M4 a, S *s, S *c) { \
    V4 p = a.columns[0], q = a.columns[1], u = a.columns[2], v = a.columns[3]; \
    s[0] = p.x * q.y - q.x * p.y; s[1] = p.x * q.z - q.x * p.z; s[2] = p.x * q.w - q.x * p.w; \
    s[3] = p.y * q.z - q.y * p.z; s[4] = p.y * q.w - q.y * p.w; s[5] = p.z * q.w - q.z * p.w; \
    c[5] = u.z * v.w - v.z * u.w; c[4] = u.y * v.w - v.y * u.w; c[3] = u.y * v.z - v.y * u.z; \
    c[2] = u.x * v.w - v.x * u.w; c[1] = u.x * v.z - v.x * u.z; c[0] = u.x * v.y - v.x * u.y; \
    return s[0] * c[5] - s[1] * c[4] + s[2] * c[3] + s[3] * c[2] - s[4] * c[1] + s[5] * c[0]; \
  } \
  APX_SIMD S simd_determinant(M4 m) { S s[6], c[6]; return apx_simd_minors(m, s, c); } \
  APX_SIMD M4 simd_inverse(M4 m) { \
    S s[6], c[6], d = 1 / apx_simd_minors(m, s, c); \
    V4 p = m.columns[0], q = m.columns[1], u = m.columns[2], v = m.columns[3]; \
    return (M4){{ \
      (V4){q.y * c[5] - q.z * c[4] + q.w * c[3], -p.y * c[5] + p.z * c[4] - p.w * c[3], v.y * s[5] - v.z * s[4] + v.w * s[3], -u.y * s[5] + u.z * s[4] - u.w * s[3]} * d, \
      (V4){-q.x * c[5] + q.z * c[2] - q.w * c[1], p.x * c[5] - p.z * c[2] + p.w * c[1], -v.x * s[5] + v.z * s[2] - v.w * s[1], u.x * s[5] - u.z * s[2] + u.w * s[1]} * d, \
      (V4){q.x * c[4] - q.y * c[2] + q.w * c[0], -p.x * c[4] + p.y * c[2] - p.w * c[0], v.x * s[4] - v.y * s[2] + v.w * s[0], -u.x * s[4] + u.y * s[2] - u.w * s[0]} * d, \
      (V4){-q.x * c[3] + q.y * c[1] - q.z * c[0], p.x * c[3] - p.y * c[1] + p.z * c[0], -v.x * s[3] + v.y * s[1] - v.z * s[0], u.x * s[3] - u.y * s[1] + u.z * s[0]} * d}}; \
  } \
  APX_SIMD M3 simd_matrix3x3(Q quaternion) { \
    V4 q = quaternion.vector; \
    return (M3){{{1 - 2 * (q.y * q.y + q.z * q.z), 2 * (q.x * q.y + q.z * q.w), 2 * (q.x * q.z - q.y * q.w)}, \
                 {2 * (q.x * q.y - q.z * q.w), 1 - 2 * (q.x * q.x + q.z * q.z), 2 * (q.y * q.z + q.x * q.w)}, \
                 {2 * (q.x * q.z + q.y * q.w), 2 * (q.y * q.z - q.x * q.w), 1 - 2 * (q.x * q.x + q.y * q.y)}}}; \
  } \
  APX_SIMD M4 simd_matrix4x4(Q q) { \
    M3 m = simd_matrix3x3(q); \
    return (M4){{{m.columns[0].x, m.columns[0].y, m.columns[0].z, 0}, {m.columns[1].x, m.columns[1].y, m.columns[1].z, 0}, \
                 {m.columns[2].x, m.columns[2].y, m.columns[2].z, 0}, {0, 0, 0, 1}}}; \
  } \
  APX_SIMD Q simd_quaternion(M3 m) { /* of a matrix that only rotates; from the largest of the four parts, so that nothing small divides */ \
    V3 a = m.columns[0], b = m.columns[1], c = m.columns[2]; \
    S t = a.x + b.y + c.z; \
    V4 q; \
    if (t > 0) q = (V4){b.z - c.y, c.x - a.z, a.y - b.x, 1 + t}; \
    else if (a.x >= b.y && a.x >= c.z) q = (V4){1 + a.x - b.y - c.z, a.y + b.x, a.z + c.x, b.z - c.y}; \
    else if (b.y >= c.z) q = (V4){a.y + b.x, 1 - a.x + b.y - c.z, b.z + c.y, c.x - a.z}; \
    else q = (V4){a.z + c.x, b.z + c.y, 1 - a.x - b.y + c.z, a.y - b.x}; \
    return (Q){simd_normalize(q)}; \
  } \
  APX_SIMD Q simd_quaternion(M4 m) { return simd_quaternion((M3){{m.columns[0].xyz, m.columns[1].xyz, m.columns[2].xyz}}); }
APX_SIMD_MATRIX(float, simd_float3, simd_float4, simd_float3x3, simd_float4x4, simd_quatf, sqrtf)
APX_SIMD_MATRIX(double, simd_double3, simd_double4, simd_double3x3, simd_double4x4, simd_quatd, sqrt)

APX_SIMD simd_float2 simd_make_float2(float x, float y) { return (simd_float2){x, y}; }
APX_SIMD simd_float3 simd_make_float3(float x, float y, float z) { return (simd_float3){x, y, z}; }
APX_SIMD simd_float3 simd_make_float3(simd_float2 v, float z) { return (simd_float3){v.x, v.y, z}; }
APX_SIMD simd_float3 simd_make_float3(simd_float4 v) { return v.xyz; }
APX_SIMD simd_float4 simd_make_float4(float x, float y, float z, float w) { return (simd_float4){x, y, z, w}; }
APX_SIMD simd_float4 simd_make_float4(simd_float3 v, float w) { return (simd_float4){v.x, v.y, v.z, w}; }
APX_SIMD simd_float4 simd_make_float4(simd_float3 v) { return (simd_float4){v.x, v.y, v.z, 0}; }
APX_SIMD simd_double3 simd_make_double3(double x, double y, double z) { return (simd_double3){x, y, z}; }
APX_SIMD simd_double4 simd_make_double4(double x, double y, double z, double w) { return (simd_double4){x, y, z, w}; }
APX_SIMD bool simd_equal(simd_float2 a, simd_float2 b) { return a.x == b.x && a.y == b.y; }
APX_SIMD bool simd_equal(simd_float3 a, simd_float3 b) { return a.x == b.x && a.y == b.y && a.z == b.z; }
APX_SIMD bool simd_equal(simd_float4 a, simd_float4 b) { return a.x == b.x && a.y == b.y && a.z == b.z && a.w == b.w; }
APX_SIMD bool simd_equal(simd_float3x3 a, simd_float3x3 b) {
  return simd_equal(a.columns[0], b.columns[0]) && simd_equal(a.columns[1], b.columns[1]) && simd_equal(a.columns[2], b.columns[2]);
}
APX_SIMD bool simd_equal(simd_float4x4 a, simd_float4x4 b) {
  return simd_equal(a.columns[0], b.columns[0]) && simd_equal(a.columns[1], b.columns[1]) && simd_equal(a.columns[2], b.columns[2]) && simd_equal(a.columns[3], b.columns[3]);
}
#define matrix_multiply simd_mul
#define matrix_invert simd_inverse
#define matrix_transpose simd_transpose
#define matrix_determinant simd_determinant
#define vector_length simd_length
#define vector_normalize simd_normalize
#define vector_dot simd_dot
#define vector_cross simd_cross
#define vector_distance simd_distance
#define APX_SIMD_EACH(V) \
  APX_SIMD V simd_min(V a, V b) { return __builtin_elementwise_min(a, b); } \
  APX_SIMD V simd_max(V a, V b) { return __builtin_elementwise_max(a, b); } \
  APX_SIMD V simd_abs(V a) { return __builtin_elementwise_abs(a); } \
  APX_SIMD V simd_clamp(V a, V low, V high) { return simd_min(simd_max(a, low), high); }
APX_SIMD_EACH(simd_float2) APX_SIMD_EACH(simd_float3) APX_SIMD_EACH(simd_float4) APX_SIMD_EACH(simd_double2) APX_SIMD_EACH(simd_double3) APX_SIMD_EACH(simd_double4)
// What a comparison of two vectors gives: all ones where it holds.
#define APX_SIMD_ANSWER(T, N, V) \
  typedef T V __attribute__((ext_vector_type(N))); \
  APX_SIMD bool simd_any(V v) { for (int i = 0; i < N; i++) if (v[i] < 0) return true; return false; } \
  APX_SIMD bool simd_all(V v) { for (int i = 0; i < N; i++) if (v[i] >= 0) return false; return true; }
APX_SIMD_ANSWER(int, 2, simd_int2) APX_SIMD_ANSWER(int, 3, simd_int3) APX_SIMD_ANSWER(int, 4, simd_int4)
APX_SIMD_ANSWER(long, 2, simd_long2) APX_SIMD_ANSWER(long, 3, simd_long3) APX_SIMD_ANSWER(long, 4, simd_long4)
static const simd_float3x3 matrix_identity_float3x3 = {{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}};
static const simd_float4x4 matrix_identity_float4x4 = {{{1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}, {0, 0, 0, 1}}};
static const simd_double3x3 matrix_identity_double3x3 = {{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}};
static const simd_double4x4 matrix_identity_double4x4 = {{{1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}, {0, 0, 0, 1}}};
#endif
