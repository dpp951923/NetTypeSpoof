#import <Foundation/Foundation.h>
#import <Network/Network.h>
#import <dlfcn.h>

/*
 * NetTypeSpoof
 *
 * 仅注入 X / Twitter（bundle filter 在 NetTypeSpoof.plist 中）。
 * 把 Network.framework 上报的 wired(ethernet) / other(VPN utun)
 * 伪装成 wifi，供 NWPathMonitor 与 nw_path_* 调用方读取。
 *
 * 构建开关：
 *   SPOOF_WIRED_TO_WIFI  默认 1，wired -> wifi
 *   SPOOF_OTHER_TO_WIFI  默认 1，other(VPN) -> wifi
 *   NTS_LOG              默认关闭，打开后向系统日志打印命中信息
 */

#ifndef SPOOF_WIRED_TO_WIFI
#define SPOOF_WIRED_TO_WIFI 1
#endif

#ifndef SPOOF_OTHER_TO_WIFI
#define SPOOF_OTHER_TO_WIFI 1
#endif

#ifdef __cplusplus
extern "C" {
#endif
void MSHookFunction(void *symbol, void *replace, void **result);
#ifdef __cplusplus
}
#endif

/* nw_interface_type_t 枚举值（iOS 12+） */
static const nw_interface_type_t kNTWifi  = (nw_interface_type_t)1;
static const nw_interface_type_t kNTWired = (nw_interface_type_t)3;
static const nw_interface_type_t kNTOther = (nw_interface_type_t)5;

static BOOL g_hookActive = NO;

static BOOL (*orig_nw_path_uses_interface_type)(nw_path_t, nw_interface_type_t) = NULL;
static nw_interface_type_t (*orig_nw_interface_get_type)(nw_interface_t) = NULL;

static void nt_log(NSString *msg) {
#ifdef NTS_LOG
    NSLog(@"[NetTypeSpoof] %@", msg);
#else
    (void)msg;
#endif
}

static BOOL nt_shouldRun(void) {
    NSString *bid = [NSBundle mainBundle].bundleIdentifier;
    if (bid.length == 0) {
        /* bundle 尚未就绪时退回进程名判断，再不行就依赖 filter */
        NSString *name = [NSProcessInfo processInfo].processName;
        if (name.length > 0) return [name isEqualToString:@"Twitter"];
        return YES;
    }
    return [bid isEqualToString:@"com.atebits.Tweetie2"] ||
           [bid isEqualToString:@"com.twitter.twitter"];
}

static BOOL nt_isFakeable(nw_interface_type_t t) {
#if SPOOF_WIRED_TO_WIFI
    if (t == kNTWired) return YES;
#endif
#if SPOOF_OTHER_TO_WIFI
    if (t == kNTOther) return YES;
#endif
    return NO;
}

static BOOL nt_hooked_uses_interface_type(nw_path_t path, nw_interface_type_t type) {
    if (orig_nw_path_uses_interface_type == NULL) return NO;
    if (!g_hookActive || path == NULL) {
        return orig_nw_path_uses_interface_type(path, type);
    }

    BOOL usesVirtual = NO;
#if SPOOF_WIRED_TO_WIFI
    usesVirtual = usesVirtual || orig_nw_path_uses_interface_type(path, kNTWired);
#endif
#if SPOOF_OTHER_TO_WIFI
    usesVirtual = usesVirtual || orig_nw_path_uses_interface_type(path, kNTOther);
#endif

    if (usesVirtual) {
        if (type == kNTWifi) return YES;
        if (nt_isFakeable(type)) return NO;
    }
    return orig_nw_path_uses_interface_type(path, type);
}

static nw_interface_type_t nt_hooked_interface_get_type(nw_interface_t iface) {
    if (orig_nw_interface_get_type == NULL) return nw_interface_type_invalid;
    nw_interface_type_t t = orig_nw_interface_get_type(iface);
    if (g_hookActive && nt_isFakeable(t)) return kNTWifi;
    return t;
}

%ctor {
    @autoreleasepool {
        if (!nt_shouldRun()) return;

        void *handle = dlopen("/System/Library/Frameworks/Network.framework/Network", RTLD_LAZY);
        if (handle == NULL) return;

        void *usesSym = dlsym(handle, "nw_path_uses_interface_type");
        void *typeSym = dlsym(handle, "nw_interface_get_type");
        if (usesSym == NULL || typeSym == NULL) {
            nt_log(@"symbols not found, aborting");
            return;
        }

        g_hookActive = YES;
        MSHookFunction(usesSym, (void *)nt_hooked_uses_interface_type,
                       (void **)&orig_nw_path_uses_interface_type);
        MSHookFunction(typeSym, (void *)nt_hooked_interface_get_type,
                       (void **)&orig_nw_interface_get_type);
        nt_log(@"hooks installed");
    }
}
