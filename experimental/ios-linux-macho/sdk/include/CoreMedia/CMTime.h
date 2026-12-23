#ifndef APX_CMTIME_H
#define APX_CMTIME_H
#include <CoreFoundation/CoreFoundation.h>
#pragma pack(push, 4)
typedef int64_t CMTimeValue;
typedef int32_t CMTimeScale;
typedef int64_t CMTimeEpoch;
typedef uint32_t CMTimeFlags;
enum {
  kCMTimeFlags_Valid = 1UL << 0,
  kCMTimeFlags_HasBeenRounded = 1UL << 1,
  kCMTimeFlags_PositiveInfinity = 1UL << 2,
  kCMTimeFlags_NegativeInfinity = 1UL << 3,
  kCMTimeFlags_Indefinite = 1UL << 4,
  kCMTimeFlags_ImpliedValueFlagsMask =
      kCMTimeFlags_PositiveInfinity | kCMTimeFlags_NegativeInfinity | kCMTimeFlags_Indefinite,
};
typedef struct {
  CMTimeValue value;
  CMTimeScale timescale;
  CMTimeFlags flags;
  CMTimeEpoch epoch;
} CMTime;
typedef struct { CMTime start, duration; } CMTimeRange;
#pragma pack(pop)
enum { kCMTimeMaxTimescale = 0x7fffffffL };
typedef uint32_t CMTimeRoundingMethod;
enum {
  kCMTimeRoundingMethod_RoundHalfAwayFromZero = 1,
  kCMTimeRoundingMethod_RoundTowardZero = 2,
  kCMTimeRoundingMethod_RoundAwayFromZero = 3,
  kCMTimeRoundingMethod_QuickTime = 4,
  kCMTimeRoundingMethod_RoundTowardPositiveInfinity = 5,
  kCMTimeRoundingMethod_RoundTowardNegativeInfinity = 6,
  kCMTimeRoundingMethod_Default = kCMTimeRoundingMethod_RoundHalfAwayFromZero,
};
#define CMTIME_IS_VALID(t) ((Boolean)(((t).flags & kCMTimeFlags_Valid) != 0))
#define CMTIME_IS_INVALID(t) (!CMTIME_IS_VALID(t))
#define CMTIME_IS_POSITIVE_INFINITY(t) \
  ((Boolean)(CMTIME_IS_VALID(t) && ((t).flags & kCMTimeFlags_PositiveInfinity) != 0))
#define CMTIME_IS_NEGATIVE_INFINITY(t) \
  ((Boolean)(CMTIME_IS_VALID(t) && ((t).flags & kCMTimeFlags_NegativeInfinity) != 0))
#define CMTIME_IS_INDEFINITE(t) ((Boolean)(CMTIME_IS_VALID(t) && ((t).flags & kCMTimeFlags_Indefinite) != 0))
#define CMTIME_IS_NUMERIC(t) \
  ((Boolean)(((t).flags & (kCMTimeFlags_Valid | kCMTimeFlags_ImpliedValueFlagsMask)) == kCMTimeFlags_Valid))
#define CMTIME_HAS_BEEN_ROUNDED(t) ((Boolean)(CMTIME_IS_NUMERIC(t) && ((t).flags & kCMTimeFlags_HasBeenRounded) != 0))
#define CMTIME_COMPARE_INLINE(a, comparator, b) ((Boolean)(CMTimeCompare(a, b) comparator 0))
#define CMTIMERANGE_IS_VALID(r) \
  ((Boolean)(CMTIME_IS_VALID((r).start) && CMTIME_IS_VALID((r).duration) && (r).duration.epoch == 0 && \
             (r).duration.value >= 0))
#define CMTIMERANGE_IS_EMPTY(r) \
  ((Boolean)(CMTIMERANGE_IS_VALID(r) && CMTIME_COMPARE_INLINE((r).duration, ==, kCMTimeZero)))
CF_EXTERN_C_BEGIN
extern const CMTime kCMTimeInvalid, kCMTimeIndefinite, kCMTimePositiveInfinity, kCMTimeNegativeInfinity, kCMTimeZero;
extern const CMTimeRange kCMTimeRangeZero, kCMTimeRangeInvalid;
CMTime CMTimeMake(int64_t value, int32_t timescale);
CMTime CMTimeMakeWithEpoch(int64_t value, int32_t timescale, int64_t epoch);
CMTime CMTimeMakeWithSeconds(Float64 seconds, int32_t preferredTimescale);
Float64 CMTimeGetSeconds(CMTime time);
CMTime CMTimeConvertScale(CMTime time, int32_t newTimescale, CMTimeRoundingMethod method);
CMTime CMTimeAdd(CMTime a, CMTime b);
CMTime CMTimeSubtract(CMTime a, CMTime b);
CMTime CMTimeMultiply(CMTime time, int32_t multiplier);
CMTime CMTimeMultiplyByFloat64(CMTime time, Float64 multiplier);
CMTime CMTimeMultiplyByRatio(CMTime time, int32_t multiplier, int32_t divisor);
int32_t CMTimeCompare(CMTime a, CMTime b);
CMTime CMTimeMinimum(CMTime a, CMTime b);
CMTime CMTimeMaximum(CMTime a, CMTime b);
CMTime CMTimeAbsoluteValue(CMTime time);
CFStringRef CMTimeCopyDescription(CFAllocatorRef allocator, CMTime time);
void CMTimeShow(CMTime time);
CMTimeRange CMTimeRangeMake(CMTime start, CMTime duration);
CMTimeRange CMTimeRangeFromTimeToTime(CMTime start, CMTime end);
CMTime CMTimeRangeGetEnd(CMTimeRange range);
Boolean CMTimeRangeContainsTime(CMTimeRange range, CMTime time);
Boolean CMTimeRangeEqual(CMTimeRange a, CMTimeRange b);
CF_EXTERN_C_END
#endif
