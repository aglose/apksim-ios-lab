#ifndef APX_OS_LOG_H
#define APX_OS_LOG_H
#include <objc/objc.h>
#include <stdbool.h>
#include <stdint.h>
#include <sys/cdefs.h>
#ifdef __OBJC__
@protocol OS_os_log @end
typedef id<OS_os_log> os_log_t;
#define OS_LOG_DEFAULT ((__bridge os_log_t)(void *)&_os_log_default)
#else
typedef struct os_log_s *os_log_t;
#define OS_LOG_DEFAULT ((os_log_t)(void *)&_os_log_default)
#endif
typedef uint8_t os_log_type_t;
#define OS_LOG_TYPE_DEFAULT 0
#define OS_LOG_TYPE_INFO 1
#define OS_LOG_TYPE_DEBUG 2
#define OS_LOG_TYPE_ERROR 0x10
#define OS_LOG_TYPE_FAULT 0x11
#define OS_LOG_DISABLED ((os_log_t)0)
#define os_log_with_type(log, type, format, ...) \
  __extension__({ \
    os_log_t log_ = (log); \
    os_log_type_t type_ = (type); \
    if (os_log_type_enabled(log_, type_)) { \
      __attribute__((aligned(16))) uint8_t buf_[__builtin_os_log_format_buffer_size(format, ##__VA_ARGS__)]; \
      _os_log_impl(&__dso_handle, log_, type_, format, __builtin_os_log_format(buf_, format, ##__VA_ARGS__), (uint32_t)sizeof(buf_)); \
    } \
  })
#define os_log(log, ...) os_log_with_type(log, OS_LOG_TYPE_DEFAULT, __VA_ARGS__)
#define os_log_info(log, ...) os_log_with_type(log, OS_LOG_TYPE_INFO, __VA_ARGS__)
#define os_log_debug(log, ...) os_log_with_type(log, OS_LOG_TYPE_DEBUG, __VA_ARGS__)
#define os_log_error(log, ...) os_log_with_type(log, OS_LOG_TYPE_ERROR, __VA_ARGS__)
#define os_log_fault(log, ...) os_log_with_type(log, OS_LOG_TYPE_FAULT, __VA_ARGS__)
__BEGIN_DECLS
extern int __dso_handle;
extern struct { char apx_opaque[64]; } _os_log_default;
os_log_t os_log_create(const char *subsystem, const char *category) __attribute__((ns_returns_retained));
bool os_log_type_enabled(os_log_t, os_log_type_t);
void _os_log_impl(void *dso, os_log_t, os_log_type_t, const char *format, uint8_t *buf, uint32_t size);
__END_DECLS
#endif
