#ifndef APX_MACH_VM_MAP_H
#define APX_MACH_VM_MAP_H
#include <mach/mach_types.h>
#include <mach/vm_region.h>
#include <sys/cdefs.h>
__BEGIN_DECLS
kern_return_t vm_region_64(vm_map_t, vm_address_t *, vm_size_t *, vm_region_flavor_t, vm_region_info_t, mach_msg_type_number_t *, mach_port_t *);
kern_return_t vm_allocate(vm_map_t, vm_address_t *, vm_size_t, int), vm_deallocate(vm_map_t, vm_address_t, vm_size_t), vm_protect(vm_map_t, vm_address_t, vm_size_t, boolean_t, vm_prot_t), vm_read_overwrite(vm_map_t, vm_address_t, vm_size_t, vm_address_t, vm_size_t *);
__END_DECLS
#endif
