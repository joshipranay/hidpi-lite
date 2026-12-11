#import "PrivateShim.h"
#import <dlfcn.h>

typedef int32_t (*SLSSetDisplayColorSpaceFn)(CGDirectDisplayID, CGColorSpaceRef);

int32_t HDLSetDisplayColorSpace(CGDirectDisplayID display, CGColorSpaceRef space) {
    static SLSSetDisplayColorSpaceFn fn = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);
        if (h) fn = (SLSSetDisplayColorSpaceFn)dlsym(h, "SLSSetDisplayColorSpace");
    });
    return fn ? fn(display, space) : -1;
}
