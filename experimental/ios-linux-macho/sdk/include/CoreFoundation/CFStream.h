#ifndef APX_COREFOUNDATION_CFSTREAM_H
#define APX_COREFOUNDATION_CFSTREAM_H
#include <CoreFoundation/CFString.h>
// The types only, which a subclass of NSInputStream needs to be scheduled by CFNetwork. The functions are not there.
typedef struct CF_BRIDGED_TYPE(NSInputStream) __CFReadStream *CFReadStreamRef;
typedef struct CF_BRIDGED_TYPE(NSOutputStream) __CFWriteStream *CFWriteStreamRef;
typedef struct {
  CFIndex version;
  void *info;
  void *(*retain)(void *info);
  void (*release)(void *info);
  CFStringRef (*copyDescription)(void *info);
} CFStreamClientContext;
typedef enum : CFIndex {
  kCFStreamStatusNotOpen, kCFStreamStatusOpening, kCFStreamStatusOpen, kCFStreamStatusReading, kCFStreamStatusWriting,
  kCFStreamStatusAtEnd, kCFStreamStatusClosed, kCFStreamStatusError
} CFStreamStatus;
typedef enum : CFOptionFlags {
  kCFStreamEventNone = 0, kCFStreamEventOpenCompleted = 1, kCFStreamEventHasBytesAvailable = 2,
  kCFStreamEventCanAcceptBytes = 4, kCFStreamEventErrorOccurred = 8, kCFStreamEventEndEncountered = 16
} CFStreamEventType;
typedef void (*CFReadStreamClientCallBack)(CFReadStreamRef stream, CFStreamEventType type, void *info);
typedef void (*CFWriteStreamClientCallBack)(CFWriteStreamRef stream, CFStreamEventType type, void *info);
#endif
