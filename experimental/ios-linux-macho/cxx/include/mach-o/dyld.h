#ifndef APX_CXX_MACH_O_DYLD_H
#define APX_CXX_MACH_O_DYLD_H
#include <stdint.h>
#include <sys/cdefs.h>
struct mach_header { uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags; };
__BEGIN_DECLS
uint32_t _dyld_image_count(void);
const char *_dyld_get_image_name(uint32_t);
const struct mach_header *_dyld_get_image_header(uint32_t);
intptr_t _dyld_get_image_vmaddr_slide(uint32_t);
void _dyld_register_func_for_add_image(void (*)(const struct mach_header *, intptr_t));
void _dyld_register_func_for_remove_image(void (*)(const struct mach_header *, intptr_t));
__END_DECLS
#endif
