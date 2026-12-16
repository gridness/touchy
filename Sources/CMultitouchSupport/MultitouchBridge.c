#include "MultitouchBridge.h"
#include <dlfcn.h>
#include <os/lock.h>
#include <stdlib.h>

typedef void *MTDeviceRef;
typedef int (*MTContactCallbackFunction)(
    MTDeviceRef device,
    TouchyMTTouch *touches,
    int numTouches,
    double timestamp,
    int frame
);

typedef CFArrayRef (*MTDeviceCreateListFn)(void);
typedef bool (*MTDeviceIsBuiltInFn)(MTDeviceRef);
typedef int (*MTDeviceGetDeviceIDFn)(MTDeviceRef, uint64_t *);
typedef int (*MTDeviceGetSensorSurfaceDimensionsFn)(MTDeviceRef, int32_t *, int32_t *);
typedef void (*MTRegisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef void (*MTUnregisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef int (*MTDeviceStartFn)(MTDeviceRef, int);
typedef int (*MTDeviceStopFn)(MTDeviceRef);

typedef int (*DisplayServicesGetBrightnessFn)(CGDirectDisplayID, float *);
typedef int (*DisplayServicesSetBrightnessFn)(CGDirectDisplayID, float);
typedef bool (*DisplayServicesCanChangeBrightnessFn)(CGDirectDisplayID);

static struct {
    bool initialized;
    bool available;
    void *handle;
    MTDeviceCreateListFn createList;
    MTDeviceIsBuiltInFn isBuiltIn;
    MTDeviceGetDeviceIDFn getDeviceID;
    MTDeviceGetSensorSurfaceDimensionsFn getSurfaceDimensions;
    MTRegisterContactFrameCallbackFn registerCallback;
    MTUnregisterContactFrameCallbackFn unregisterCallback;
    MTDeviceStartFn startDevice;
    MTDeviceStopFn stopDevice;
} gMT = {0};

static struct {
    bool initialized;
    bool available;
    void *handle;
    DisplayServicesGetBrightnessFn getBrightness;
    DisplayServicesSetBrightnessFn setBrightness;
    DisplayServicesCanChangeBrightnessFn canChangeBrightness;
} gDS = {0};

static os_unfair_lock gLock = OS_UNFAIR_LOCK_INIT;
static TouchyMTFrameHandler gHandler = NULL;
static void *gContext = NULL;
static MTDeviceRef *gActiveDevices = NULL;
static int32_t gActiveDeviceCount = 0;

static void touchy_mt_init_locked(void) {
    if (gMT.initialized) {
        return;
    }
    gMT.initialized = true;
    gMT.handle = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
        RTLD_LAZY
    );
    if (!gMT.handle) {
        return;
    }

    gMT.createList = (MTDeviceCreateListFn)dlsym(gMT.handle, "MTDeviceCreateList");
    gMT.isBuiltIn = (MTDeviceIsBuiltInFn)dlsym(gMT.handle, "MTDeviceIsBuiltIn");
    gMT.getDeviceID = (MTDeviceGetDeviceIDFn)dlsym(gMT.handle, "MTDeviceGetDeviceID");
    gMT.getSurfaceDimensions = (MTDeviceGetSensorSurfaceDimensionsFn)dlsym(
        gMT.handle,
        "MTDeviceGetSensorSurfaceDimensions"
    );
    gMT.registerCallback = (MTRegisterContactFrameCallbackFn)dlsym(
        gMT.handle,
        "MTRegisterContactFrameCallback"
    );
    gMT.unregisterCallback = (MTUnregisterContactFrameCallbackFn)dlsym(
        gMT.handle,
        "MTUnregisterContactFrameCallback"
    );
    gMT.startDevice = (MTDeviceStartFn)dlsym(gMT.handle, "MTDeviceStart");
    gMT.stopDevice = (MTDeviceStopFn)dlsym(gMT.handle, "MTDeviceStop");

    gMT.available = (
        gMT.createList != NULL &&
        gMT.isBuiltIn != NULL &&
        gMT.registerCallback != NULL &&
        gMT.unregisterCallback != NULL &&
        gMT.startDevice != NULL &&
        gMT.stopDevice != NULL
    );
}

static void touchy_ds_init_locked(void) {
    if (gDS.initialized) {
        return;
    }
    gDS.initialized = true;
    gDS.handle = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
        RTLD_LAZY
    );
    if (!gDS.handle) {
        return;
    }

    gDS.getBrightness = (DisplayServicesGetBrightnessFn)dlsym(
        gDS.handle,
        "DisplayServicesGetBrightness"
    );
    gDS.setBrightness = (DisplayServicesSetBrightnessFn)dlsym(
        gDS.handle,
        "DisplayServicesSetBrightness"
    );
    gDS.canChangeBrightness = (DisplayServicesCanChangeBrightnessFn)dlsym(
        gDS.handle,
        "DisplayServicesCanChangeBrightness"
    );

    gDS.available = (gDS.getBrightness != NULL && gDS.setBrightness != NULL);
}

static int touchy_mt_internal_callback(
    MTDeviceRef device,
    TouchyMTTouch *touches,
    int numTouches,
    double timestamp,
    int frame
) {
    (void)device;
    os_unfair_lock_lock(&gLock);
    TouchyMTFrameHandler handler = gHandler;
    void *ctx = gContext;
    os_unfair_lock_unlock(&gLock);

    if (handler != NULL) {
        handler(touches, (int32_t)numTouches, timestamp, (int32_t)frame, ctx);
    }
    return 0;
}

static void touchy_mt_fill_info(MTDeviceRef dev, TouchyMTDeviceInfo *info) {
    info->deviceID = 0;
    info->isBuiltIn = gMT.isBuiltIn(dev);
    info->surfaceWidth = 0;
    info->surfaceHeight = 0;
    if (gMT.getDeviceID != NULL) {
        gMT.getDeviceID(dev, &info->deviceID);
    }
    if (gMT.getSurfaceDimensions != NULL) {
        gMT.getSurfaceDimensions(dev, &info->surfaceWidth, &info->surfaceHeight);
    }
}

bool touchy_mt_is_available(void) {
    os_unfair_lock_lock(&gLock);
    touchy_mt_init_locked();
    bool ok = gMT.available;
    os_unfair_lock_unlock(&gLock);
    return ok;
}

bool touchy_mt_get_builtin_device_info(TouchyMTDeviceInfo *outInfo) {
    os_unfair_lock_lock(&gLock);
    touchy_mt_init_locked();
    if (!gMT.available) {
        os_unfair_lock_unlock(&gLock);
        return false;
    }

    CFArrayRef list = gMT.createList();
    if (!list) {
        os_unfair_lock_unlock(&gLock);
        return false;
    }

    bool found = false;
    CFIndex count = CFArrayGetCount(list);
    for (CFIndex i = 0; i < count; i++) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        if (dev && gMT.isBuiltIn(dev)) {
            touchy_mt_fill_info(dev, outInfo);
            found = true;
            break;
        }
    }
    CFRelease(list);
    os_unfair_lock_unlock(&gLock);
    return found;
}

static void touchy_mt_stop_locked(void) {
    gHandler = NULL;
    gContext = NULL;
    if (gActiveDevices != NULL) {
        for (int32_t i = 0; i < gActiveDeviceCount; i++) {
            MTDeviceRef dev = gActiveDevices[i];
            if (dev != NULL) {
                gMT.unregisterCallback(dev, touchy_mt_internal_callback);
                gMT.stopDevice(dev);
                CFRelease(dev);
            }
        }
        free(gActiveDevices);
        gActiveDevices = NULL;
        gActiveDeviceCount = 0;
    }
}

int32_t touchy_mt_start_builtin(
    TouchyMTFrameHandler handler,
    void *context,
    TouchyMTDeviceInfo *outPrimaryInfo
) {
    os_unfair_lock_lock(&gLock);
    touchy_mt_init_locked();
    if (!gMT.available) {
        os_unfair_lock_unlock(&gLock);
        return -1;
    }

    touchy_mt_stop_locked();

    CFArrayRef list = gMT.createList();
    if (!list) {
        os_unfair_lock_unlock(&gLock);
        return -1;
    }

    CFIndex count = CFArrayGetCount(list);
    MTDeviceRef *started = NULL;
    int32_t startedCount = 0;

    if (count > 0) {
        started = (MTDeviceRef *)calloc((size_t)count, sizeof(MTDeviceRef));
    }

    gHandler = handler;
    gContext = context;

    for (CFIndex i = 0; i < count; i++) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        if (!dev || !gMT.isBuiltIn(dev)) {
            continue;
        }
        CFRetain(dev);
        gMT.registerCallback(dev, touchy_mt_internal_callback);
        int rc = gMT.startDevice(dev, 0);
        if (rc == 0) {
            if (startedCount == 0 && outPrimaryInfo != NULL) {
                touchy_mt_fill_info(dev, outPrimaryInfo);
            }
            started[startedCount++] = dev;
        } else {
            gMT.unregisterCallback(dev, touchy_mt_internal_callback);
            CFRelease(dev);
        }
    }

    CFRelease(list);

    if (startedCount == 0) {
        free(started);
        gHandler = NULL;
        gContext = NULL;
        os_unfair_lock_unlock(&gLock);
        return 0;
    }

    gActiveDevices = started;
    gActiveDeviceCount = startedCount;
    os_unfair_lock_unlock(&gLock);
    return startedCount;
}

void touchy_mt_stop(void) {
    os_unfair_lock_lock(&gLock);
    touchy_mt_stop_locked();
    os_unfair_lock_unlock(&gLock);
}

bool touchy_ds_is_available(void) {
    os_unfair_lock_lock(&gLock);
    touchy_ds_init_locked();
    bool ok = gDS.available;
    os_unfair_lock_unlock(&gLock);
    return ok;
}

bool touchy_ds_can_change_brightness(CGDirectDisplayID displayID) {
    os_unfair_lock_lock(&gLock);
    touchy_ds_init_locked();
    DisplayServicesCanChangeBrightnessFn fn = gDS.canChangeBrightness;
    os_unfair_lock_unlock(&gLock);
    if (!fn) {
        return true;
    }
    return fn(displayID);
}

bool touchy_ds_get_brightness(CGDirectDisplayID displayID, float *outBrightness) {
    os_unfair_lock_lock(&gLock);
    touchy_ds_init_locked();
    DisplayServicesGetBrightnessFn fn = gDS.getBrightness;
    os_unfair_lock_unlock(&gLock);
    if (!fn) {
        return false;
    }
    return fn(displayID, outBrightness) == 0;
}

bool touchy_ds_set_brightness(CGDirectDisplayID displayID, float brightness) {
    os_unfair_lock_lock(&gLock);
    touchy_ds_init_locked();
    DisplayServicesSetBrightnessFn fn = gDS.setBrightness;
    os_unfair_lock_unlock(&gLock);
    if (!fn) {
        return false;
    }
    return fn(displayID, brightness) == 0;
}
