// CoreSimulator diet mode (--ios-profile diet):
// Inspects loaded launchd_sim jobs via `simctl spawn <udid> launchctl list` and
// boots out heavy non-essential background daemons in parallel (non-fatal per daemon).
// Essential UI/app/network/accessibility/maps services (SpringBoard, backboardd,
// runningboardd, lsd, containermanagerd, securityd, nsurlsessiond, mDNSResponder,
// geod, accessibility) are deliberately preserved.
#import "sim_diet.h"
#import "ios_protocol.h"
#import "sim_limits.h"

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *const kDietDaemons[] = {
    // Spotlight, search indexing & proactive suggestions
    "com.apple.corespotlightd",
    "com.apple.spotlightknowledged",
    "com.apple.parsec-fbf",
    "com.apple.parsecd",
    "com.apple.suggestd",
    "com.apple.proactiveeventtrackerd",

    // Siri, voice & Apple Intelligence / on-device ML background
    "com.apple.assistantd",
    "com.apple.assistant_service",
    "com.apple.siriactionsd",
    "com.apple.siriknowledged",
    "com.apple.siriinferenced",
    "com.apple.SiriTTSTrainingAgent",
    "com.apple.intelligenceplatformd",
    "com.apple.intelligencecontextd",
    "com.apple.generativeexperiencesd",
    "com.apple.biomeagent",
    "com.apple.biomed",
    "com.apple.triald",
    "com.apple.duetexpertd",
    "com.apple.contextstored",
    "com.apple.coreduetd",

    // Photos, media library & analysis
    "com.apple.photolibraryd",
    "com.apple.photoanalysisd",
    "com.apple.assetsd",
    "com.apple.mediaanalysisd",
    "com.apple.cloudphotod",
    "com.apple.mlruntimed",

    // iCloud, CloudKit, App Store & account sync
    "com.apple.cloudd",
    "com.apple.bird",
    "com.apple.fileproviderd",
    "com.apple.ckdiscretionaryd",
    "com.apple.syncdefaultsd",
    "com.apple.amsaccountsd",
    "com.apple.itunesstored",
    "com.apple.appstored",
    "com.apple.akd",
    "com.apple.ProtectedCloudKeySyncing",

    // Mail, Messages, Contacts, Calendar, Reminders
    "com.apple.imagent",
    "com.apple.imtransferagent",
    "com.apple.identityservicesd",
    "com.apple.calaccessd",
    "com.apple.remindd",
    "com.apple.email.maild",
    "com.apple.dataaccess.dataaccessd",
    "com.apple.contactsd",
    "com.apple.AddressBook.ContactsAccountsService",

    // Widgets, Health, Wallet, Home, News, Weather, Tips
    // (com.apple.geod is intentionally preserved so MKMapView tiles and CLGeocoder work in diet mode)
    "com.apple.chronod",
    "com.apple.healthd",
    "com.apple.passd",
    "com.apple.homed",
    "com.apple.weatherd",
    "com.apple.newsd",
    "com.apple.tipsd",
    "com.apple.mobiletimerd",
    "com.apple.routined",
    NULL,
};
_Static_assert((sizeof(kDietDaemons) / sizeof(kDietDaemons[0]) - 1 + SIM_DIET_WORKERS - 1) / SIM_DIET_WORKERS * 2 * SIM_DIET_CALL_MS
                   <= SIM_DIET_TOTAL_MS,
               "the diet can take longer than sim_limits.h tells the E2E scripts");

bool sim_diet_apply(const ApksimSimPool *pool, ApksimDietReport *out_report) {
  if (out_report) memset(out_report, 0, sizeof(*out_report));
  if (!pool) return false;

  const char *udid = sim_pool_udid(pool);
  if (!udid || !udid[0]) return false;

  @autoreleasepool {
    // 1. Enumerate currently loaded launchd_sim jobs once so we skip absent labels.
    const char *list_args[] = {"spawn", udid, "launchctl", "list", NULL};
    char *list_out = NULL;
    char why[384] = "";
    int rc = sim_pool_simctl_why(pool, list_args, SIM_DIET_LIST_MS, &list_out, why, sizeof(why));
    if (rc != 0 || !list_out) {
      fprintf(stderr, "[apksim] warning: coresim diet skipped: listing the simulator's daemons failed: %s\n", why);
      fflush(stderr);
      free(list_out);
      return false;
    }

    NSMutableSet<NSString *> *loaded = [NSMutableSet setWithCapacity:256];
    NSString *raw = [NSString stringWithUTF8String:list_out];
    free(list_out);
    if (raw) {
      [raw enumerateLinesUsingBlock:^(NSString *line, BOOL *stop) {
        (void)stop;
        // Format: "<PID or ->\t<Status>\t<Label>"
        NSArray<NSString *> *parts = [line componentsSeparatedByString:@"\t"];
        if (parts.count >= 3) {
          NSString *label = [parts[2] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
          if (label.length > 0) [loaded addObject:label];
        }
      }];
    }

    NSMutableArray<NSString *> *targets = [NSMutableArray array];
    for (int i = 0; kDietDaemons[i] != NULL; i++) {
      NSString *lbl = [NSString stringWithUTF8String:kDietDaemons[i]];
      if ([loaded containsObject:lbl]) {
        [targets addObject:lbl];
      }
    }

    if (targets.count == 0) {
      return true;
    }

    // 2. Boot out matched daemons with bounded concurrency.
    struct {
      _Atomic int trimmed;
      _Atomic int skipped;
    } counts;
    atomic_init(&counts.trimmed, 0);
    atomic_init(&counts.skipped, 0);
    _Atomic int *trimmed_ptr = &counts.trimmed;
    _Atomic int *skipped_ptr = &counts.skipped;

    dispatch_queue_t q = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
    dispatch_group_t grp = dispatch_group_create();
    dispatch_semaphore_t sem = dispatch_semaphore_create(SIM_DIET_WORKERS);

    int64_t began = apksim_mono_nanos();
    NSMutableArray<NSString *> *failures = [NSMutableArray array];
    for (NSString *label in targets) {
      dispatch_semaphore_wait(sem, DISPATCH_TIME_FOREVER);
      // Where none of the first ones goes, as on a machine too busy to answer in time, the others only cost time.
      if (atomic_load(trimmed_ptr) == 0 && atomic_load(skipped_ptr) >= SIM_DIET_WORKERS) {
        dispatch_semaphore_signal(sem);
        break;
      }
      dispatch_group_async(grp, q, ^{
        @autoreleasepool {
          NSString *svc = [NSString stringWithFormat:@"system/%@", label];
          const char *bootout_args[] = {"spawn", udid, "launchctl", "bootout", [svc UTF8String], NULL};
          char *out = NULL;
          int brc = sim_pool_simctl(pool, bootout_args, SIM_DIET_CALL_MS, &out);
          if (brc != 0) {
            NSString *said = out ? [[NSString stringWithUTF8String:out] stringByReplacingOccurrencesOfString:@"\n" withString:@" "] : nil;
            NSString *why = brc < 0 ? [NSString stringWithFormat:@"%@: no answer in 5 s", label]
                                    : [NSString stringWithFormat:@"%@: status %d %@", label, brc, said ?: @""];
            @synchronized(failures) { [failures addObject:why]; }
          }
          free(out);
          if (brc != 0) {
            // Fallback for older simulator runtimes that prefer `launchctl remove <label>`.
            const char *rm_args[] = {"spawn", udid, "launchctl", "remove", [label UTF8String], NULL};
            out = NULL;
            brc = sim_pool_simctl(pool, rm_args, SIM_DIET_CALL_MS, &out);
            free(out);
          }
          if (brc == 0) {
            atomic_fetch_add(trimmed_ptr, 1);
          } else {
            atomic_fetch_add(skipped_ptr, 1);
          }
        }
        dispatch_semaphore_signal(sem);
      });
    }
    dispatch_group_wait(grp, DISPATCH_TIME_FOREVER);

    int t = atomic_load(&counts.trimmed);
    int s = atomic_load(&counts.skipped);
    if (out_report) {
      out_report->matched = (int)targets.count;
      out_report->trimmed = t;
      out_report->skipped = s;
    }
    fprintf(stderr, "[apksim] coresim diet: booted out %d/%d background daemons in %.1f s\n",
            t, (int)targets.count, (double)(apksim_mono_nanos() - began) / 1e9);
    if (t == 0) {
      NSString *why = failures.firstObject;
      fprintf(stderr, "[apksim] warning: coresim diet: %s\n", why ? [why UTF8String] : "no reason given");
    }
    fflush(stderr);
    return true;
  }
}
