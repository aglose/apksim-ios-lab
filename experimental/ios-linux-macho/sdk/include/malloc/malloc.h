#ifndef APX_MALLOC_MALLOC_H
#define APX_MALLOC_MALLOC_H
#include <sys/cdefs.h>
#include <sys/types.h>
#include <mach/mach_types.h>
typedef struct _malloc_zone_t malloc_zone_t;
typedef struct { unsigned blocks_in_use; size_t size_in_use, max_size_in_use, size_allocated; } malloc_statistics_t;
__BEGIN_DECLS
malloc_zone_t *malloc_default_zone(void), *malloc_create_zone(vm_size_t, unsigned), *malloc_zone_from_ptr(const void *);
void malloc_destroy_zone(malloc_zone_t *), malloc_zone_free(malloc_zone_t *, void *), malloc_set_zone_name(malloc_zone_t *, const char *), malloc_zone_statistics(malloc_zone_t *, malloc_statistics_t *);
void *malloc_zone_malloc(malloc_zone_t *, size_t), *malloc_zone_calloc(malloc_zone_t *, size_t, size_t), *malloc_zone_valloc(malloc_zone_t *, size_t), *malloc_zone_realloc(malloc_zone_t *, void *, size_t), *malloc_zone_memalign(malloc_zone_t *, size_t, size_t);
size_t malloc_size(const void *), malloc_good_size(size_t), malloc_zone_pressure_relief(malloc_zone_t *, size_t);
__END_DECLS
#endif
