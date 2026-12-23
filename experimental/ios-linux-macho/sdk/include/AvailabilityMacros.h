#ifndef APX_AVAILABILITYMACROS_H
#define APX_AVAILABILITYMACROS_H
#include <Availability.h>
#define DEPRECATED_ATTRIBUTE __attribute__((deprecated))
#define DEPRECATED_MSG_ATTRIBUTE(message) __attribute__((deprecated(message)))
#define UNAVAILABLE_ATTRIBUTE __attribute__((unavailable))
#define WEAK_IMPORT_ATTRIBUTE __attribute__((weak_import))
#endif
