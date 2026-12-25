// What shaders, files and texts that are wrong must not do: reach memory that is not theirs, run or grow without an end, or end the process.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "test.h"

static void ranges(void) {
  // Memory that lies in other memory, and two from the same start.
  static uint8_t all[1000];
  apxg_memory_add(all, 1000);
  apxg_memory_add(all + 100, 50);
  check(apxg_reachable((uintptr_t)all + 200, 4) && apxg_reachable((uintptr_t)all + 100, 400), "behind a smaller piece in the middle of a larger one");
  apxg_memory_add(all, 10);
  check(apxg_reachable((uintptr_t)all + 5, 20), "two pieces from the same start, the smaller one last");
  apxg_memory_remove(all, 1000);
  check(!apxg_reachable((uintptr_t)all + 200, 4) && !apxg_reachable((uintptr_t)all + 5, 20) && apxg_reachable((uintptr_t)all + 5, 5) && apxg_reachable((uintptr_t)all + 100, 50), "the larger one is taken away, the others stay");
  check(!apxg_reachable((uintptr_t)all + 100, 51) && !apxg_reachable((uintptr_t)all + 100, SIZE_MAX), "beyond the end");
  apxg_memory_remove(all, 10);
  apxg_memory_remove(all + 100, 50);
  check(!apxg_reachable((uintptr_t)all, 1) && !apxg_reachable((uintptr_t)all + 100, 1), "all are gone");
  // The same from a program, whose machine remembers where it was allowed.
  MtLibrary *l = compile("kernel void copy(device float *a [[buffer(0)]], device float *b [[buffer(1)]], uint i [[thread_position_in_grid]]) { b[i] = a[i]; }");
  GxProgram *p = program(l, "copy");
  float *a = shared(400), *b = shared(400);
  for (int k = 0; k < 100; k++) a[k] = (float)k;
  apxg_memory_add(a + 10, 40);
  run_kernel(p, (void *[]){a, b}, 2, 100, 10);
  for (int k = 0; k < 100; k++) check(b[k] == (float)k, "copied over a piece in the middle: %d became %g", k, b[k]);
  apxg_memory_remove(a + 10, 40);
  unshared(a); unshared(b);
  apxg_forget(p); apxg_program_free(p);
  apxm_release(l);
}

void safe(void) {
  ranges();
}
