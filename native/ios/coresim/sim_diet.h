// CoreSimulator diet mode (--ios-profile diet|full):
// Boots out heavy non-essential launchd_sim background daemons (Spotlight, Siri,
// Apple Intelligence, Photos analysis, iCloud, Mail, Messages, Widgets, Health, etc.)
// to reduce headless simulator memory footprint by ~40-60%.
#ifndef APKSIM_SIM_DIET_H
#define APKSIM_SIM_DIET_H

#include "sim_pool.h"
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
  int matched;     // Number of diet-list daemons currently loaded in this runtime
  int trimmed;     // Number successfully booted out / removed
  int skipped;     // Number already stopped or refused (non-fatal)
} ApksimDietReport;

// Applies diet mode to the booted simulator in pool. Non-fatal and version-tolerant.
// Returns true if launchctl inspection succeeded (even if 0 daemons needed trimming).
bool sim_diet_apply(const ApksimSimPool *pool, ApksimDietReport *out_report);

#ifdef __cplusplus
}
#endif

#endif  // APKSIM_SIM_DIET_H
