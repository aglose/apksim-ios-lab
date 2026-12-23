#ifndef APX_OS_SIGNPOST_H
#define APX_OS_SIGNPOST_H
#include <os/log.h>
typedef uint64_t os_signpost_id_t;
#define OS_SIGNPOST_ID_NULL 0ull
#define OS_SIGNPOST_ID_INVALID (~0ull)
#define OS_SIGNPOST_ID_EXCLUSIVE 0xEEEEB0B5B2B2EEEEull
// Nothing here records signposts.
#define os_signpost_interval_begin(log, id, name, ...) ((void)(log), (void)(id))
#define os_signpost_interval_end(log, id, name, ...) ((void)(log), (void)(id))
#define os_signpost_event_emit(log, id, name, ...) ((void)(log), (void)(id))
__BEGIN_DECLS
os_signpost_id_t os_signpost_id_generate(os_log_t), os_signpost_id_make_with_pointer(os_log_t, const void *);
bool os_signpost_enabled(os_log_t);
__END_DECLS
#endif
