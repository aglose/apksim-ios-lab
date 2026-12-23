#ifndef CGERROR_H
#define CGERROR_H
#include <stdint.h>
typedef enum CGError : int32_t { kCGErrorSuccess = 0, kCGErrorFailure = 1000, kCGErrorIllegalArgument = 1001 } CGError;
#endif
