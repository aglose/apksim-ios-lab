// Control command implementation for libapksim_ios_shim.dylib.
// Implements the full iOS control surface defined in docs/internals/ios-protocol.md:
// appearance, open URL, clipboard, device/size, rotate, window, logcat, export-data/import-data,
// real Mach task_vm_info phys_footprint stats, CoreAnimation/runloop settle, restart, ping, quit.
#import "shim_controls.h"
#import "shim_capture.h"
#import "shim_input.h"
#import "shim_net.h"
#import "shim_tree.h"

#include "../common/ios_archive.h"
#include "../common/ios_protocol.h"

#import <QuartzCore/QuartzCore.h>
#import <Security/Security.h>
#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static os_unfair_lock gCtrlLock = OS_UNFAIR_LOCK_INIT;
static NSString *gDataDir = nil;
static NSString *gBundleId = nil;
static NSString *gAppPath = nil;
static NSString *gDeviceName = nil;
static NSString *gInitialAppearance = nil;
static NSString *gWindowMode = nil;
static BOOL gHeadless = NO;
static BOOL gAppliedInitialWindow = NO;
static BOOL gBiometricsEnrolled = YES;
static BOOL gBiometricsAutoMatch = NO;
static int gBiometricsQueuedAction = 0;  // 0=none, 1=match, 2=nomatch, 3=cancel
static NSMutableArray *gBiometricsPendingReplies = nil;
static int gPermPolicy = 0;  // 0=default, 1=grant/allow, -1=deny
static NSInteger gBleState = 5;  // CBManagerStatePoweredOn (5)
static double gSimLat = 0.0;
static double gSimLng = 0.0;
static BOOL gHasSimLocation = NO;
static char gQuitReason[256] = "quit command";

// ---- Runtime Service Hooks (CoreLocation, LocalAuthentication, CoreBluetooth, UserNotifications) ----
// Pure Objective-C runtime swizzling via NSClassFromString so libapksim_ios_shim.dylib requires
// zero additional framework link dependencies and imposes zero overhead on apps that do not link them.
static os_unfair_lock gSvcLock = OS_UNFAIR_LOCK_INIT;
static BOOL gLocHooksInstalled = NO;
static BOOL gBioHooksInstalled = NO;
static BOOL gBleHooksInstalled = NO;
static BOOL gNotifHooksInstalled = NO;
static NSHashTable *gLocManagers = nil;
static NSHashTable *gBleManagers = nil;
static const void *kApksimBleQueueKey = &kApksimBleQueueKey;

@protocol ApksimCLLocationInit <NSObject>
- (instancetype)initWithLatitude:(double)latitude longitude:(double)longitude;
@end

static id svc_make_cl_location(double lat, double lng) {
  Class clLocCls = NSClassFromString(@"CLLocation");
  if (!clLocCls) return nil;
  if (![clLocCls instancesRespondToSelector:@selector(initWithLatitude:longitude:)]) return nil;
  return [(id<ApksimCLLocationInit>)[clLocCls alloc] initWithLatitude:lat longitude:lng];
}

static void svc_track_loc_manager(id mgr) {
  if (!mgr) return;
  os_unfair_lock_lock(&gSvcLock);
  if (!gLocManagers) gLocManagers = [NSHashTable weakObjectsHashTable];
  [gLocManagers addObject:mgr];
  os_unfair_lock_unlock(&gSvcLock);
}

static void svc_notify_loc_auth_async(id mgr, int status) {
  if (!mgr) return;
  dispatch_async(dispatch_get_main_queue(), ^{
    SEL selDelegate = NSSelectorFromString(@"delegate");
    if (![mgr respondsToSelector:selDelegate]) return;
    id del = ((id (*)(id, SEL))objc_msgSend)(mgr, selDelegate);
    if (!del) return;
    SEL selModern = NSSelectorFromString(@"locationManagerDidChangeAuthorization:");
    SEL selLegacy = NSSelectorFromString(@"locationManager:didChangeAuthorizationStatus:");
    if ([del respondsToSelector:selModern]) {
      ((void (*)(id, SEL, id))objc_msgSend)(del, selModern, mgr);
    } else if ([del respondsToSelector:selLegacy]) {
      ((void (*)(id, SEL, id, int))objc_msgSend)(del, selLegacy, mgr, status);
    }
  });
}

static void svc_notify_loc_update_async(id mgr, double lat, double lng) {
  if (!mgr) return;
  dispatch_async(dispatch_get_main_queue(), ^{
    id loc = svc_make_cl_location(lat, lng);
    if (!loc) return;
    SEL selDelegate = NSSelectorFromString(@"delegate");
    if (![mgr respondsToSelector:selDelegate]) return;
    id del = ((id (*)(id, SEL))objc_msgSend)(mgr, selDelegate);
    if (!del) return;
    SEL selUpdate = NSSelectorFromString(@"locationManager:didUpdateLocations:");
    if ([del respondsToSelector:selUpdate]) {
      ((void (*)(id, SEL, id, id))objc_msgSend)(del, selUpdate, mgr, @[loc]);
    }
  });
}

static void svc_broadcast_location(double lat, double lng) {
  os_unfair_lock_lock(&gSvcLock);
  NSArray *managers = gLocManagers ? [gLocManagers allObjects] : @[];
  os_unfair_lock_unlock(&gSvcLock);
  for (id mgr in managers) {
    svc_notify_loc_update_async(mgr, lat, lng);
  }
}

typedef void (*ApksimVoidIdIMP)(id, SEL, id);
typedef void (*ApksimVoidIMP)(id, SEL);
typedef int (*ApksimIntIMP)(id, SEL);
typedef BOOL (*ApksimBoolIMP)(id, SEL);
typedef id (*ApksimIdIMP)(id, SEL);

static ApksimVoidIdIMP gOrigLocSetDelegate = NULL;
static ApksimIntIMP gOrigLocClassAuthStatus = NULL;
static ApksimIntIMP gOrigLocInstAuthStatus = NULL;
static ApksimBoolIMP gOrigLocServicesEnabled = NULL;
static ApksimIdIMP gOrigLocGetLocation = NULL;
static ApksimVoidIMP gOrigLocStartUpdating = NULL;
static ApksimVoidIMP gOrigLocRequestLocation = NULL;
static ApksimVoidIMP gOrigLocReqWhenInUse = NULL;
static ApksimVoidIMP gOrigLocReqAlways = NULL;

static void apksim_cl_setDelegate(id self, SEL _cmd, id delegate) {
  svc_track_loc_manager(self);
  if (gOrigLocSetDelegate) gOrigLocSetDelegate(self, _cmd, delegate);
  os_unfair_lock_lock(&gCtrlLock);
  BOOL active = gHasSimLocation || (gPermPolicy > 0);
  os_unfair_lock_unlock(&gCtrlLock);
  if (active && delegate) {
    svc_notify_loc_auth_async(self, 4);
  }
}

static int apksim_cl_classAuthStatus(id self, SEL _cmd) {
  os_unfair_lock_lock(&gCtrlLock);
  BOOL sim = gHasSimLocation;
  int perm = gPermPolicy;
  os_unfair_lock_unlock(&gCtrlLock);
  if (perm < 0) return 2;  // kCLAuthorizationStatusDenied
  if (sim || perm > 0) return 4;  // kCLAuthorizationStatusAuthorizedWhenInUse
  return gOrigLocClassAuthStatus ? gOrigLocClassAuthStatus(self, _cmd) : 0;
}

static int apksim_cl_instAuthStatus(id self, SEL _cmd) {
  os_unfair_lock_lock(&gCtrlLock);
  BOOL sim = gHasSimLocation;
  int perm = gPermPolicy;
  os_unfair_lock_unlock(&gCtrlLock);
  if (perm < 0) return 2;
  if (sim || perm > 0) return 4;
  return gOrigLocInstAuthStatus ? gOrigLocInstAuthStatus(self, _cmd) : 0;
}

static BOOL apksim_cl_servicesEnabled(id self, SEL _cmd) {
  os_unfair_lock_lock(&gCtrlLock);
  BOOL active = gHasSimLocation || (gPermPolicy > 0);
  os_unfair_lock_unlock(&gCtrlLock);
  if (active) return YES;
  return gOrigLocServicesEnabled ? gOrigLocServicesEnabled(self, _cmd) : NO;
}

static id apksim_cl_location(id self, SEL _cmd) {
  os_unfair_lock_lock(&gCtrlLock);
  BOOL has = gHasSimLocation;
  double lat = gSimLat, lng = gSimLng;
  os_unfair_lock_unlock(&gCtrlLock);
  if (has) {
    return svc_make_cl_location(lat, lng);
  }
  return gOrigLocGetLocation ? gOrigLocGetLocation(self, _cmd) : nil;
}

static void apksim_cl_startUpdating(id self, SEL _cmd) {
  svc_track_loc_manager(self);
  os_unfair_lock_lock(&gCtrlLock);
  BOOL has = gHasSimLocation;
  double lat = gSimLat, lng = gSimLng;
  os_unfair_lock_unlock(&gCtrlLock);
  if (has) {
    svc_notify_loc_update_async(self, lat, lng);
    return;
  }
  if (gOrigLocStartUpdating) gOrigLocStartUpdating(self, _cmd);
}

static void apksim_cl_requestLocation(id self, SEL _cmd) {
  svc_track_loc_manager(self);
  os_unfair_lock_lock(&gCtrlLock);
  BOOL has = gHasSimLocation;
  double lat = gSimLat, lng = gSimLng;
  os_unfair_lock_unlock(&gCtrlLock);
  if (has) {
    svc_notify_loc_update_async(self, lat, lng);
    return;
  }
  if (gOrigLocRequestLocation) gOrigLocRequestLocation(self, _cmd);
}

static void apksim_cl_reqWhenInUse(id self, SEL _cmd) {
  svc_track_loc_manager(self);
  os_unfair_lock_lock(&gCtrlLock);
  BOOL has = gHasSimLocation;
  int perm = gPermPolicy;
  double lat = gSimLat, lng = gSimLng;
  os_unfair_lock_unlock(&gCtrlLock);
  if (perm < 0) {
    svc_notify_loc_auth_async(self, 2);
    return;
  }
  if (has || perm > 0) {
    svc_notify_loc_auth_async(self, 4);
    if (has) svc_notify_loc_update_async(self, lat, lng);
    return;
  }
  if (gOrigLocReqWhenInUse) gOrigLocReqWhenInUse(self, _cmd);
}

static void apksim_cl_reqAlways(id self, SEL _cmd) {
  svc_track_loc_manager(self);
  os_unfair_lock_lock(&gCtrlLock);
  BOOL has = gHasSimLocation;
  int perm = gPermPolicy;
  double lat = gSimLat, lng = gSimLng;
  os_unfair_lock_unlock(&gCtrlLock);
  if (perm < 0) {
    svc_notify_loc_auth_async(self, 2);
    return;
  }
  if (has || perm > 0) {
    svc_notify_loc_auth_async(self, 3);  // kCLAuthorizationStatusAuthorizedAlways
    if (has) svc_notify_loc_update_async(self, lat, lng);
    return;
  }
  if (gOrigLocReqAlways) gOrigLocReqAlways(self, _cmd);
}

// LocalAuthentication (LAContext) hooks
typedef void (^ApksimBioReplyBlock)(BOOL success, NSError * _Nullable error);

static NSError *svc_bio_error(NSInteger code, NSString *desc) {
  return [NSError errorWithDomain:@"com.apple.LocalAuthentication"
                             code:code
                         userInfo:@{NSLocalizedDescriptionKey: desc ?: @"Biometry error"}];
}

static void svc_resolve_bio_reply(ApksimBioReplyBlock reply, int action) {
  if (!reply) return;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    if (action == 1) {
      reply(YES, nil);
    } else if (action == 2) {
      reply(NO, svc_bio_error(-1, @"Authentication failed"));
    } else if (action == 3) {
      reply(NO, svc_bio_error(-2, @"User canceled authentication"));
    } else {
      reply(NO, svc_bio_error(-7, @"Biometry is not enrolled"));
    }
  });
}

static void svc_flush_pending_bio(int action) {
  os_unfair_lock_lock(&gCtrlLock);
  NSArray *pending = gBiometricsPendingReplies.count > 0 ? [gBiometricsPendingReplies copy] : nil;
  [gBiometricsPendingReplies removeAllObjects];
  if (!pending) {
    gBiometricsQueuedAction = action;
  }
  os_unfair_lock_unlock(&gCtrlLock);
  for (ApksimBioReplyBlock blk in pending) {
    svc_resolve_bio_reply(blk, action);
  }
}

static BOOL apksim_la_canEvaluate(id self, SEL _cmd, NSInteger policy, NSError * __autoreleasing *error) {
  (void)self;
  (void)_cmd;
  (void)policy;
  os_unfair_lock_lock(&gCtrlLock);
  BOOL enrolled = gBiometricsEnrolled;
  os_unfair_lock_unlock(&gCtrlLock);
  if (enrolled) {
    if (error) *error = nil;
    return YES;
  }
  if (error) *error = svc_bio_error(-7, @"Biometry is not enrolled");
  return NO;
}

static NSInteger apksim_la_biometryType(id self, SEL _cmd) {
  (void)self;
  (void)_cmd;
  os_unfair_lock_lock(&gCtrlLock);
  BOOL enrolled = gBiometricsEnrolled;
  os_unfair_lock_unlock(&gCtrlLock);
  return enrolled ? 2 : 0;  // LABiometryTypeFaceID (2) / None (0)
}

static void apksim_la_evaluate(id self, SEL _cmd, NSInteger policy, NSString *reason, ApksimBioReplyBlock reply) {
  (void)self;
  (void)_cmd;
  (void)policy;
  (void)reason;
  if (!reply) return;
  ApksimBioReplyBlock copy = [reply copy];
  os_unfair_lock_lock(&gCtrlLock);
  BOOL enrolled = gBiometricsEnrolled;
  BOOL autoMatch = gBiometricsAutoMatch;
  int queued = gBiometricsQueuedAction;
  gBiometricsQueuedAction = 0;
  if (enrolled && queued == 0 && !autoMatch) {
    if (!gBiometricsPendingReplies) gBiometricsPendingReplies = [NSMutableArray array];
    [gBiometricsPendingReplies addObject:copy];
    os_unfair_lock_unlock(&gCtrlLock);
    return;
  }
  os_unfair_lock_unlock(&gCtrlLock);

  if (!enrolled) {
    svc_resolve_bio_reply(copy, 0);
  } else if (queued != 0) {
    svc_resolve_bio_reply(copy, queued);
  } else {
    svc_resolve_bio_reply(copy, 1);
  }
}

// CoreBluetooth (CBCentralManager / CBManager) hooks
typedef void *(*ApksimCBInitIMP)(void *, SEL, id, id, id);
static ApksimCBInitIMP gOrigCBInit = NULL;

static void svc_ble_notify_manager_async(id mgr) {
  if (!mgr) return;
  id qObj = objc_getAssociatedObject(mgr, kApksimBleQueueKey);
  dispatch_queue_t q = qObj ? (dispatch_queue_t)qObj : dispatch_get_main_queue();
  dispatch_async(q, ^{
    SEL selDelegate = NSSelectorFromString(@"delegate");
    if (![mgr respondsToSelector:selDelegate]) return;
    id del = ((id (*)(id, SEL))objc_msgSend)(mgr, selDelegate);
    if (!del) return;
    SEL selUpdate = NSSelectorFromString(@"centralManagerDidUpdateState:");
    if ([del respondsToSelector:selUpdate]) {
      ((void (*)(id, SEL, id))objc_msgSend)(del, selUpdate, mgr);
    }
  });
}

static void svc_ble_broadcast_state(void) {
  os_unfair_lock_lock(&gSvcLock);
  NSArray *managers = gBleManagers ? [gBleManagers allObjects] : @[];
  os_unfair_lock_unlock(&gSvcLock);
  for (id mgr in managers) {
    svc_ble_notify_manager_async(mgr);
  }
}

static void *apksim_cb_init(void *rawSelf, SEL _cmd, id delegate, id queue, id options) {
  void *rawRet = gOrigCBInit ? gOrigCBInit(rawSelf, _cmd, delegate, queue, options) : rawSelf;
  if (rawRet) {
    id mgr = (__bridge id)rawRet;
    if (queue) {
      objc_setAssociatedObject(mgr, kApksimBleQueueKey, queue, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    os_unfair_lock_lock(&gSvcLock);
    if (!gBleManagers) gBleManagers = [NSHashTable weakObjectsHashTable];
    [gBleManagers addObject:mgr];
    os_unfair_lock_unlock(&gSvcLock);
    svc_ble_notify_manager_async(mgr);
  }
  return rawRet;
}

static NSInteger apksim_cb_state(id self, SEL _cmd) {
  (void)self;
  (void)_cmd;
  os_unfair_lock_lock(&gCtrlLock);
  NSInteger st = gBleState;
  os_unfair_lock_unlock(&gCtrlLock);
  return st;
}

static NSInteger apksim_cb_authorization(id self, SEL _cmd) {
  (void)self;
  (void)_cmd;
  os_unfair_lock_lock(&gCtrlLock);
  NSInteger st = gBleState;
  os_unfair_lock_unlock(&gCtrlLock);
  if (st == 3) return 2;  // CBManagerAuthorizationDenied
  if (st == 2) return 1;  // CBManagerAuthorizationRestricted
  return 3;               // CBManagerAuthorizationAllowedAlways
}

static void apksim_cb_scan(id self, SEL _cmd, id services, id options) {
  (void)self;
  (void)_cmd;
  (void)services;
  (void)options;
}

static void apksim_cb_stopScan(id self, SEL _cmd) {
  (void)self;
  (void)_cmd;
}

// UserNotifications (UNUserNotificationCenter) hooks
typedef void (^ApksimNotifAuthBlock)(BOOL granted, NSError * _Nullable error);
typedef void (*ApksimNotifReqIMP)(id, SEL, NSUInteger, ApksimNotifAuthBlock);
static ApksimNotifReqIMP gOrigNotifReqAuth = NULL;

static void apksim_un_requestAuth(id self, SEL _cmd, NSUInteger options, ApksimNotifAuthBlock completionHandler) {
  os_unfair_lock_lock(&gCtrlLock);
  int perm = gPermPolicy;
  os_unfair_lock_unlock(&gCtrlLock);
  if (perm != 0) {
    if (completionHandler) {
      ApksimNotifAuthBlock copy = [completionHandler copy];
      BOOL granted = (perm > 0);
      dispatch_async(dispatch_get_main_queue(), ^{
        copy(granted, nil);
      });
    }
    return;
  }
  if (gOrigNotifReqAuth) gOrigNotifReqAuth(self, _cmd, options, completionHandler);
}

void apksim_shim_controls_install_service_hooks(void) {
  os_unfair_lock_lock(&gSvcLock);

  if (!gLocHooksInstalled) {
    Class clCls = NSClassFromString(@"CLLocationManager");
    if (clCls) {
      gLocHooksInstalled = YES;
      Method m;
      if ((m = class_getInstanceMethod(clCls, NSSelectorFromString(@"setDelegate:")))) {
        gOrigLocSetDelegate = (ApksimVoidIdIMP)method_setImplementation(m, (IMP)apksim_cl_setDelegate);
      }
      if ((m = class_getClassMethod(clCls, NSSelectorFromString(@"authorizationStatus")))) {
        gOrigLocClassAuthStatus = (ApksimIntIMP)method_setImplementation(m, (IMP)apksim_cl_classAuthStatus);
      }
      if ((m = class_getInstanceMethod(clCls, NSSelectorFromString(@"authorizationStatus")))) {
        gOrigLocInstAuthStatus = (ApksimIntIMP)method_setImplementation(m, (IMP)apksim_cl_instAuthStatus);
      }
      if ((m = class_getClassMethod(clCls, NSSelectorFromString(@"locationServicesEnabled")))) {
        gOrigLocServicesEnabled = (ApksimBoolIMP)method_setImplementation(m, (IMP)apksim_cl_servicesEnabled);
      }
      if ((m = class_getInstanceMethod(clCls, NSSelectorFromString(@"location")))) {
        gOrigLocGetLocation = (ApksimIdIMP)method_setImplementation(m, (IMP)apksim_cl_location);
      }
      if ((m = class_getInstanceMethod(clCls, NSSelectorFromString(@"startUpdatingLocation")))) {
        gOrigLocStartUpdating = (ApksimVoidIMP)method_setImplementation(m, (IMP)apksim_cl_startUpdating);
      }
      if ((m = class_getInstanceMethod(clCls, NSSelectorFromString(@"requestLocation")))) {
        gOrigLocRequestLocation = (ApksimVoidIMP)method_setImplementation(m, (IMP)apksim_cl_requestLocation);
      }
      if ((m = class_getInstanceMethod(clCls, NSSelectorFromString(@"requestWhenInUseAuthorization")))) {
        gOrigLocReqWhenInUse = (ApksimVoidIMP)method_setImplementation(m, (IMP)apksim_cl_reqWhenInUse);
      }
      if ((m = class_getInstanceMethod(clCls, NSSelectorFromString(@"requestAlwaysAuthorization")))) {
        gOrigLocReqAlways = (ApksimVoidIMP)method_setImplementation(m, (IMP)apksim_cl_reqAlways);
      }
    }
  }

  if (!gBioHooksInstalled) {
    Class laCls = NSClassFromString(@"LAContext");
    if (laCls) {
      gBioHooksInstalled = YES;
      Method m;
      if ((m = class_getInstanceMethod(laCls, NSSelectorFromString(@"canEvaluatePolicy:error:")))) {
        (void)method_setImplementation(m, (IMP)apksim_la_canEvaluate);
      }
      if ((m = class_getInstanceMethod(laCls, NSSelectorFromString(@"biometryType")))) {
        (void)method_setImplementation(m, (IMP)apksim_la_biometryType);
      }
      if ((m = class_getInstanceMethod(laCls, NSSelectorFromString(@"evaluatePolicy:localizedReason:reply:")))) {
        (void)method_setImplementation(m, (IMP)apksim_la_evaluate);
      }
    }
  }

  if (!gBleHooksInstalled) {
    Class cbCls = NSClassFromString(@"CBCentralManager");
    if (cbCls) {
      gBleHooksInstalled = YES;
      Method m;
      if ((m = class_getInstanceMethod(cbCls, NSSelectorFromString(@"initWithDelegate:queue:options:")))) {
        gOrigCBInit = (ApksimCBInitIMP)method_setImplementation(m, (IMP)apksim_cb_init);
      }
      if ((m = class_getInstanceMethod(cbCls, NSSelectorFromString(@"state")))) {
        (void)method_setImplementation(m, (IMP)apksim_cb_state);
      }
      Class cbBase = NSClassFromString(@"CBManager");
      if (cbBase) {
        if ((m = class_getInstanceMethod(cbBase, NSSelectorFromString(@"state")))) {
          (void)method_setImplementation(m, (IMP)apksim_cb_state);
        }
        if ((m = class_getClassMethod(cbBase, NSSelectorFromString(@"authorization")))) {
          (void)method_setImplementation(m, (IMP)apksim_cb_authorization);
        }
        if ((m = class_getInstanceMethod(cbBase, NSSelectorFromString(@"authorization")))) {
          (void)method_setImplementation(m, (IMP)apksim_cb_authorization);
        }
      }
      if ((m = class_getInstanceMethod(cbCls, NSSelectorFromString(@"scanForPeripheralsWithServices:options:")))) {
        (void)method_setImplementation(m, (IMP)apksim_cb_scan);
      }
      if ((m = class_getInstanceMethod(cbCls, NSSelectorFromString(@"stopScan")))) {
        (void)method_setImplementation(m, (IMP)apksim_cb_stopScan);
      }
    }
  }

  if (!gNotifHooksInstalled) {
    Class unCls = NSClassFromString(@"UNUserNotificationCenter");
    if (unCls) {
      gNotifHooksInstalled = YES;
      Method m = class_getInstanceMethod(unCls, NSSelectorFromString(@"requestAuthorizationWithOptions:completionHandler:"));
      if (m) {
        gOrigNotifReqAuth = (ApksimNotifReqIMP)method_setImplementation(m, (IMP)apksim_un_requestAuth);
      }
    }
  }

  os_unfair_lock_unlock(&gSvcLock);
}

// Logcat stderr tee state.
static _Atomic int gLogcatEnabled = 1;
static _Atomic int gLogcatInstalled = 0;
static int gOrigStderrFd = -1;
static int gLogPipeReadFd = -1;
static pthread_t gLogThread;

// ---- Per-slot Keychain Interposition (avoids -34018 and macOS Keychain prompts) ----
// Ad-hoc signed UIKitForMac bundles lack Apple Team ID / keychain-access-groups
// entitlements (causing errSecMissingEntitlement / -34018 on the data-protection
// keychain) and legacy macOS Keychain calls would either prompt interactively or
// pollute the host login keychain. Route app password/key items into a per-data-slot
// 0600 plist so --fresh, export-data, and import-data isolate and persist them cleanly,
// while leaving system certificate/trust queries untouched on Security.framework.
#if defined(__APPLE__)
#define APKSIM_ERR_SEC_MISSING_ENTITLEMENT ((OSStatus)-34018)

static os_unfair_lock gKcLock = OS_UNFAIR_LOCK_INIT;

static BOOL kc_is_app_item_class(NSDictionary *dict) {
  id cls = dict[(__bridge NSString *)kSecClass];
  if (!cls) return NO;
  return [cls isEqual:(__bridge id)kSecClassGenericPassword] ||
         [cls isEqual:(__bridge id)kSecClassInternetPassword] ||
         [cls isEqual:(__bridge id)kSecClassKey];
}

static NSString *kc_store_path_locked(void) {
  os_unfair_lock_lock(&gCtrlLock);
  NSString *dataDir = gDataDir;
  os_unfair_lock_unlock(&gCtrlLock);
  if (dataDir.length == 0) {
    const char *envDir = getenv("APKSIM_IOS_DATA_DIR");
    if (envDir && *envDir) dataDir = [NSString stringWithUTF8String:envDir];
  }
  if (dataDir.length == 0) dataDir = NSHomeDirectory();
  NSString *libDir = [dataDir stringByAppendingPathComponent:@"Library"];
  [[NSFileManager defaultManager] createDirectoryAtPath:libDir
                            withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @(0700)}
                                                  error:nil];
  return [libDir stringByAppendingPathComponent:@"apksim-keychain.plist"];
}

static NSMutableArray<NSMutableDictionary<NSString *, id> *> *kc_load_locked(NSString *path) {
  NSData *data = [NSData dataWithContentsOfFile:path];
  if (!data) return [NSMutableArray array];
  id obj = [NSPropertyListSerialization propertyListWithData:data
                                                     options:NSPropertyListMutableContainersAndLeaves
                                                      format:NULL
                                                       error:nil];
  if (![obj isKindOfClass:[NSMutableArray class]]) return [NSMutableArray array];
  return (NSMutableArray *)obj;
}

static void kc_save_locked(NSString *path, NSArray *items) {
  NSData *data = [NSPropertyListSerialization dataWithPropertyList:items
                                                            format:NSPropertyListBinaryFormat_v1_0
                                                           options:0
                                                             error:nil];
  if (!data) return;
  [data writeToFile:path atomically:YES];
  (void)chmod(path.fileSystemRepresentation, 0600);
}

static NSArray<NSString *> *kc_match_keys(void) {
  static NSArray<NSString *> *keys = nil;
  static dispatch_once_t onceToken;
  dispatch_once(&onceToken, ^{
    keys = @[
      (__bridge NSString *)kSecClass,
      (__bridge NSString *)kSecAttrService,
      (__bridge NSString *)kSecAttrAccount,
      (__bridge NSString *)kSecAttrServer,
      (__bridge NSString *)kSecAttrProtocol,
      (__bridge NSString *)kSecAttrPort,
      (__bridge NSString *)kSecAttrPath,
      (__bridge NSString *)kSecAttrLabel,
      (__bridge NSString *)kSecAttrApplicationTag,
      (__bridge NSString *)kSecAttrGeneric,
      (__bridge NSString *)kSecAttrAccessGroup,
    ];
  });
  return keys;
}

static BOOL kc_item_matches(NSDictionary *item, NSDictionary *query) {
  for (NSString *k in kc_match_keys()) {
    id qv = query[k];
    if (!qv) continue;
    id iv = item[k];
    if (!iv || ![iv isEqual:qv]) return NO;
  }
  return YES;
}

static NSMutableDictionary<NSString *, id> *kc_sanitize_record(NSDictionary *src) {
  NSMutableDictionary<NSString *, id> *rec = [NSMutableDictionary dictionary];
  for (id k in src) {
    if (![k isKindOfClass:[NSString class]]) continue;
    id v = src[k];
    if ([v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSData class]] ||
        [v isKindOfClass:[NSNumber class]] || [v isKindOfClass:[NSDate class]]) {
      rec[(NSString *)k] = v;
    }
  }
  return rec;
}

static id kc_format_match(NSDictionary *item, NSDictionary *query) {
  BOOL retData = [query[(__bridge NSString *)kSecReturnData] boolValue];
  BOOL retAttrs = [query[(__bridge NSString *)kSecReturnAttributes] boolValue];
  if (retData && !retAttrs) {
    return item[(__bridge NSString *)kSecValueData] ?: [NSData data];
  }
  NSMutableDictionary *d = [item mutableCopy];
  if (!retData) {
    [d removeObjectForKey:(__bridge NSString *)kSecValueData];
  }
  return d;
}

static OSStatus kc_local_add(NSDictionary *attrs, CFTypeRef *result) {
  os_unfair_lock_lock(&gKcLock);
  NSString *path = kc_store_path_locked();
  NSMutableArray<NSMutableDictionary<NSString *, id> *> *items = kc_load_locked(path);

  // Check duplicate by primary identity keys (class + service/server + account/tag).
  NSMutableDictionary *idQuery = [NSMutableDictionary dictionary];
  for (NSString *k in @[
    (__bridge NSString *)kSecClass,
    (__bridge NSString *)kSecAttrService,
    (__bridge NSString *)kSecAttrAccount,
    (__bridge NSString *)kSecAttrServer,
    (__bridge NSString *)kSecAttrApplicationTag,
    (__bridge NSString *)kSecAttrAccessGroup,
  ]) {
    if (attrs[k]) idQuery[k] = attrs[k];
  }
  for (NSDictionary *existing in items) {
    if (idQuery.count > 0 && kc_item_matches(existing, idQuery)) {
      os_unfair_lock_unlock(&gKcLock);
      return errSecDuplicateItem;
    }
  }

  NSMutableDictionary<NSString *, id> *rec = kc_sanitize_record(attrs);
  [items addObject:rec];
  kc_save_locked(path, items);
  if (result) {
    id out = kc_format_match(rec, attrs);
    *result = out ? CFBridgingRetain(out) : NULL;
  }
  os_unfair_lock_unlock(&gKcLock);
  return errSecSuccess;
}

static OSStatus kc_local_copy_matching(NSDictionary *q, CFTypeRef *result) {
  os_unfair_lock_lock(&gKcLock);
  NSString *path = kc_store_path_locked();
  NSMutableArray<NSMutableDictionary<NSString *, id> *> *items = kc_load_locked(path);

  id limit = q[(__bridge NSString *)kSecMatchLimit];
  BOOL wantAll = [limit isEqual:(__bridge id)kSecMatchLimitAll];
  NSMutableArray *found = [NSMutableArray array];
  for (NSDictionary *item in items) {
    if (kc_item_matches(item, q)) {
      [found addObject:kc_format_match(item, q)];
      if (!wantAll) break;
    }
  }
  os_unfair_lock_unlock(&gKcLock);

  if (found.count == 0) return errSecItemNotFound;
  if (result) {
    id out = wantAll ? found : found.firstObject;
    *result = out ? CFBridgingRetain(out) : NULL;
  }
  return errSecSuccess;
}

static OSStatus kc_local_update(NSDictionary *q, NSDictionary *updRaw) {
  NSDictionary *upd = kc_sanitize_record(updRaw);
  os_unfair_lock_lock(&gKcLock);
  NSString *path = kc_store_path_locked();
  NSMutableArray<NSMutableDictionary<NSString *, id> *> *items = kc_load_locked(path);
  BOOL matched = NO;
  for (NSMutableDictionary *item in items) {
    if (kc_item_matches(item, q)) {
      [item addEntriesFromDictionary:upd];
      matched = YES;
    }
  }
  if (matched) kc_save_locked(path, items);
  os_unfair_lock_unlock(&gKcLock);
  return matched ? errSecSuccess : errSecItemNotFound;
}

static OSStatus kc_local_delete(NSDictionary *q) {
  os_unfair_lock_lock(&gKcLock);
  NSString *path = kc_store_path_locked();
  NSMutableArray<NSMutableDictionary<NSString *, id> *> *items = kc_load_locked(path);
  NSUInteger before = items.count;
  NSMutableArray<NSMutableDictionary<NSString *, id> *> *kept = [NSMutableArray arrayWithCapacity:items.count];
  for (NSMutableDictionary<NSString *, id> *item in items) {
    if (!kc_item_matches(item, q)) {
      [kept addObject:item];
    }
  }
  if (kept.count < before) {
    kc_save_locked(path, kept);
  }
  os_unfair_lock_unlock(&gKcLock);
  return (kept.count < before) ? errSecSuccess : errSecItemNotFound;
}

__attribute__((used))
static OSStatus apksim_SecItemAdd(CFDictionaryRef attributes, CFTypeRef *result) {
  if (!attributes) return errSecParam;
  @autoreleasepool {
    NSDictionary *attrs = (__bridge NSDictionary *)attributes;
    if (kc_is_app_item_class(attrs)) {
      return kc_local_add(attrs, result);
    }
    OSStatus st = SecItemAdd(attributes, result);
    if (st == APKSIM_ERR_SEC_MISSING_ENTITLEMENT) {
      return kc_local_add(attrs, result);
    }
    return st;
  }
}

__attribute__((used))
static OSStatus apksim_SecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
  if (!query) return errSecParam;
  @autoreleasepool {
    NSDictionary *q = (__bridge NSDictionary *)query;
    if (kc_is_app_item_class(q)) {
      return kc_local_copy_matching(q, result);
    }
    OSStatus localSt = kc_local_copy_matching(q, result);
    if (localSt == errSecSuccess) return errSecSuccess;
    OSStatus st = SecItemCopyMatching(query, result);
    if (st == APKSIM_ERR_SEC_MISSING_ENTITLEMENT) return errSecItemNotFound;
    return st;
  }
}

__attribute__((used))
static OSStatus apksim_SecItemUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
  if (!query || !attributesToUpdate) return errSecParam;
  @autoreleasepool {
    NSDictionary *q = (__bridge NSDictionary *)query;
    NSDictionary *upd = (__bridge NSDictionary *)attributesToUpdate;
    if (kc_is_app_item_class(q)) {
      return kc_local_update(q, upd);
    }
    OSStatus localSt = kc_local_update(q, upd);
    if (localSt == errSecSuccess) return errSecSuccess;
    OSStatus st = SecItemUpdate(query, attributesToUpdate);
    if (st == APKSIM_ERR_SEC_MISSING_ENTITLEMENT) return errSecItemNotFound;
    return st;
  }
}

__attribute__((used))
static OSStatus apksim_SecItemDelete(CFDictionaryRef query) {
  if (!query) return errSecParam;
  @autoreleasepool {
    NSDictionary *q = (__bridge NSDictionary *)query;
    if (kc_is_app_item_class(q)) {
      return kc_local_delete(q);
    }
    OSStatus localSt = kc_local_delete(q);
    if (localSt == errSecSuccess) return errSecSuccess;
    OSStatus st = SecItemDelete(query);
    if (st == APKSIM_ERR_SEC_MISSING_ENTITLEMENT) return errSecItemNotFound;
    return st;
  }
}

#if defined(__MACH__)
#define APKSIM_DYLD_INTERPOSE(_replacement, _replacee) \
  __attribute__((used)) static struct { const void *replacement; const void *replacee; } \
  _apksim_interpose_##_replacee __attribute__((section("__DATA,__interpose"))) = { \
    (const void *)(unsigned long)&_replacement, (const void *)(unsigned long)&_replacee \
  };

APKSIM_DYLD_INTERPOSE(apksim_SecItemAdd, SecItemAdd)
APKSIM_DYLD_INTERPOSE(apksim_SecItemCopyMatching, SecItemCopyMatching)
APKSIM_DYLD_INTERPOSE(apksim_SecItemUpdate, SecItemUpdate)
APKSIM_DYLD_INTERPOSE(apksim_SecItemDelete, SecItemDelete)
#endif
#endif

static void run_ctrl_main_sync(dispatch_block_t block) {
  if ([NSThread isMainThread]) {
    block();
  } else {
    dispatch_sync(dispatch_get_main_queue(), block);
  }
}

static void write_all_fd(int fd, const char *buf, size_t len) {
  size_t off = 0;
  while (off < len) {
    ssize_t n = write(fd, buf + off, len - off);
    if (n > 0) {
      off += (size_t)n;
    } else if (n < 0 && errno == EINTR) {
      continue;
    } else {
      break;
    }
  }
}

static void *logcat_tee_thread(void *arg) {
  (void)arg;
  char readBuf[4096];
  char lineBuf[8192];
  size_t lineLen = 0;

  for (;;) {
    ssize_t n = read(gLogPipeReadFd, readBuf, sizeof(readBuf));
    if (n < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (n == 0) break;

    for (ssize_t i = 0; i < n; i++) {
      char c = readBuf[i];
      if (lineLen + 1 < sizeof(lineBuf)) {
        lineBuf[lineLen++] = c;
      }
      if (c == '\n' || lineLen + 1 >= sizeof(lineBuf)) {
        BOOL isLifecycle = (lineLen >= 8 && memcmp(lineBuf, "[apksim]", 8) == 0);
        if (isLifecycle || atomic_load(&gLogcatEnabled)) {
          write_all_fd(gOrigStderrFd, lineBuf, lineLen);
        }
        lineLen = 0;
      }
    }
  }
  if (lineLen > 0) {
    BOOL isLifecycle = (lineLen >= 8 && memcmp(lineBuf, "[apksim]", 8) == 0);
    if (isLifecycle || atomic_load(&gLogcatEnabled)) {
      write_all_fd(gOrigStderrFd, lineBuf, lineLen);
    }
  }
  return NULL;
}

void apksim_shim_controls_install_logcat(void) {
  int expected = 0;
  if (!atomic_compare_exchange_strong(&gLogcatInstalled, &expected, 1)) {
    return;
  }
  int origFd = dup(STDERR_FILENO);
  if (origFd < 0) {
    atomic_store(&gLogcatInstalled, 0);
    return;
  }
  (void)fcntl(origFd, F_SETFD, FD_CLOEXEC);

  int pfd[2] = {-1, -1};
  if (pipe(pfd) != 0) {
    close(origFd);
    atomic_store(&gLogcatInstalled, 0);
    return;
  }
  (void)fcntl(pfd[0], F_SETFD, FD_CLOEXEC);
  (void)fcntl(pfd[1], F_SETFD, FD_CLOEXEC);

  gOrigStderrFd = origFd;
  gLogPipeReadFd = pfd[0];
  if (dup2(pfd[1], STDERR_FILENO) < 0) {
    close(pfd[0]);
    close(pfd[1]);
    close(origFd);
    gOrigStderrFd = -1;
    gLogPipeReadFd = -1;
    atomic_store(&gLogcatInstalled, 0);
    return;
  }
  close(pfd[1]);
  setvbuf(stderr, NULL, _IOLBF, 0);

  if (pthread_create(&gLogThread, NULL, logcat_tee_thread, NULL) == 0) {
    pthread_detach(gLogThread);
  }
}

@implementation ApksimShimConfig
@end

@protocol ApksimMacSceneGeometryPrefs <NSObject>
- (instancetype)initWithSystemFrame:(CGRect)systemFrame;
@end

@protocol ApksimWindowSceneGeomUpdate <NSObject>
- (void)requestGeometryUpdateWithPreferences:(id)geometryPreferences
                                errorHandler:(void (^)(NSError *error))errorHandler;
@end

void apksim_shim_controls_shutdown(void) {
  fflush(stderr);
  if (gOrigStderrFd >= 0) {
    (void)dup2(gOrigStderrFd, STDERR_FILENO);
  }
  fflush(stderr);
}

void apksim_shim_controls_copy_quit_reason(char *buf, size_t cap) {
  if (!buf || cap == 0) return;
  os_unfair_lock_lock(&gCtrlLock);
  snprintf(buf, cap, "%s", gQuitReason[0] ? gQuitReason : "quit command");
  os_unfair_lock_unlock(&gCtrlLock);
}

void apksim_shim_controls_init(ApksimShimConfig *cfg) {
  if (!cfg) return;
  os_unfair_lock_lock(&gCtrlLock);
  gDataDir = [cfg.dataDir copy];
  gBundleId = [cfg.bundleId copy];
  gAppPath = [cfg.appPath copy];
  gDeviceName = [cfg.deviceName copy];
  gInitialAppearance = [cfg.appearance copy];
  gWindowMode = [cfg.windowMode copy];
  gHeadless = cfg.headless;

  if (cfg.location.length > 0) {
    NSArray<NSString *> *parts = [cfg.location componentsSeparatedByString:@","];
    if (parts.count < 2) {
      parts = [cfg.location componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    if (parts.count >= 2) {
      gSimLat = [parts[0] doubleValue];
      gSimLng = [parts[1] doubleValue];
      gHasSimLocation = YES;
    }
  }

  if (cfg.permissions.length > 0) {
    NSString *p = cfg.permissions.lowercaseString;
    if ([p isEqualToString:@"grant"] || [p isEqualToString:@"allow"] || [p isEqualToString:@"all"]) {
      gPermPolicy = 1;
    } else if ([p isEqualToString:@"deny"] || [p isEqualToString:@"revoke"]) {
      gPermPolicy = -1;
    } else {
      gPermPolicy = 0;
    }
  }

  if (cfg.biometrics.length > 0) {
    NSString *b = cfg.biometrics.lowercaseString;
    if ([b isEqualToString:@"unenrolled"] || [b isEqualToString:@"unenroll"] || [b isEqualToString:@"none"]) {
      gBiometricsEnrolled = NO;
      gBiometricsAutoMatch = NO;
    } else if ([b isEqualToString:@"auto"] || [b isEqualToString:@"match"]) {
      gBiometricsEnrolled = YES;
      gBiometricsAutoMatch = YES;
    } else if ([b isEqualToString:@"enrolled"] || [b isEqualToString:@"enroll"]) {
      gBiometricsEnrolled = YES;
      gBiometricsAutoMatch = NO;
    }
  }
  os_unfair_lock_unlock(&gCtrlLock);
}

// Runtime AppKit bridge (no AppKit headers needed under Mac Catalyst) to control
// headless/background/front window behavior cleanly without popping over the user's screen.
static void apply_mac_window_policy_on_main(NSString *mode) {
  Class nsAppCls = NSClassFromString(@"NSApplication");
  if (!nsAppCls) return;
  SEL selShared = NSSelectorFromString(@"sharedApplication");
  if (![nsAppCls respondsToSelector:selShared]) return;
  id nsApp = ((id (*)(id, SEL))objc_msgSend)(nsAppCls, selShared);
  if (!nsApp) return;

  SEL selSetPolicy = NSSelectorFromString(@"setActivationPolicy:");
  SEL selWindows = NSSelectorFromString(@"windows");
  SEL selOrderOut = NSSelectorFromString(@"orderOut:");
  SEL selOrderBack = NSSelectorFromString(@"orderBack:");
  SEL selMakeKeyFront = NSSelectorFromString(@"makeKeyAndOrderFront:");
  SEL selMiniaturize = NSSelectorFromString(@"miniaturize:");
  SEL selActivate = NSSelectorFromString(@"activateIgnoringOtherApps:");
  SEL selSetAlpha = NSSelectorFromString(@"setAlphaValue:");
  SEL selSetIgnoresMouse = NSSelectorFromString(@"setIgnoresMouseEvents:");
  SEL selSetBehavior = NSSelectorFromString(@"setCollectionBehavior:");

  NSArray *nsWindows = [nsApp respondsToSelector:selWindows]
      ? ((id (*)(id, SEL))objc_msgSend)(nsApp, selWindows)
      : nil;

  if ([mode isEqualToString:@"headless"] || [mode isEqualToString:@"hidden"]) {
    // NSApplicationActivationPolicyAccessory (1) keeps UIKit scenes running without a Dock icon or focus steal.
    // Keep the NSWindow ordered-in at alpha=0 + ignoresMouseEvents=YES behind all windows rather than
    // calling orderOut:, because orderOut: pauses CoreAnimation CADisplayLink (freezing Compose/Metal redraws).
    if ([nsApp respondsToSelector:selSetPolicy]) {
      ((BOOL (*)(id, SEL, NSInteger))objc_msgSend)(nsApp, selSetPolicy, 1);
    }
    for (id w in nsWindows) {
      if ([w respondsToSelector:selSetAlpha]) {
        ((void (*)(id, SEL, CGFloat))objc_msgSend)(w, selSetAlpha, 0.0);
      }
      if ([w respondsToSelector:selSetIgnoresMouse]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(w, selSetIgnoresMouse, YES);
      }
      if ([w respondsToSelector:selSetBehavior]) {
        // NSWindowCollectionBehaviorTransient (1<<3) | NSWindowCollectionBehaviorIgnoresCycle (1<<6)
        ((void (*)(id, SEL, NSUInteger))objc_msgSend)(w, selSetBehavior, (1u << 3) | (1u << 6));
      }
      if ([w respondsToSelector:selOrderBack]) {
        ((void (*)(id, SEL, id))objc_msgSend)(w, selOrderBack, nil);
      }
    }
  } else if ([mode isEqualToString:@"hide"]) {
    if ([nsApp respondsToSelector:selSetPolicy]) {
      ((BOOL (*)(id, SEL, NSInteger))objc_msgSend)(nsApp, selSetPolicy, 1);
    }
    for (id w in nsWindows) {
      if ([w respondsToSelector:selOrderOut]) {
        ((void (*)(id, SEL, id))objc_msgSend)(w, selOrderOut, nil);
      }
    }
  } else if ([mode isEqualToString:@"background"]) {
    if ([nsApp respondsToSelector:selSetPolicy]) {
      ((BOOL (*)(id, SEL, NSInteger))objc_msgSend)(nsApp, selSetPolicy, 1);
    }
    for (id w in nsWindows) {
      if ([w respondsToSelector:selSetAlpha]) {
        ((void (*)(id, SEL, CGFloat))objc_msgSend)(w, selSetAlpha, 1.0);
      }
      if ([w respondsToSelector:selSetIgnoresMouse]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(w, selSetIgnoresMouse, NO);
      }
      if ([w respondsToSelector:selOrderBack]) {
        ((void (*)(id, SEL, id))objc_msgSend)(w, selOrderBack, nil);
      }
    }
  } else if ([mode isEqualToString:@"minimize"]) {
    for (id w in nsWindows) {
      if ([w respondsToSelector:selMiniaturize]) {
        ((void (*)(id, SEL, id))objc_msgSend)(w, selMiniaturize, nil);
      }
    }
  } else if ([mode isEqualToString:@"front"] || [mode isEqualToString:@"show"]) {
    // NSApplicationActivationPolicyRegular (0)
    if ([nsApp respondsToSelector:selSetPolicy]) {
      ((BOOL (*)(id, SEL, NSInteger))objc_msgSend)(nsApp, selSetPolicy, 0);
    }
    for (id w in nsWindows) {
      if ([w respondsToSelector:selSetAlpha]) {
        ((void (*)(id, SEL, CGFloat))objc_msgSend)(w, selSetAlpha, 1.0);
      }
      if ([w respondsToSelector:selSetIgnoresMouse]) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(w, selSetIgnoresMouse, NO);
      }
      if ([w respondsToSelector:selMakeKeyFront]) {
        ((void (*)(id, SEL, id))objc_msgSend)(w, selMakeKeyFront, nil);
      }
    }
    if ([mode isEqualToString:@"front"] && [nsApp respondsToSelector:selActivate]) {
      ((void (*)(id, SEL, BOOL))objc_msgSend)(nsApp, selActivate, YES);
    }
  }
}

// Parses a device preset name or "WxH" / "WxH@scale" into UIKit points (width, height).
static BOOL parse_device_size_pts(NSString *spec, CGSize *sizeOut) {
  if (spec.length == 0) return NO;
  NSString *s = [[spec stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];

  // Check "WxH" or "WxH@density"
  NSRange xRange = [s rangeOfString:@"x"];
  if (xRange.location != NSNotFound) {
    NSString *wPart = [s substringToIndex:xRange.location];
    NSString *rest = [s substringFromIndex:xRange.location + 1];
    double scale = 1.0;
    NSRange atRange = [rest rangeOfString:@"@"];
    if (atRange.location != NSNotFound) {
      scale = [[rest substringFromIndex:atRange.location + 1] doubleValue];
      if (scale <= 0.0) scale = 1.0;
      rest = [rest substringToIndex:atRange.location];
    }
    double w = [wPart doubleValue];
    double h = [rest doubleValue];
    if (w >= 160 && h >= 160 && w <= 4096 && h <= 4096) {
      // If caller passed pixel size with @scale (e.g. 1179x2556@3), convert to points.
      if (atRange.location != NSNotFound && scale > 1.0) {
        w /= scale;
        h /= scale;
      }
      if (sizeOut) *sizeOut = CGSizeMake((CGFloat)w, (CGFloat)h);
      return YES;
    }
  }

  if ([s containsString:@"ipad pro 13"] || [s containsString:@"ipad-pro-13"]) {
    *sizeOut = CGSizeMake(1032, 1376);
    return YES;
  }
  if ([s containsString:@"ipad pro"] || [s containsString:@"ipad-pro"]) {
    *sizeOut = CGSizeMake(834, 1194);
    return YES;
  }
  if ([s containsString:@"ipad mini"] || [s containsString:@"ipad-mini"]) {
    *sizeOut = CGSizeMake(744, 1133);
    return YES;
  }
  if ([s containsString:@"ipad"] || [s isEqualToString:@"tablet"]) {
    *sizeOut = CGSizeMake(820, 1180);
    return YES;
  }
  if ([s containsString:@"se"]) {
    *sizeOut = CGSizeMake(375, 667);
    return YES;
  }
  if ([s containsString:@"max"] || [s containsString:@"plus"]) {
    *sizeOut = CGSizeMake(430, 932);
    return YES;
  }
  if ([s containsString:@"iphone"] || [s isEqualToString:@"phone"]) {
    *sizeOut = CGSizeMake(393, 852);
    return YES;
  }
  if ([s isEqualToString:@"desktop"]) {
    *sizeOut = CGSizeMake(1280, 800);
    return YES;
  }
  return NO;
}

static void resize_windows_on_main(CGSize sizePts) {
  UIApplication *app = [UIApplication sharedApplication];
  if (!app) return;

  // Request scene geometry update via runtime UIWindowSceneGeometryPreferencesMac when available (macOS 13+/Catalyst 16+).
  // Using informal protocol message syntax preserves ARC +1 ownership semantics for initWithSystemFrame:.
  Class macPrefsCls = NSClassFromString(@"UIWindowSceneGeometryPreferencesMac");

  for (UIScene *scene in app.connectedScenes) {
    if (![scene isKindOfClass:[UIWindowScene class]]) continue;
    UIWindowScene *ws = (UIWindowScene *)scene;
    if (macPrefsCls &&
        [macPrefsCls instancesRespondToSelector:@selector(initWithSystemFrame:)] &&
        [ws respondsToSelector:@selector(requestGeometryUpdateWithPreferences:errorHandler:)]) {
      CGRect targetFrame = CGRectMake(0, 0, sizePts.width, sizePts.height);
      id prefs = [(id<ApksimMacSceneGeometryPrefs>)[macPrefsCls alloc] initWithSystemFrame:targetFrame];
      if (prefs) {
        [(id<ApksimWindowSceneGeomUpdate>)ws requestGeometryUpdateWithPreferences:prefs errorHandler:nil];
      }
    }
    for (UIWindow *w in ws.windows) {
      CGRect f = w.frame;
      f.size = sizePts;
      w.frame = f;
      [w setNeedsLayout];
      [w layoutIfNeeded];
      [w setNeedsDisplay];
    }
  }
}

static NSString *apply_appearance_on_main(NSString *modeArg) {
  NSArray<UIWindow *> *wins = apksim_shim_all_windows(NO);
  UIWindow *primary = apksim_shim_key_window() ?: wins.firstObject;
  BOOL currentlyDark = primary && (primary.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);

  NSString *mode = modeArg.length > 0 ? modeArg.lowercaseString : @"toggle";
  if ([mode isEqualToString:@"toggle"]) {
    mode = currentlyDark ? @"light" : @"dark";
  }
  UIUserInterfaceStyle style = UIUserInterfaceStyleUnspecified;
  if ([mode isEqualToString:@"dark"]) {
    style = UIUserInterfaceStyleDark;
  } else if ([mode isEqualToString:@"light"]) {
    style = UIUserInterfaceStyleLight;
  } else {
    return @"error: appearance expects dark|light|toggle";
  }

  for (UIWindow *w in wins) {
    w.overrideUserInterfaceStyle = style;
    [w setNeedsLayout];
    [w setNeedsDisplay];
  }
  apksim_shim_capture_request_redraw();
  return mode;
}

void apksim_shim_controls_apply_initial_window_state(void) {
  run_ctrl_main_sync(^{
    os_unfair_lock_lock(&gCtrlLock);
    BOOL already = gAppliedInitialWindow;
    NSString *appearance = gInitialAppearance;
    NSString *device = gDeviceName;
    NSString *winMode = gWindowMode;
    BOOL headless = gHeadless;
    os_unfair_lock_unlock(&gCtrlLock);

    if (apksim_shim_all_windows(NO).count == 0) return;

    if (!already) {
      os_unfair_lock_lock(&gCtrlLock);
      gAppliedInitialWindow = YES;
      os_unfair_lock_unlock(&gCtrlLock);

      if (appearance.length > 0) {
        (void)apply_appearance_on_main(appearance);
      }
      CGSize targetSize = CGSizeZero;
      if (device.length > 0 && parse_device_size_pts(device, &targetSize)) {
        resize_windows_on_main(targetSize);
      }
    }

    if (headless) {
      apply_mac_window_policy_on_main(@"headless");
    } else if (winMode.length > 0) {
      apply_mac_window_policy_on_main(winMode);
    }
  });
}

// Reads real Mach phys_footprint bytes via task_vm_info (matching Activity Monitor / `footprint`).
static int64_t read_phys_footprint_bytes(void) {
  task_vm_info_data_t vmInfo;
  mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
  kern_return_t kr = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vmInfo, &count);
  if (kr == KERN_SUCCESS) {
    return (int64_t)vmInfo.phys_footprint;
  }
  return -1;
}

// Reads total process CPU time (user + system across terminated and live threads) in milliseconds.
static int64_t read_cpu_ms(void) {
  int64_t totalUs = 0;
  struct task_basic_info_64 basicInfo;
  mach_msg_type_number_t basicCount = TASK_BASIC_INFO_64_COUNT;
  if (task_info(mach_task_self(), TASK_BASIC_INFO_64, (task_info_t)&basicInfo, &basicCount) == KERN_SUCCESS) {
    totalUs += (int64_t)basicInfo.user_time.seconds * 1000000LL + basicInfo.user_time.microseconds;
    totalUs += (int64_t)basicInfo.system_time.seconds * 1000000LL + basicInfo.system_time.microseconds;
  }
  struct task_thread_times_info threadInfo;
  mach_msg_type_number_t threadCount = TASK_THREAD_TIMES_INFO_COUNT;
  if (task_info(mach_task_self(), TASK_THREAD_TIMES_INFO, (task_info_t)&threadInfo, &threadCount) == KERN_SUCCESS) {
    totalUs += (int64_t)threadInfo.user_time.seconds * 1000000LL + threadInfo.user_time.microseconds;
    totalUs += (int64_t)threadInfo.system_time.seconds * 1000000LL + threadInfo.system_time.microseconds;
  }
  return totalUs / 1000LL;
}

// Recursively checks whether any layer in a CALayer tree has active CoreAnimation animations.
static NSString *find_active_animation_in_layer(CALayer *layer) {
  if (!layer || layer.hidden || layer.opacity <= 0.001f) return nil;
  NSArray<NSString *> *keys = [layer animationKeys];
  for (NSString *k in keys) {
    // Ignore cursor/caret blink animations so focused text fields can settle cleanly.
    if ([k.lowercaseString containsString:@"blink"] || [k.lowercaseString containsString:@"caret"]) {
      continue;
    }
    return [NSString stringWithFormat:@"%@(%@)", NSStringFromClass([layer class]) ?: @"CALayer", k];
  }
  for (CALayer *sub in layer.sublayers) {
    NSString *found = find_active_animation_in_layer(sub);
    if (found) return found;
  }
  return nil;
}

static NSString *handle_settle(int maxMs, int quietMs) {
  if (maxMs < 50) maxMs = 5000;
  if (maxMs > 60000) maxMs = 60000;
  if (quietMs < 20) quietMs = 200;
  if (quietMs > maxMs) quietMs = maxMs;

  int64_t startNs = apksim_mono_nanos();
  int64_t deadlineNs = startNs + (int64_t)maxMs * 1000000LL;
  int64_t quietNs = (int64_t)quietMs * 1000000LL;
  int64_t quietSinceNs = startNs;
  NSString *lastReason = @"animations running";

  // Take an initial baseline sample before measuring quiet window.
  (void)apksim_shim_capture_sample_changed();
  quietSinceNs = apksim_mono_nanos();

  while (apksim_mono_nanos() < deadlineNs) {
    __block NSString *activeAnim = nil;
    run_ctrl_main_sync(^{
      NSArray<UIWindow *> *wins = apksim_shim_all_windows(YES);
      for (UIWindow *w in wins) {
        activeAnim = find_active_animation_in_layer(w.layer);
        if (activeAnim) break;
      }
    });

    BOOL pixelsChanged = apksim_shim_capture_sample_changed();
    int64_t now = apksim_mono_nanos();

    if (activeAnim != nil) {
      lastReason = [NSString stringWithFormat:@"animators running: %@", activeAnim];
      quietSinceNs = now;
    } else if (pixelsChanged) {
      lastReason = @"screen still updating";
      quietSinceNs = now;
    } else if ((now - quietSinceNs) >= quietNs) {
      return @"settled";
    }
    usleep(40000);  // 40ms poll interval
  }

  return [NSString stringWithFormat:@"error: not settled after %dms: %@", maxMs, lastReason];
}

// Routes a deep link or universal link to the running app's UISceneDelegate / UIApplicationDelegate.
static NSString *handle_open_url(NSString *urlString) {
  NSURL *url = [NSURL URLWithString:urlString];
  if (!url || url.scheme.length == 0) {
    return [NSString stringWithFormat:@"error: invalid URL: %@", urlString ?: @""];
  }

  __block BOOL handled = NO;
  run_ctrl_main_sync(^{
    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return;

    // 1. Universal Link (http/https): try continueUserActivity on scene delegate or app delegate.
    NSString *scheme = url.scheme.lowercaseString;
    if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
      NSUserActivity *activity = [[NSUserActivity alloc] initWithActivityType:NSUserActivityTypeBrowsingWeb];
      activity.webpageURL = url;
      for (UIScene *scene in app.connectedScenes) {
        id<UISceneDelegate> sceneDelegate = scene.delegate;
        if ([sceneDelegate respondsToSelector:@selector(scene:continueUserActivity:)]) {
          [sceneDelegate scene:scene continueUserActivity:activity];
          handled = YES;
          break;
        }
      }
      id<UIApplicationDelegate> appDelegate = app.delegate;
      if (!handled && [appDelegate respondsToSelector:@selector(application:continueUserActivity:restorationHandler:)]) {
        handled = [appDelegate application:app
                      continueUserActivity:activity
                        restorationHandler:^(NSArray<id<UIUserActivityRestoring>> * _Nullable restorableObjects) {
                          (void)restorableObjects;
                        }];
      }
    }

    // 2. Custom URL scheme (or fallback): invoke UIApplicationDelegate application:openURL:options:.
    id<UIApplicationDelegate> urlDelegate = app.delegate;
    if (!handled && [urlDelegate respondsToSelector:@selector(application:openURL:options:)]) {
      handled = [urlDelegate application:app openURL:url options:@{}];
    }

    // 3. Fallback: try UISceneDelegate openURLContexts via UIApplication openURL:options:completionHandler:.
    if (!handled) {
      [app openURL:url options:@{} completionHandler:nil];
      handled = YES;
    }
  });
  apksim_shim_capture_request_redraw();
  return handled ? @"ok" : [NSString stringWithFormat:@"error: app did not handle URL %@", urlString];
}

// Soft in-process restart: dismisses modals, pops root navigation controllers, resets tab selection,
// and optionally opens a deep link URL while keeping the control TCP server connected.
static NSString *handle_restart(NSString *urlString) {
  run_ctrl_main_sync(^{
    UIWindow *win = apksim_shim_key_window();
    UIViewController *root = win.rootViewController;
    if (root) {
      if (root.presentedViewController) {
        [root dismissViewControllerAnimated:NO completion:nil];
      }
      if ([root isKindOfClass:[UINavigationController class]]) {
        [(UINavigationController *)root popToRootViewControllerAnimated:NO];
      } else if ([root isKindOfClass:[UITabBarController class]]) {
        UITabBarController *tab = (UITabBarController *)root;
        tab.selectedIndex = 0;
        UIViewController *sel = tab.selectedViewController;
        if ([sel isKindOfClass:[UINavigationController class]]) {
          [(UINavigationController *)sel popToRootViewControllerAnimated:NO];
        }
      }
    }
  });
  if (urlString.length > 0) {
    (void)handle_open_url(urlString);
  }
  apksim_shim_capture_request_redraw();
  return @"ok";
}

// Extracts the substring of raw_line immediately following `prefixToken` (plus single space).
static NSString *payload_after_verb(const char *raw_line, const char *verb) {
  if (!raw_line || !verb) return @"";
  const char *p = raw_line;
  while (*p == ' ' || *p == '\t') p++;
  size_t vlen = strlen(verb);
  if (strncmp(p, verb, vlen) != 0) return @"";
  p += vlen;
  if (*p == ' ' || *p == '\t') p++;
  return [NSString stringWithUTF8String:p] ?: @"";
}

static void write_reply(NSString *reply, char *reply_buf, size_t reply_cap, char **heap_reply) {
  const char *utf8 = [reply UTF8String];
  if (!utf8) utf8 = "";
  size_t len = strlen(utf8);
  if (len + 1 <= reply_cap) {
    memcpy(reply_buf, utf8, len + 1);
  } else {
    char *copy = malloc(len + 1);
    if (copy) {
      memcpy(copy, utf8, len + 1);
      *heap_reply = copy;
    } else if (reply_cap > 0) {
      memcpy(reply_buf, utf8, reply_cap - 1);
      reply_buf[reply_cap - 1] = '\0';
    }
  }
}

int apksim_shim_controls_handle(void *ctx,
                                const char *raw_line,
                                int argc,
                                char **argv,
                                char *reply_buf,
                                size_t reply_cap,
                                char **heap_reply) {
  (void)ctx;
  if (argc <= 0 || !argv || !argv[0]) {
    write_reply(@"error: empty command", reply_buf, reply_cap, heap_reply);
    return 0;
  }

  @autoreleasepool {
    const char *verb = argv[0];

    if (strcmp(verb, "ping") == 0) {
      write_reply(@"pong", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "quit") == 0) {
      NSString *why = payload_after_verb(raw_line, "quit");
      NSString *trimmed = [why stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
      os_unfair_lock_lock(&gCtrlLock);
      if (trimmed.length > 0 && ![trimmed isEqualToString:@"fast"]) {
        snprintf(gQuitReason, sizeof(gQuitReason), "%s", trimmed.UTF8String);
      } else {
        snprintf(gQuitReason, sizeof(gQuitReason), "quit command");
      }
      os_unfair_lock_unlock(&gCtrlLock);
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 1;
    }

    if (strcmp(verb, "stats") == 0) {
      int64_t fpBytes = read_phys_footprint_bytes();
      int64_t fpMb = fpBytes >= 0 ? (fpBytes >> 20) : -1;
      int64_t heapMb = fpMb >= 0 ? fpMb : 0;
      int64_t cpuMs = read_cpu_ms();
      uint64_t frames = apksim_shim_capture_frame_count();
      int w = 0, h = 0;
      apksim_shim_capture_dimensions(&w, &h, NULL);

      os_unfair_lock_lock(&gCtrlLock);
      NSString *data = gDataDir ?: @"-";
      NSString *bid = gBundleId ?: @"unknown";
      os_unfair_lock_unlock(&gCtrlLock);

      NSString *reply = [NSString stringWithFormat:
          @"frames=%llu heapUsedMb=%lld footprintMb=%lld cpuMs=%lld pid=%d data=%@ width=%d height=%d platform=ios backend=uikitmac bundleId=%@ lastDown=%@",
          (unsigned long long)frames,
          (long long)heapMb,
          (long long)fpMb,
          (long long)cpuMs,
          (int)getpid(),
          data,
          w,
          h,
          bid,
          apksim_shim_input_last_down()];
      write_reply(reply, reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "display") == 0) {
      int w = 0, h = 0;
      double scale = 2.0;
      apksim_shim_capture_dimensions(&w, &h, &scale);
      NSString *reply = (fabs(scale - round(scale)) < 0.01)
          ? [NSString stringWithFormat:@"%dx%d @%dx", w, h, (int)llround(scale)]
          : [NSString stringWithFormat:@"%dx%d @%.1fx", w, h, scale];
      write_reply(reply, reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "redraw") == 0) {
      apksim_shim_capture_request_redraw();
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "maxfps") == 0) {
      if (argc >= 2) {
        apksim_shim_capture_set_max_fps(atoi(argv[1]));
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      } else {
        write_reply([NSString stringWithFormat:@"%d", apksim_shim_capture_get_max_fps()],
                    reply_buf, reply_cap, heap_reply);
      }
      return 0;
    }

    if (strcmp(verb, "vsync") == 0) {
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "animscale") == 0) {
      double scale = (argc >= 2) ? atof(argv[1]) : 1.0;
      float speed = (scale <= 0.0) ? 1000.0f : (float)(1.0 / scale);
      run_ctrl_main_sync(^{
        for (UIWindow *w in apksim_shim_all_windows(NO)) {
          w.layer.speed = speed;
        }
      });
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "shot") == 0) {
      if (argc < 2) {
        write_reply(@"error: shot FILE.png", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      // Accept optional `--display` / `--skin` flag before FILE.png.
      const char *fileArg = argv[argc - 1];
      NSString *path = [NSString stringWithUTF8String:fileArg];
      NSError *err = nil;
      if (apksim_shim_capture_shot(path, &err)) {
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      } else {
        write_reply([NSString stringWithFormat:@"error: %@", err.localizedDescription ?: @"shot failed"],
                    reply_buf, reply_cap, heap_reply);
      }
      return 0;
    }

    if (strcmp(verb, "viewtree") == 0) {
      NSString *file = (argc >= 2) ? [NSString stringWithUTF8String:argv[1]] : nil;
      write_reply(apksim_shim_tree_viewtree(file), reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "nodes") == 0) {
      BOOL treeMode = NO, includeAll = NO, includeIds = NO;
      for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "tree") == 0) treeMode = YES;
        else if (strcmp(argv[i], "all") == 0) includeAll = YES;
        else if (strcmp(argv[i], "ids") == 0) includeIds = YES;
      }
      write_reply(apksim_shim_tree_nodes(treeMode, includeAll, includeIds),
                  reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "tap-text") == 0) {
      NSString *query = payload_after_verb(raw_line, "tap-text");
      write_reply(apksim_shim_tree_tap_text(query), reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "tap") == 0) {
      if (argc < 3) {
        write_reply(@"error: tap X Y", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      BOOL ok = apksim_shim_input_tap(atof(argv[1]), atof(argv[2]));
      write_reply(ok ? @"ok" : @"error: tap failed (no window)", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "touch") == 0) {
      if (argc < 4) {
        write_reply(@"error: touch down|move|up|cancel X Y", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *act = [NSString stringWithUTF8String:argv[1]] ?: @"";
      (void)apksim_shim_input_touch(act, atof(argv[2]), atof(argv[3]));
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "swipe") == 0) {
      if (argc < 5) {
        write_reply(@"error: swipe X1 Y1 X2 Y2 [MS]", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      int ms = (argc >= 6) ? atoi(argv[5]) : 300;
      (void)apksim_shim_input_swipe(atof(argv[1]), atof(argv[2]), atof(argv[3]), atof(argv[4]), ms);
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "drag") == 0) {
      if (argc < 5) {
        write_reply(@"error: drag X1 Y1 X2 Y2 [MS]", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      int ms = (argc >= 6) ? atoi(argv[5]) : 300;
      (void)apksim_shim_input_drag(atof(argv[1]), atof(argv[2]), atof(argv[3]), atof(argv[4]), ms);
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "pinch") == 0) {
      if (argc < 5) {
        write_reply(@"error: pinch CX CY FROM TO [MS]", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      int ms = (argc >= 6) ? atoi(argv[5]) : 300;
      (void)apksim_shim_input_pinch(atof(argv[1]), atof(argv[2]), atof(argv[3]), atof(argv[4]), ms);
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "wheel") == 0) {
      if (argc < 4) {
        write_reply(@"error: wheel X Y AMOUNT", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      (void)apksim_shim_input_wheel(atof(argv[1]), atof(argv[2]), atof(argv[3]));
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "type") == 0) {
      NSString *text = payload_after_verb(raw_line, "type");
      BOOL ok = apksim_shim_input_type(text);
      write_reply(ok ? @"ok" : @"error: no focused text input", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "key") == 0) {
      if (argc < 2) {
        write_reply(@"error: key NAME [COUNT] [MODS]", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *keyName = [NSString stringWithUTF8String:argv[1]] ?: @"";
      if ([keyName.uppercaseString isEqualToString:@"HOME"]) {
        run_ctrl_main_sync(^{
          [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillResignActiveNotification
                                                              object:[UIApplication sharedApplication]];
          [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidEnterBackgroundNotification
                                                              object:[UIApplication sharedApplication]];
        });
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      int count = 1;
      NSMutableArray<NSString *> *mods = [NSMutableArray array];
      for (int i = 2; i < argc; i++) {
        char *endp = NULL;
        long v = strtol(argv[i], &endp, 10);
        if (i == 2 && endp && *endp == '\0' && v > 0) {
          count = (int)v;
        } else {
          NSString *m = [NSString stringWithUTF8String:argv[i]];
          if (m) [mods addObject:m];
        }
      }
      (void)apksim_shim_input_key(keyName, count, mods);
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "paste") == 0) {
      BOOL ok = apksim_shim_input_paste();
      write_reply(ok ? @"ok" : @"error: paste failed", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "back") == 0) {
      __block BOOL popped = NO;
      run_ctrl_main_sync(^{
        UIWindow *win = apksim_shim_key_window();
        UIViewController *vc = win.rootViewController;
        while (vc.presentedViewController) vc = vc.presentedViewController;
        if ([vc isKindOfClass:[UITabBarController class]]) {
          vc = ((UITabBarController *)vc).selectedViewController;
        }
        if ([vc isKindOfClass:[UINavigationController class]]) {
          UINavigationController *nav = (UINavigationController *)vc;
          if (nav.viewControllers.count > 1) {
            [nav popViewControllerAnimated:YES];
            popped = YES;
          }
        } else if (vc && vc != win.rootViewController) {
          [vc dismissViewControllerAnimated:YES completion:nil];
          popped = YES;
        }
      });
      if (!popped) {
        int w = 0, h = 0;
        apksim_shim_capture_dimensions(&w, &h, NULL);
        if (w > 20 && h > 20) {
          (void)apksim_shim_input_swipe(4.0, h * 0.5, w * 0.65, h * 0.5, 220);
        }
      }
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "home") == 0) {
      run_ctrl_main_sync(^{
        UIApplication *app = [UIApplication sharedApplication];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillResignActiveNotification object:app];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidEnterBackgroundNotification object:app];
      });
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "lock") == 0) {
      run_ctrl_main_sync(^{
        UIApplication *app = [UIApplication sharedApplication];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillResignActiveNotification object:app];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationProtectedDataWillBecomeUnavailable object:app];
      });
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "unlock") == 0 || strcmp(verb, "resume") == 0) {
      run_ctrl_main_sync(^{
        UIApplication *app = [UIApplication sharedApplication];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationProtectedDataDidBecomeAvailable object:app];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillEnterForegroundNotification object:app];
        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationDidBecomeActiveNotification object:app];
      });
      apksim_shim_capture_request_redraw();
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "appearance") == 0) {
      if (argc < 2) {
        __block NSString *cur = @"light";
        run_ctrl_main_sync(^{
          UIWindow *primary = apksim_shim_key_window() ?: apksim_shim_all_windows(NO).firstObject;
          if (primary && primary.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            cur = @"dark";
          }
        });
        write_reply(cur, reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *arg = [NSString stringWithUTF8String:argv[1]] ?: @"toggle";
      __block NSString *res = nil;
      run_ctrl_main_sync(^{
        res = apply_appearance_on_main(arg);
      });
      write_reply(res ?: @"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "open") == 0) {
      if (argc < 2) {
        write_reply(@"error: open URL", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *urlStr = payload_after_verb(raw_line, "open");
      write_reply(handle_open_url(urlStr), reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "clipboard") == 0) {
      if (argc >= 2 && strcmp(argv[1], "set") == 0) {
        NSString *afterClip = payload_after_verb(raw_line, "clipboard");
        NSString *text = @"";
        if ([afterClip hasPrefix:@"set "]) {
          text = [afterClip substringFromIndex:4];
        } else if ([afterClip isEqualToString:@"set"]) {
          text = @"";
        }
        run_ctrl_main_sync(^{
          UIPasteboard.generalPasteboard.string = text;
        });
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      } else {
        __block NSString *val = @"";
        run_ctrl_main_sync(^{
          val = UIPasteboard.generalPasteboard.string ?: @"";
        });
        write_reply(val, reply_buf, reply_cap, heap_reply);
      }
      return 0;
    }

    if (strcmp(verb, "device") == 0 || strcmp(verb, "size") == 0) {
      if (argc < 2) {
        os_unfair_lock_lock(&gCtrlLock);
        NSString *d = gDeviceName ?: @"iPhone";
        os_unfair_lock_unlock(&gCtrlLock);
        write_reply(d, reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *spec = payload_after_verb(raw_line, verb);
      CGSize sz = CGSizeZero;
      if (!parse_device_size_pts(spec, &sz)) {
        write_reply([NSString stringWithFormat:@"error: unrecognized %s: %@", verb, spec],
                    reply_buf, reply_cap, heap_reply);
        return 0;
      }
      if (strcmp(verb, "device") == 0) {
        os_unfair_lock_lock(&gCtrlLock);
        gDeviceName = [spec copy];
        os_unfair_lock_unlock(&gCtrlLock);
      }
      run_ctrl_main_sync(^{
        resize_windows_on_main(sz);
      });
      apksim_shim_capture_request_redraw();
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "rotate") == 0) {
      NSString *dir = (argc >= 2) ? [[NSString stringWithUTF8String:argv[1]] lowercaseString] : @"right";
      run_ctrl_main_sync(^{
        UIWindow *win = apksim_shim_key_window();
        if (!win) return;
        CGSize cur = win.bounds.size;
        CGSize next = cur;
        if ([dir isEqualToString:@"portrait"]) {
          next = CGSizeMake(fmin(cur.width, cur.height), fmax(cur.width, cur.height));
        } else if ([dir isEqualToString:@"landscape"]) {
          next = CGSizeMake(fmax(cur.width, cur.height), fmin(cur.width, cur.height));
        } else {
          next = CGSizeMake(cur.height, cur.width);
        }
        resize_windows_on_main(next);
      });
      apksim_shim_capture_request_redraw();
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "window") == 0) {
      if (argc < 2) {
        int w = 0, h = 0;
        double scale = 2.0;
        apksim_shim_capture_dimensions(&w, &h, &scale);
        os_unfair_lock_lock(&gCtrlLock);
        BOOL headless = gHeadless;
        os_unfair_lock_unlock(&gCtrlLock);
        write_reply([NSString stringWithFormat:@"%@ %dx%d @%.1fx",
                     headless ? @"hidden" : @"visible",
                     (int)llround(w / scale), (int)llround(h / scale), scale],
                    reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *mode = [[NSString stringWithUTF8String:argv[1]] lowercaseString] ?: @"";
      if ([mode isEqualToString:@"front"] || [mode isEqualToString:@"show"]) {
        os_unfair_lock_lock(&gCtrlLock);
        gHeadless = NO;
        gWindowMode = mode;
        os_unfair_lock_unlock(&gCtrlLock);
      } else if ([mode isEqualToString:@"hide"]) {
        os_unfair_lock_lock(&gCtrlLock);
        gHeadless = YES;
        gWindowMode = mode;
        os_unfair_lock_unlock(&gCtrlLock);
      }
      run_ctrl_main_sync(^{
        apply_mac_window_policy_on_main(mode);
      });
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "locale") == 0) {
      if (argc < 2) {
        NSArray<NSString *> *langs = [[NSUserDefaults standardUserDefaults] stringArrayForKey:@"AppleLanguages"];
        NSString *cur = langs.firstObject ?: [NSLocale currentLocale].localeIdentifier ?: @"en-US";
        write_reply(cur, reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *tag = [NSString stringWithUTF8String:argv[1]] ?: @"en-US";
      [[NSUserDefaults standardUserDefaults] setObject:@[tag] forKey:@"AppleLanguages"];
      [[NSUserDefaults standardUserDefaults] synchronize];
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "timezone") == 0) {
      if (argc < 2) {
        write_reply([NSTimeZone defaultTimeZone].name ?: @"UTC", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSString *zoneName = [NSString stringWithUTF8String:argv[1]] ?: @"";
      NSTimeZone *tz = [NSTimeZone timeZoneWithName:zoneName];
      if (!tz) {
        write_reply([NSString stringWithFormat:@"error: unknown timezone: %@", zoneName],
                    reply_buf, reply_cap, heap_reply);
        return 0;
      }
      [NSTimeZone setDefaultTimeZone:tz];
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "location") == 0) {
      apksim_shim_controls_install_service_hooks();
      if (argc >= 2 && strcmp(argv[1], "none") == 0) {
        os_unfair_lock_lock(&gCtrlLock);
        gHasSimLocation = NO;
        os_unfair_lock_unlock(&gCtrlLock);
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      if (argc >= 3) {
        double lat = atof(argv[1]);
        double lng = atof(argv[2]);
        os_unfair_lock_lock(&gCtrlLock);
        gSimLat = lat;
        gSimLng = lng;
        gHasSimLocation = YES;
        os_unfair_lock_unlock(&gCtrlLock);
        svc_broadcast_location(lat, lng);
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      if (argc == 2 && strchr(argv[1], ',') != NULL) {
        const char *comma = strchr(argv[1], ',');
        double lat = atof(argv[1]);
        double lng = atof(comma + 1);
        os_unfair_lock_lock(&gCtrlLock);
        gSimLat = lat;
        gSimLng = lng;
        gHasSimLocation = YES;
        os_unfair_lock_unlock(&gCtrlLock);
        svc_broadcast_location(lat, lng);
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      os_unfair_lock_lock(&gCtrlLock);
      BOOL has = gHasSimLocation;
      double lat = gSimLat, lng = gSimLng;
      os_unfair_lock_unlock(&gCtrlLock);
      write_reply(has ? [NSString stringWithFormat:@"%.6f %.6f", lat, lng] : @"none",
                  reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "permission") == 0) {
      apksim_shim_controls_install_service_hooks();
      if (argc >= 2) {
        os_unfair_lock_lock(&gCtrlLock);
        if (strcmp(argv[1], "grant") == 0 || strcmp(argv[1], "allow") == 0) {
          gPermPolicy = 1;
        } else if (strcmp(argv[1], "deny") == 0 || strcmp(argv[1], "revoke") == 0) {
          gPermPolicy = -1;
        } else if (strcmp(argv[1], "reset") == 0) {
          gPermPolicy = 0;
        }
        os_unfair_lock_unlock(&gCtrlLock);
      }
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "biometrics") == 0) {
      apksim_shim_controls_install_service_hooks();
      if (argc < 2) {
        os_unfair_lock_lock(&gCtrlLock);
        BOOL enrolled = gBiometricsEnrolled;
        BOOL autoMatch = gBiometricsAutoMatch;
        os_unfair_lock_unlock(&gCtrlLock);
        write_reply(!enrolled ? @"unenrolled" : (autoMatch ? @"auto" : @"enrolled"),
                    reply_buf, reply_cap, heap_reply);
        return 0;
      }
      if (strcmp(argv[1], "enroll") == 0 || strcmp(argv[1], "enrolled") == 0) {
        os_unfair_lock_lock(&gCtrlLock);
        gBiometricsEnrolled = YES;
        gBiometricsAutoMatch = NO;
        os_unfair_lock_unlock(&gCtrlLock);
      } else if (strcmp(argv[1], "auto") == 0) {
        os_unfair_lock_lock(&gCtrlLock);
        gBiometricsEnrolled = YES;
        gBiometricsAutoMatch = YES;
        os_unfair_lock_unlock(&gCtrlLock);
        svc_flush_pending_bio(1);
      } else if (strcmp(argv[1], "unenroll") == 0 || strcmp(argv[1], "unenrolled") == 0) {
        os_unfair_lock_lock(&gCtrlLock);
        gBiometricsEnrolled = NO;
        gBiometricsAutoMatch = NO;
        os_unfair_lock_unlock(&gCtrlLock);
        svc_flush_pending_bio(0);
      } else if (strcmp(argv[1], "match") == 0) {
        os_unfair_lock_lock(&gCtrlLock);
        gBiometricsEnrolled = YES;
        os_unfair_lock_unlock(&gCtrlLock);
        svc_flush_pending_bio(1);
      } else if (strcmp(argv[1], "nomatch") == 0) {
        svc_flush_pending_bio(2);
      } else if (strcmp(argv[1], "cancel") == 0) {
        svc_flush_pending_bio(3);
      } else {
        write_reply(@"error: biometrics enroll|unenroll|auto|match|nomatch|cancel",
                    reply_buf, reply_cap, heap_reply);
        return 0;
      }
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "bluetooth") == 0 || strcmp(verb, "ble") == 0) {
      apksim_shim_controls_install_service_hooks();
      if (argc < 2 || strcmp(argv[1], "status") == 0) {
        os_unfair_lock_lock(&gCtrlLock);
        NSInteger st = gBleState;
        os_unfair_lock_unlock(&gCtrlLock);
        NSString *name = @"unknown";
        if (st == 5) name = @"on";
        else if (st == 4) name = @"off";
        else if (st == 3) name = @"unauthorized";
        else if (st == 2) name = @"unsupported";
        else if (st == 1) name = @"resetting";
        write_reply(name, reply_buf, reply_cap, heap_reply);
        return 0;
      }
      NSInteger next = -1;
      if (strcmp(argv[1], "on") == 0 || strcmp(argv[1], "poweredOn") == 0) next = 5;
      else if (strcmp(argv[1], "off") == 0 || strcmp(argv[1], "poweredOff") == 0) next = 4;
      else if (strcmp(argv[1], "unauthorized") == 0) next = 3;
      else if (strcmp(argv[1], "unsupported") == 0) next = 2;
      else if (strcmp(argv[1], "resetting") == 0) next = 1;
      else if (strcmp(argv[1], "unknown") == 0) next = 0;
      if (next < 0) {
        write_reply(@"error: bluetooth on|off|unauthorized|unsupported|resetting|unknown|status",
                    reply_buf, reply_cap, heap_reply);
        return 0;
      }
      os_unfair_lock_lock(&gCtrlLock);
      gBleState = next;
      os_unfair_lock_unlock(&gCtrlLock);
      svc_ble_broadcast_state();
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "logcat") == 0) {
      if (argc >= 2 && strcmp(argv[1], "off") == 0) {
        atomic_store(&gLogcatEnabled, 0);
      } else {
        atomic_store(&gLogcatEnabled, 1);
      }
      write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "network") == 0) {
      NSMutableArray<NSString *> *args = [NSMutableArray arrayWithCapacity:(NSUInteger)argc];
      for (int i = 0; i < argc; i++) {
        [args addObject:[NSString stringWithUTF8String:argv[i]] ?: @""];
      }
      write_reply(apksim_shim_net_command(args), reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "export-data") == 0) {
      if (argc < 2) {
        write_reply(@"error: export-data PATH", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      os_unfair_lock_lock(&gCtrlLock);
      NSString *dataDir = gDataDir;
      os_unfair_lock_unlock(&gCtrlLock);
      if (dataDir.length == 0) {
        write_reply(@"error: data directory not configured", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      uint64_t bytes = 0;
      char errBuf[256] = {0};
      if (apksim_pack_container(dataDir.fileSystemRepresentation, argv[1], &bytes, errBuf, sizeof(errBuf))) {
        write_reply([NSString stringWithFormat:@"ok %llu", (unsigned long long)bytes],
                    reply_buf, reply_cap, heap_reply);
      } else {
        write_reply([NSString stringWithFormat:@"error: %s", errBuf[0] ? errBuf : "export-data failed"],
                    reply_buf, reply_cap, heap_reply);
      }
      return 0;
    }

    if (strcmp(verb, "import-data") == 0) {
      if (argc < 2) {
        write_reply(@"error: import-data PATH", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      os_unfair_lock_lock(&gCtrlLock);
      NSString *dataDir = gDataDir;
      os_unfair_lock_unlock(&gCtrlLock);
      if (dataDir.length == 0) {
        write_reply(@"error: data directory not configured", reply_buf, reply_cap, heap_reply);
        return 0;
      }
      char errBuf[256] = {0};
      if (apksim_unpack_container(argv[1], dataDir.fileSystemRepresentation, errBuf, sizeof(errBuf))) {
        write_reply(@"ok", reply_buf, reply_cap, heap_reply);
      } else {
        write_reply([NSString stringWithFormat:@"error: %s", errBuf[0] ? errBuf : "import-data failed"],
                    reply_buf, reply_cap, heap_reply);
      }
      return 0;
    }

    if (strcmp(verb, "settle") == 0) {
      int maxMs = (argc >= 2) ? atoi(argv[1]) : 5000;
      int quietMs = (argc >= 3) ? atoi(argv[2]) : 200;
      write_reply(handle_settle(maxMs, quietMs), reply_buf, reply_cap, heap_reply);
      return 0;
    }

    if (strcmp(verb, "restart") == 0) {
      NSString *url = (argc >= 2) ? payload_after_verb(raw_line, "restart") : nil;
      write_reply(handle_restart(url), reply_buf, reply_cap, heap_reply);
      return 0;
    }

    write_reply([NSString stringWithFormat:@"unknown command: %s", verb],
                reply_buf, reply_cap, heap_reply);
    return 0;
  }
}
