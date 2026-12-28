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

// What shaders of an app see and change, laid out as the same structures are in Metal. Positions and directions are those of the camera there; colors are not multiplied by their alpha.
typedef struct {
  V3 view, position, normal, tangent, bitangent;
  V4 ambient; V2 ambientTexcoord;
  V4 diffuse; V2 diffuseTexcoord;  // the alpha has the opacity
  V4 specular; V2 specularTexcoord;
  V4 emission; V2 emissionTexcoord;
  V4 multiply; V2 multiplyTexcoord;
  V4 transparent; V2 transparentTexcoord;
  V4 reflective, selfIllumination;
  float shininess, fresnel, metalness, roughness, ambientOcclusion;
} ApxSurface;
typedef struct { V3 ambient, diffuse, specular; } ApxContribution;
typedef struct { V4 intensity; V3 direction; } ApxShaderLight;
typedef struct {
  ApxSurface *surface;
  ApxContribution *light;
  const ApxShaderLight *lights;  // light_count for each of count
  uint32_t light_count, count, *gone;
  V4 *color;  // multiplied by the alpha
  const struct ApxFrame *frame;
  const struct ApxItem *item;
} ApxBatch;
enum { APX_STAGE_SURFACE = 1, APX_STAGE_LIGHTING = 2, APX_STAGE_FRAGMENT = 4 };

enum { APX_TRIANGLES, APX_LINES, APX_POINTS };
typedef struct ApxItem {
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
  const ApxSurroundings *probes, *mirrored;  // the diffuse light that light probes give it, and what its surface mirrors, or NULL
  uint8_t probes_replace;                    // instead of the light of the surroundings, not besides it
  uint8_t stages;                            // at which `modify` is called, by several threads
  void (*modify)(void *context, int stage, ApxBatch *batch);
  void *modifies;
} ApxItem;

typedef struct ApxFrame {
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
  // A picture that is drawn in parts: a color and a distance for every sample, (width * samples_x) * (height * samples_y) of each, or NULL for buffers of its own.
  V4 *samples;
  float *depths;  // 1 / w with perspective, else -z of the clip space; -FLT_MAX: nothing is there
  int goes_on;    // they have a picture already; else they begin with the background
} ApxFrame;
// One of the three, or none if the samples are kept: a picture of blue, green, red and alpha (multiplied, sRGB), one of four linear numbers, or only the distances. 0 if there is no memory.
int apx_raster(const ApxFrame *frame, uint8_t *bgra, size_t bytes_per_row, float *linear, float *depth);

float apx_linear(float srgb);
float apx_srgb(float linear);
#endif
