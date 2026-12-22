// Headless warm CoreSimulator pool manager under <STATE>/ios/pool.
// Uses explicit posix_spawn argv arrays (zero shell) and dynamically loads
// CoreSimulator.framework via dlopen when available.
#import "sim_pool.h"
#import "ios_archive.h"

#import <Foundation/Foundation.h>

#include <crt_externs.h>
#include <ctype.h>
#include <dlfcn.h>
#include <errno.h>
#include <mach-o/dyld.h>
#include <limits.h>
#include <stdatomic.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

// Minimal ObjC protocol mirrors for private CoreSimulator classes loaded via dlopen.
@protocol ApksimSimServiceContextProto <NSObject>
@optional
+ (id)sharedServiceContextForDeveloperDir:(NSString *)dir error:(NSError **)error;
- (id)deviceSetWithPath:(NSString *)path error:(NSError **)error;
@end

@protocol ApksimSimDeviceSetProto <NSObject>
@optional
- (NSDictionary *)devicesByUDID;
@end

struct ApksimSimPool {
  char pool_dir[PATH_MAX];
  char udid[128];
  char device_name[128];
  char device_type_id[256];
  char runtime_id[256];
  char runtime_name[128];
  char net_proxy[256];
  char ca_cert_path[PATH_MAX];
  char shim_port_file[PATH_MAX];
  _Atomic int app_pid;

  void *cs_dl;
  CFTypeRef sim_device_cf;  // Retained SimDevice reference (if CoreSimulator loaded)
};

static void pool_err(char *buf, size_t cap, const char *fmt, ...) __attribute__((format(printf, 3, 4)));
static void pool_err(char *buf, size_t cap, const char *fmt, ...) {
  if (!buf || cap == 0) return;
  va_list ap;
  va_start(ap, fmt);
  vsnprintf(buf, cap, fmt, ap);
  va_end(ap);
}

static int mkdir_p_pool(const char *path, mode_t mode) {
  char tmp[PATH_MAX];
  size_t len = strlen(path);
  if (len == 0 || len >= sizeof(tmp)) return -1;
  memcpy(tmp, path, len + 1);
  for (char *p = tmp + 1; *p; p++) {
    if (*p == '/') {
      *p = '\0';
      if (mkdir(tmp, mode) != 0 && errno != EEXIST) return -1;
      *p = '/';
    }
  }
  if (mkdir(tmp, mode) != 0 && errno != EEXIST) return -1;
  return 0;
}

int sim_pool_simctl(const ApksimSimPool *pool,
                    const char *const *args,
                    int timeout_ms,
                    char **out_text) {
  if (!pool || !args) return -1;
  size_t extra = 0;
  while (args[extra] != NULL) extra++;

  const char **argv = (const char **)calloc(extra + 5, sizeof(char *));
  if (!argv) return -1;
  argv[0] = "/usr/bin/xcrun";
  argv[1] = "simctl";
  argv[2] = "--set";
  argv[3] = pool->pool_dir;
  for (size_t i = 0; i < extra; i++) argv[4 + i] = args[i];
  argv[4 + extra] = NULL;

  int rc = apksim_spawn_exec(argv, NULL, NULL, timeout_ms, true, out_text, NULL);
  free(argv);
  return rc;
}

static NSDictionary *parse_json_dict(const char *text) {
  if (!text || !text[0]) return nil;
  // Find first '{' in case xcrun printed a warning preamble.
  const char *brace = strchr(text, '{');
  if (!brace) return nil;
  NSData *data = [NSData dataWithBytes:brace length:strlen(brace)];
  id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  return [obj isKindOfClass:[NSDictionary class]] ? (NSDictionary *)obj : nil;
}

static NSString *canonical_device_query(const char *requested) {
  if (!requested || !requested[0]) return @"iPhone";
  NSString *s = [[NSString stringWithUTF8String:requested]
      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSString *low = [s lowercaseString];
  if ([low isEqualToString:@"phone"] || [low isEqualToString:@"iphone"]) return @"iPhone";
  if ([low isEqualToString:@"tablet"] || [low isEqualToString:@"ipad"]) return @"iPad";
  return s;
}

static int device_model_rank(NSString *low) {
  if ([low hasPrefix:@"iphone "]) {
    const char *p = [low UTF8String] + 7;
    if (isdigit((unsigned char)*p)) {
      int gen = (int)strtol(p, NULL, 10);
      int bonus = 2;
      if ([low containsString:@"pro max"] || [low containsString:@"plus"] || [low containsString:@"mini"]) {
        bonus = 1;
      } else if ([low containsString:@"pro"]) {
        bonus = 3;
      } else if (![low containsString:@"e"]) {
        bonus = 4;  // Prefer standard non-Max iPhone model of the latest generation.
      }
      return gen * 10 + bonus;
    }
    return [low containsString:@"se"] ? 1 : 5;
  }
  if ([low hasPrefix:@"ipad"]) {
    // Prefer newer Apple Silicon M-series or higher generation iPads.
    const char *s = [low UTF8String];
    const char *m = strstr(s, "(m");
    if (m && isdigit((unsigned char)m[2])) {
      return 1000 + (int)strtol(m + 2, NULL, 10) * 10;
    }
    const char *a = strstr(s, "(a");
    if (a && isdigit((unsigned char)a[2])) {
      return 500 + (int)strtol(a + 2, NULL, 10) * 10;
    }
    // Extract "(Nth generation)"
    for (const char *q = s; *q; q++) {
      if (*q == '(' && isdigit((unsigned char)q[1])) {
        int gen = (int)strtol(q + 1, NULL, 10);
        if (strstr(q, "generation")) return 100 + gen * 10;
      }
    }
    return 10;
  }
  return 0;
}

static bool pick_runtime_and_devicetype(ApksimSimPool *pool, const char *requested_device,
                                        char *err_buf, size_t err_cap) {
  @autoreleasepool {
    // 1. Query available iOS runtimes.
    const char *rt_args[] = {"list", "-j", "runtimes", NULL};
    char *rt_out = NULL;
    int rc = sim_pool_simctl(pool, rt_args, 30000, &rt_out);
    NSDictionary *rt_json = (rc == 0) ? parse_json_dict(rt_out) : nil;
    free(rt_out);
    if (!rt_json) {
      pool_err(err_buf, err_cap, "xcrun simctl list runtimes failed (is Xcode installed?)");
      return false;
    }

    NSArray *runtimes = rt_json[@"runtimes"];
    NSDictionary *best_rt = nil;
    NSString *best_ver = @"";
    if ([runtimes isKindOfClass:[NSArray class]]) {
      for (id item in runtimes) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *rt = (NSDictionary *)item;
        NSNumber *avail = rt[@"isAvailable"];
        if (avail && ![avail boolValue]) continue;
        NSString *ident = rt[@"identifier"];
        if (![ident isKindOfClass:[NSString class]]) continue;
        if (![ident containsString:@"SimRuntime.iOS-"]) continue;
        NSString *ver = [rt[@"version"] isKindOfClass:[NSString class]] ? rt[@"version"] : @"0";
        if (!best_rt || [ver compare:best_ver options:NSNumericSearch] == NSOrderedDescending) {
          best_rt = rt;
          best_ver = ver;
        }
      }
    }
    if (!best_rt) {
      pool_err(err_buf, err_cap, "no available iOS Simulator runtime found (install via Xcode > Settings > Components)");
      return false;
    }

    NSString *rt_id = best_rt[@"identifier"];
    NSString *rt_name = [best_rt[@"name"] isKindOfClass:[NSString class]] ? best_rt[@"name"] : rt_id;
    snprintf(pool->runtime_id, sizeof(pool->runtime_id), "%s", [rt_id UTF8String]);
    snprintf(pool->runtime_name, sizeof(pool->runtime_name), "%s", [rt_name UTF8String]);

    // 2. Prefer device types explicitly supported by the selected runtime.
    //    Fall back to `simctl list devicetypes` only if the runtime omits supportedDeviceTypes.
    NSArray *dts = [best_rt[@"supportedDeviceTypes"] isKindOfClass:[NSArray class]]
                       ? (NSArray *)best_rt[@"supportedDeviceTypes"]
                       : nil;
    if (!dts || [dts count] == 0) {
      const char *dt_args[] = {"list", "-j", "devicetypes", NULL};
      char *dt_out = NULL;
      rc = sim_pool_simctl(pool, dt_args, 30000, &dt_out);
      NSDictionary *dt_json = (rc == 0) ? parse_json_dict(dt_out) : nil;
      free(dt_out);
      if (!dt_json) {
        pool_err(err_buf, err_cap, "xcrun simctl list devicetypes failed");
        return false;
      }
      dts = dt_json[@"devicetypes"];
    }

    NSString *query = canonical_device_query(requested_device);
    NSString *query_low = [query lowercaseString];
    bool want_ipad = [query_low containsString:@"ipad"];

    NSDictionary *exact = nil;
    NSDictionary *prefix = nil;
    int prefix_rank = -1;
    NSDictionary *fallback = nil;
    int fallback_rank = -1;
    if ([dts isKindOfClass:[NSArray class]]) {
      for (id item in dts) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *dt = (NSDictionary *)item;
        NSString *name = dt[@"name"];
        NSString *ident = dt[@"identifier"];
        if (![name isKindOfClass:[NSString class]] || ![ident isKindOfClass:[NSString class]]) continue;
        NSString *low = [name lowercaseString];
        int rank = device_model_rank(low);

        if ([low isEqualToString:query_low] || [[ident lowercaseString] isEqualToString:query_low]) {
          exact = dt;
          break;
        }
        if ([low containsString:query_low] && rank > prefix_rank) {
          prefix = dt;
          prefix_rank = rank;
        }
        if (want_ipad && [low hasPrefix:@"ipad"] && rank > fallback_rank) {
          fallback = dt;
          fallback_rank = rank;
        } else if (!want_ipad && [low hasPrefix:@"iphone"] && ![low containsString:@"se"] && rank > fallback_rank) {
          fallback = dt;
          fallback_rank = rank;
        }
      }
    }
    NSDictionary *chosen = exact ? exact : (prefix ? prefix : fallback);
    if (!chosen) {
      pool_err(err_buf, err_cap, "no matching CoreSimulator device type for '%s'",
               requested_device ? requested_device : "iPhone");
      return false;
    }

    snprintf(pool->device_type_id, sizeof(pool->device_type_id), "%s",
             [(NSString *)chosen[@"identifier"] UTF8String]);
    snprintf(pool->device_name, sizeof(pool->device_name), "%s",
             [(NSString *)chosen[@"name"] UTF8String]);
    return true;
  }
}

static bool find_or_create_pooled_device(ApksimSimPool *pool, char *err_buf, size_t err_cap) {
  @autoreleasepool {
    const char *list_args[] = {"list", "-j", "devices", NULL};
    char *out = NULL;
    int rc = sim_pool_simctl(pool, list_args, 30000, &out);
    NSDictionary *json = (rc == 0) ? parse_json_dict(out) : nil;
    free(out);

    NSString *want_rt = [NSString stringWithUTF8String:pool->runtime_id];
    NSString *want_dt = [NSString stringWithUTF8String:pool->device_type_id];
    NSString *want_name = [NSString stringWithFormat:@"apksim-%s", pool->device_name];

    NSString *booted_udid = nil;
    NSString *shutdown_udid = nil;

    if (json && [json[@"devices"] isKindOfClass:[NSDictionary class]]) {
      NSDictionary *by_rt = json[@"devices"];
      NSArray *devs = by_rt[want_rt];
      if ([devs isKindOfClass:[NSArray class]]) {
        for (id item in devs) {
          if (![item isKindOfClass:[NSDictionary class]]) continue;
          NSDictionary *d = (NSDictionary *)item;
          NSNumber *avail = d[@"isAvailable"];
          if (avail && ![avail boolValue]) continue;
          NSString *dt = d[@"deviceTypeIdentifier"];
          NSString *name = d[@"name"];
          NSString *udid = d[@"udid"];
          NSString *state = d[@"state"];
          if (![udid isKindOfClass:[NSString class]]) continue;
          bool matches = ([dt isKindOfClass:[NSString class]] && [dt isEqualToString:want_dt]) ||
                         ([name isKindOfClass:[NSString class]] && [name isEqualToString:want_name]);
          if (!matches) continue;
          if ([state isKindOfClass:[NSString class]] && [state isEqualToString:@"Booted"]) {
            booted_udid = udid;
            break;
          }
          if (!shutdown_udid) shutdown_udid = udid;
        }
      }
    }

    if (booted_udid) {
      snprintf(pool->udid, sizeof(pool->udid), "%s", [booted_udid UTF8String]);
      return true;
    }

    if (shutdown_udid) {
      snprintf(pool->udid, sizeof(pool->udid), "%s", [shutdown_udid UTF8String]);
    } else {
      const char *create_args[] = {
          "create", [want_name UTF8String], pool->device_type_id, pool->runtime_id, NULL};
      char *create_out = NULL;
      rc = sim_pool_simctl(pool, create_args, 60000, &create_out);
      if (rc != 0 || !create_out || !create_out[0]) {
        pool_err(err_buf, err_cap, "simctl create failed: %s", create_out ? create_out : "unknown error");
        free(create_out);
        return false;
      }
      // Trim whitespace/newlines from created UDID.
      char *p = create_out;
      while (*p && isspace((unsigned char)*p)) p++;
      size_t l = strlen(p);
      while (l > 0 && isspace((unsigned char)p[l - 1])) p[--l] = '\0';
      snprintf(pool->udid, sizeof(pool->udid), "%s", p);
      free(create_out);
      if (pool->udid[0] == '\0') {
        pool_err(err_buf, err_cap, "simctl create returned empty UDID");
        return false;
      }
    }

    // Boot headlessly (never launches Simulator.app).
    const char *boot_args[] = {"boot", pool->udid, NULL};
    char *boot_out = NULL;
    rc = sim_pool_simctl(pool, boot_args, 90000, &boot_out);
    if (rc != 0 && (!boot_out || strstr(boot_out, "Unable to boot device in current state: Booted") == NULL)) {
      pool_err(err_buf, err_cap, "simctl boot %s failed: %s", pool->udid, boot_out ? boot_out : "");
      free(boot_out);
      return false;
    }
    free(boot_out);

    // Wait for simulator services to finish booting.
    const char *status_args[] = {"bootstatus", pool->udid, "-b", NULL};
    char *status_out = NULL;
    rc = sim_pool_simctl(pool, status_args, 120000, &status_out);
    free(status_out);
    if (rc != 0) {
      pool_err(err_buf, err_cap, "simulator %s failed to reach booted state", pool->udid);
      return false;
    }
    return true;
  }
}

static void attach_coresim_device(ApksimSimPool *pool) {
  @autoreleasepool {
    const char *paths[] = {
        "/Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulator",
        "/Applications/Xcode.app/Contents/Developer/Library/PrivateFrameworks/CoreSimulator.framework/CoreSimulator",
        NULL};
    for (int i = 0; paths[i]; i++) {
      pool->cs_dl = dlopen(paths[i], RTLD_LAZY | RTLD_GLOBAL);
      if (pool->cs_dl) break;
    }
    if (!pool->cs_dl) return;

    Class ctx_cls = NSClassFromString(@"SimServiceContext");
    if (!ctx_cls || ![ctx_cls respondsToSelector:@selector(sharedServiceContextForDeveloperDir:error:)]) {
      return;
    }

    // Resolve active developer directory via xcode-select -p (no shell).
    const char *xs_argv[] = {"/usr/bin/xcode-select", "-p", NULL};
    char *dev_dir_raw = NULL;
    NSString *dev_dir = @"/Applications/Xcode.app/Contents/Developer";
    if (apksim_spawn_exec(xs_argv, NULL, NULL, 10000, false, &dev_dir_raw, NULL) == 0 && dev_dir_raw) {
      char *p = dev_dir_raw;
      while (*p && isspace((unsigned char)*p)) p++;
      size_t l = strlen(p);
      while (l > 0 && isspace((unsigned char)p[l - 1])) p[--l] = '\0';
      if (l > 0) dev_dir = [NSString stringWithUTF8String:p];
    }
    free(dev_dir_raw);

    NSError *err = nil;
    id<ApksimSimServiceContextProto> ctx = [(id)ctx_cls sharedServiceContextForDeveloperDir:dev_dir error:&err];
    if (!ctx || ![ctx respondsToSelector:@selector(deviceSetWithPath:error:)]) return;

    NSString *set_path = [NSString stringWithUTF8String:pool->pool_dir];
    id<ApksimSimDeviceSetProto> dev_set = [ctx deviceSetWithPath:set_path error:&err];
    if (!dev_set || ![dev_set respondsToSelector:@selector(devicesByUDID)]) return;

    NSDictionary *by_udid = [dev_set devicesByUDID];
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:[NSString stringWithUTF8String:pool->udid]];
    id dev = uuid ? by_udid[uuid] : nil;
    if (!dev) dev = by_udid[[NSString stringWithUTF8String:pool->udid]];
    if (dev) {
      pool->sim_device_cf = CFBridgingRetain(dev);
    }
  }
}

ApksimSimPool *sim_pool_acquire(const ApksimSimPoolConfig *cfg, char *err_buf, size_t err_cap) {
  if (!cfg) return NULL;
  ApksimSimPool *pool = (ApksimSimPool *)calloc(1, sizeof(ApksimSimPool));
  if (!pool) {
    pool_err(err_buf, err_cap, "out of memory");
    return NULL;
  }

  const char *state = (cfg->state_dir && cfg->state_dir[0]) ? cfg->state_dir : "/tmp/apksim-state";
  snprintf(pool->pool_dir, sizeof(pool->pool_dir), "%s/ios/pool", state);
  if (mkdir_p_pool(pool->pool_dir, 0700) != 0) {
    pool_err(err_buf, err_cap, "cannot create CoreSimulator pool dir %s: %s", pool->pool_dir, strerror(errno));
    free(pool);
    return NULL;
  }

  if (cfg->net_proxy && cfg->net_proxy[0]) {
    snprintf(pool->net_proxy, sizeof(pool->net_proxy), "%s", cfg->net_proxy);
  }
  if (cfg->ca_cert_path && cfg->ca_cert_path[0]) {
    snprintf(pool->ca_cert_path, sizeof(pool->ca_cert_path), "%s", cfg->ca_cert_path);
  }

  if (!pick_runtime_and_devicetype(pool, cfg->device_name, err_buf, err_cap)) {
    free(pool);
    return NULL;
  }
  if (!find_or_create_pooled_device(pool, err_buf, err_cap)) {
    free(pool);
    return NULL;
  }

  attach_coresim_device(pool);

  if (pool->net_proxy[0] || pool->ca_cert_path[0]) {
    char net_err[256] = {0};
    if (!sim_pool_configure_network(pool, pool->net_proxy, pool->ca_cert_path, net_err, sizeof(net_err))) {
      fprintf(stderr, "[apksim] coresim network setup warning: %s\n", net_err);
      fflush(stderr);
    }
  }

  return pool;
}

bool sim_pool_configure_network(ApksimSimPool *pool,
                                const char *net_proxy,
                                const char *ca_cert_path,
                                char *err_buf,
                                size_t err_cap) {
  if (!pool) return false;
  if (net_proxy && net_proxy[0]) {
    snprintf(pool->net_proxy, sizeof(pool->net_proxy), "%s", net_proxy);
  }
  if (ca_cert_path && ca_cert_path[0]) {
    snprintf(pool->ca_cert_path, sizeof(pool->ca_cert_path), "%s", ca_cert_path);
    const char *kc_args[] = {"keychain", pool->udid, "add-root-cert", ca_cert_path, NULL};
    char *kc_out = NULL;
    int rc = sim_pool_simctl(pool, kc_args, 30000, &kc_out);
    if (rc != 0) {
      pool_err(err_buf, err_cap, "simctl keychain add-root-cert failed: %s", kc_out ? kc_out : "");
      free(kc_out);
      return false;
    }
    free(kc_out);
  }

  if (pool->net_proxy[0]) {
    // Parse HOST:PORT and write proxy keys into simulator's CFNetwork / GlobalPreferences
    // so both NSURLSession and CFNetwork clients route through StandaloneProxy.
    char host[256] = {0};
    int port = 0;
    const char *colon = strrchr(pool->net_proxy, ':');
    if (colon && colon > pool->net_proxy) {
      size_t hlen = (size_t)(colon - pool->net_proxy);
      if (hlen >= sizeof(host)) hlen = sizeof(host) - 1;
      memcpy(host, pool->net_proxy, hlen);
      host[hlen] = '\0';
      port = atoi(colon + 1);
    }
    if (host[0] && port > 0 && port <= 65535) {
      char port_str[16];
      snprintf(port_str, sizeof(port_str), "%d", port);
      const char *p_args[] = {
          "spawn", pool->udid, "defaults", "write", "-g", "CFNetworkHTTPProxy", host, NULL};
      char *out = NULL;
      (void)sim_pool_simctl(pool, p_args, 15000, &out);
      free(out);
      const char *p2_args[] = {
          "spawn", pool->udid, "defaults", "write", "-g", "CFNetworkHTTPProxyPort", "-int", port_str, NULL};
      out = NULL;
      (void)sim_pool_simctl(pool, p2_args, 15000, &out);
      free(out);
    }
  }
  return true;
}

bool sim_pool_install_app(ApksimSimPool *pool,
                          const char *app_bundle_path,
                          const char *bundle_id,
                          bool fresh,
                          char *err_buf,
                          size_t err_cap) {
  if (!pool || !app_bundle_path || !bundle_id) return false;
  if (fresh) {
    (void)sim_pool_terminate_app(pool, bundle_id);
    const char *un_args[] = {"uninstall", pool->udid, bundle_id, NULL};
    char *un_out = NULL;
    (void)sim_pool_simctl(pool, un_args, 30000, &un_out);
    free(un_out);
  }

  const char *in_args[] = {"install", pool->udid, app_bundle_path, NULL};
  char *in_out = NULL;
  int rc = sim_pool_simctl(pool, in_args, 120000, &in_out);
  if (rc != 0) {
    pool_err(err_buf, err_cap, "simctl install failed: %s", in_out ? in_out : "");
    free(in_out);
    return false;
  }
  free(in_out);
  return true;
}

bool sim_pool_launch_app(ApksimSimPool *pool,
                         const char *bundle_id,
                         const char *initial_url,
                         char *err_buf,
                         size_t err_cap) {
  if (!pool || !bundle_id) return false;

  // Build child environment passing SIMCTL_CHILD_* proxy vars and simulator helper dylib.
  char **env_list = NULL;
  size_t env_count = 0;
  char **orig_env = *_NSGetEnviron();
  while (orig_env && orig_env[env_count]) env_count++;
  env_list = (char **)calloc(env_count + 16, sizeof(char *));
  if (!env_list) {
    pool_err(err_buf, err_cap, "out of memory");
    return false;
  }
  size_t idx = 0;
  for (size_t i = 0; i < env_count; i++) {
    env_list[idx++] = strdup(orig_env[i]);
  }
  if (pool->net_proxy[0]) {
    char tmp[320];
    snprintf(tmp, sizeof(tmp), "SIMCTL_CHILD_http_proxy=http://%s", pool->net_proxy);
    env_list[idx++] = strdup(tmp);
    snprintf(tmp, sizeof(tmp), "SIMCTL_CHILD_https_proxy=http://%s", pool->net_proxy);
    env_list[idx++] = strdup(tmp);
    snprintf(tmp, sizeof(tmp), "SIMCTL_CHILD_HTTP_PROXY=http://%s", pool->net_proxy);
    env_list[idx++] = strdup(tmp);
    snprintf(tmp, sizeof(tmp), "SIMCTL_CHILD_HTTPS_PROXY=http://%s", pool->net_proxy);
    env_list[idx++] = strdup(tmp);
    snprintf(tmp, sizeof(tmp), "SIMCTL_CHILD_APKSIM_IOS_NET_PROXY=%s", pool->net_proxy);
    env_list[idx++] = strdup(tmp);
  }
  if (pool->ca_cert_path[0]) {
    char tmp[PATH_MAX + 64];
    snprintf(tmp, sizeof(tmp), "SIMCTL_CHILD_APKSIM_IOS_CA_CERT=%s", pool->ca_cert_path);
    env_list[idx++] = strdup(tmp);
  }

  // Locate libapksim_ios_sim_shim.dylib beside apksim-ios-coresim for in-process UIKit/SwiftUI
  // accessibility tree inspection and loopback --ios-net-proxy interception.
  char exe_path[PATH_MAX] = {0};
  uint32_t exe_sz = (uint32_t)sizeof(exe_path);
  pool->shim_port_file[0] = '\0';
  if (_NSGetExecutablePath(exe_path, &exe_sz) == 0) {
    char *slash = strrchr(exe_path, '/');
    if (slash) {
      *slash = '\0';
      char shim_path[PATH_MAX];
      snprintf(shim_path, sizeof(shim_path), "%s/libapksim_ios_sim_shim.dylib", exe_path);
      if (access(shim_path, R_OK) == 0) {
        snprintf(pool->shim_port_file, sizeof(pool->shim_port_file), "%s/shim-%s.port",
                 pool->pool_dir, pool->udid);
        (void)unlink(pool->shim_port_file);
        char env_dyld[PATH_MAX + 64];
        snprintf(env_dyld, sizeof(env_dyld), "SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=%s", shim_path);
        env_list[idx++] = strdup(env_dyld);
        env_list[idx++] = strdup("SIMCTL_CHILD_APKSIM_SIM_SHIM=1");
        char env_pf[PATH_MAX + 64];
        snprintf(env_pf, sizeof(env_pf), "SIMCTL_CHILD_APKSIM_SIM_PORT_FILE=%s", pool->shim_port_file);
        env_list[idx++] = strdup(env_pf);
      }
    }
  }
  env_list[idx] = NULL;

  const char *argv[] = {"/usr/bin/xcrun", "simctl", "--set", pool->pool_dir,
                        "launch", "--terminate-running-process", pool->udid, bundle_id, NULL};
  char *out = NULL;
  int rc = apksim_spawn_exec(argv, (const char *const *)env_list, NULL, 60000, true, &out, NULL);
  for (size_t i = 0; i < idx; i++) free(env_list[i]);
  free(env_list);

  if (rc != 0) {
    pool_err(err_buf, err_cap, "simctl launch %s failed: %s", bundle_id, out ? out : "");
    free(out);
    return false;
  }

  // Output format: "<bundle_id>: <pid>\n"
  atomic_store(&pool->app_pid, 0);
  if (out) {
    const char *colon = strchr(out, ':');
    if (colon) {
      long pid_val = strtol(colon + 1, NULL, 10);
      if (pid_val > 0) atomic_store(&pool->app_pid, (int)pid_val);
    }
    free(out);
  }

  if (initial_url && initial_url[0]) {
    const char *url_args[] = {"openurl", pool->udid, initial_url, NULL};
    char *uout = NULL;
    (void)sim_pool_simctl(pool, url_args, 20000, &uout);
    free(uout);
  }
  return true;
}

bool sim_pool_terminate_app(ApksimSimPool *pool, const char *bundle_id) {
  if (!pool || !bundle_id) return false;
  const char *args[] = {"terminate", pool->udid, bundle_id, NULL};
  char *out = NULL;
  int rc = sim_pool_simctl(pool, args, 15000, &out);
  free(out);
  atomic_store(&pool->app_pid, 0);
  return rc == 0;
}

bool sim_pool_app_container(const ApksimSimPool *pool,
                            const char *bundle_id,
                            char *out_path,
                            size_t out_cap) {
  if (!pool || !bundle_id || !out_path || out_cap == 0) return false;
  out_path[0] = '\0';
  const char *args[] = {"get_app_container", pool->udid, bundle_id, "data", NULL};
  char *out = NULL;
  int rc = sim_pool_simctl(pool, args, 15000, &out);
  if (rc != 0 || !out) {
    free(out);
    return false;
  }
  char *p = out;
  while (*p && isspace((unsigned char)*p)) p++;
  size_t l = strlen(p);
  while (l > 0 && isspace((unsigned char)p[l - 1])) p[--l] = '\0';
  snprintf(out_path, out_cap, "%s", p);
  free(out);
  return out_path[0] != '\0';
}

const char *sim_pool_dir(const ApksimSimPool *pool) { return pool ? pool->pool_dir : ""; }
const char *sim_pool_udid(const ApksimSimPool *pool) { return pool ? pool->udid : ""; }
const char *sim_pool_device_name(const ApksimSimPool *pool) { return pool ? pool->device_name : "iPhone"; }
const char *sim_pool_runtime_name(const ApksimSimPool *pool) { return pool ? pool->runtime_name : ""; }
pid_t sim_pool_app_pid(const ApksimSimPool *pool) { return pool ? (pid_t)atomic_load(&pool->app_pid) : 0; }
void sim_pool_set_app_pid(ApksimSimPool *pool, pid_t pid) {
  if (pool) atomic_store(&pool->app_pid, (int)pid);
}
int sim_pool_shim_port(const ApksimSimPool *pool) {
  if (!pool || !pool->shim_port_file[0]) return 0;
  FILE *f = fopen(pool->shim_port_file, "r");
  if (!f) return 0;
  int port = 0;
  if (fscanf(f, "%d", &port) != 1) port = 0;
  fclose(f);
  return (port > 0 && port <= 65535) ? port : 0;
}
void *sim_pool_sim_device(ApksimSimPool *pool) { return pool ? (void *)pool->sim_device_cf : NULL; }

void sim_pool_release(ApksimSimPool *pool, bool shutdown_sim) {
  if (!pool) return;
  if (shutdown_sim && pool->udid[0]) {
    const char *args[] = {"shutdown", pool->udid, NULL};
    char *out = NULL;
    (void)sim_pool_simctl(pool, args, 30000, &out);
    free(out);
  }
  if (pool->sim_device_cf) {
    CFRelease(pool->sim_device_cf);
    pool->sim_device_cf = NULL;
  }
  if (pool->cs_dl) {
    dlclose(pool->cs_dl);
    pool->cs_dl = NULL;
  }
  free(pool);
}
