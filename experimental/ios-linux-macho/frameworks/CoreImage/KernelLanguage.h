#pragma once
// The Core Image Kernel Language: expressions and statements of GLSL without matrices, structures and arrays. A program is read into a tree of
// checked nodes, which run once for each pixel.
#include <stdbool.h>
#include <stddef.h>
typedef float F4 __attribute__((ext_vector_type(4)));
typedef enum { K_VOID, K_FLOAT, K_VEC2, K_VEC3, K_VEC4, K_INT, K_BOOL, K_SAMPLER, K_COLOR, K_PIXEL } ApxKernelType;  // PIXEL: __sample
enum { APX_KERNEL_ARGUMENTS = 32 };
typedef struct {
  const char *name;
  ApxKernelType gives, takes[APX_KERNEL_ARGUMENTS];
  int count;
  bool tables[APX_KERNEL_ARGUMENTS];  // __table before a sampler
} ApxKernelInfo;
typedef struct {
  void *context;
  F4 (*sample)(void *context, int argument, float x, float y);
  F4 (*place)(void *context, int argument, float x, float y);  // from the working space to that of the sampler
  F4 (*extent)(void *context, int argument);
} ApxKernelWorld;
typedef struct ApxKernels ApxKernels;
// NULL and a message when the text is not a program.
ApxKernels *apx_kernels_read(const char *text, size_t length, char message[200]);
void apx_kernels_free(ApxKernels *k);
int apx_kernels_count(const ApxKernels *k);
const ApxKernelInfo *apx_kernels_info(const ApxKernels *k, int i);
// One number is in all four lanes of an argument. x, y: the middle of the pixel.
F4 apx_kernel_run(const ApxKernels *k, int i, const F4 *arguments, const ApxKernelWorld *world, float x, float y);
