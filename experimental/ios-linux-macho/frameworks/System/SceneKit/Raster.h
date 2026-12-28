// The software renderer of SceneKit: triangles, lines and points in 3D with lights, textures and shadows, drawn into memory.
// It knows nothing of nodes: SCNRender.m turns a scene into the lists below for every picture.
#ifndef APX_RASTER_H
#define APX_RASTER_H
#include <simd/simd.h>
#include <stddef.h>
#include <stdint.h>
typedef simd_float2 V2;
typedef simd_float3 V3;
typedef simd_float4 V4;
typedef simd_float4x4 M4;
typedef simd_float3x3 M3;

// A picture with its smaller copies: rows from the top, red, green, blue and alpha of one byte each, the color not multiplied by the alpha.
enum { APX_IMAGE_LEVELS = 15 };
typedef struct { int width, height, levels, opaque; uint8_t *level[APX_IMAGE_LEVELS]; } ApxImage;
int apx_image_make(ApxImage *image, int width, int height, uint8_t *rgba);  // takes over `rgba` (from malloc); 0 if there is no memory
void apx_image_free(ApxImage *image);

// What surrounds the scene: six pictures (+X, -X, +Y, -Y, +Z, -Z) or one of the whole sphere.
typedef struct { const ApxImage *face[6], *sphere; float intensity; V3 light[9]; } ApxSurroundings;  // `light`: its light by direction, for diffuse surfaces
void apx_surroundings_light(ApxSurroundings *s);

enum { APX_CLAMP, APX_REPEAT, APX_BORDER, APX_MIRROR };
enum { APX_NEAREST = 1, APX_LINEAR = 2 };
typedef struct {
  const ApxImage *image;  // NULL: `color`
  V4 color;               // linear, multiplied by its alpha
  V4 border;
  float intensity, u[3], v[3];  // the coordinates in the picture: u[0] * x + u[1] * y + u[2]
  uint8_t wrap_s, wrap_t, magnify, minify, mip, channel, raw, component;  // raw: numbers, not colors; component: 1 to 4 if only one is read
} ApxMap;

enum { APX_CONSTANT, APX_LAMBERT, APX_PHONG, APX_BLINN, APX_PHYSICAL, APX_SHADOW_ONLY };
enum { APX_ALPHA, APX_ADD, APX_SUBTRACT, APX_MULTIPLY, APX_SCREEN, APX_REPLACE, APX_MAX };
typedef struct {
  ApxMap diffuse, ambient, specular, emission, transparent, multiply, reflective, normal, metalness, roughness, occlusion, self, coat, coat_roughness;
  const ApxSurroundings *reflected;
  float shininess, fresnel, transparency;
  uint8_t model, blend, ambient_is_diffuse, has_reflective, has_normal, has_self, has_coat, rgb_zero, reads_depth, writes_depth, mask;
} ApxMaterial;

enum { APX_OMNI, APX_DIRECTIONAL, APX_SPOT, APX_AREA };
typedef struct {
  uint8_t type, casts;
  V3 color, position, direction, right, up;  // direction: where it shines
  float start, end, falloff, inner, outer;   // distances of the attenuation; cosines of half the cone's angles
  float width, height;                       // of an area
  const ApxMap *gobo;
  // the shadow: how near to the light the first surface is, for every place of a square map
  const float *map;
  int map_width, map_height, samples;
  M4 to_map;
  float bias, spread;
  V4 shadow;  // its color, not multiplied by the alpha
} ApxLight;

enum { APX_TRIANGLES, APX_LINES, APX_POINTS };
typedef struct {
  const V3 *position, *normal;
  const V2 *uv[2];
  const V4 *color;
  const uint32_t *index;
  uint32_t vertices, indices;
  uint8_t kind, faces, transparent, mirror;  // faces: 1 front, 2 back, 3 both; mirror: shows what `reflection` of the frame has
  float point_size, point_least, point_most, reflectivity, mirror_start, mirror_end;
  M4 model;
  const ApxMaterial *material;
  float opacity;
  uint64_t lights;  // a bit for each light that shines on it
} ApxItem;

typedef struct {
  int width, height, samples_x, samples_y;
  M4 view, projection;
  V3 eye;
  int perspective;
  const ApxItem *items;  // in the order to draw them
  uint32_t item_count;
  const ApxLight *lights;  // 64 at most
  uint32_t light_count;
  V3 ambient;
  const ApxSurroundings *surroundings;  // what lights physically based materials
  V4 background;                        // linear, multiplied by its alpha
  const ApxMap *background_map;         // stretched over the picture, or
  const ApxSurroundings *background_sphere;
  float fog_start, fog_end, fog_exponent;
  V3 fog;
  const float *reflection;  // a picture of the same shape, four numbers for each pixel
  int reflection_width, reflection_height;
  // after the drawing
  float exposure, white, contrast, saturation, vignette, vignette_power, bloom, bloom_threshold, bloom_radius;
  int develops;  // if any of these has an effect
} ApxFrame;
// One of the three: a picture of blue, green, red and alpha (multiplied, sRGB), one of four linear numbers, or only the distances. 0 if there is no memory.
int apx_raster(const ApxFrame *frame, uint8_t *bgra, size_t bytes_per_row, float *linear, float *depth);

float apx_linear(float srgb);
float apx_srgb(float linear);
#endif
