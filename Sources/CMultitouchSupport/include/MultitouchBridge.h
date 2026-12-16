#ifndef TOUCHY_MULTITOUCH_BRIDGE_H
#define TOUCHY_MULTITOUCH_BRIDGE_H

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    float x;
    float y;
} TouchyMTPoint;

typedef struct {
    TouchyMTPoint position;
    TouchyMTPoint velocity;
} TouchyMTVector;

typedef enum {
    TouchyMTStateNotTracking   = 0,
    TouchyMTStateStartInRange  = 1,
    TouchyMTStateHoverInRange  = 2,
    TouchyMTStateMakeTouch     = 3,
    TouchyMTStateTouching      = 4,
    TouchyMTStateBreakTouch    = 5,
    TouchyMTStateLingerInRange = 6,
    TouchyMTStateOutOfRange    = 7
} TouchyMTState;

typedef struct {
    int32_t        frame;
    double         timestamp;
    int32_t        pathIndex;
    uint32_t       state;
    int32_t        fingerID;
    int32_t        handID;
    TouchyMTVector normalized;
    float          zTotal;
    int32_t        field9;
    float          angle;
    float          majorAxis;
    float          minorAxis;
    TouchyMTVector absoluteVector;
    int32_t        field14;
    int32_t        field15;
    float          zDensity;
} TouchyMTTouch;

typedef struct {
    uint64_t deviceID;
    bool     isBuiltIn;
    int32_t  surfaceWidth;   // hundredths of mm (e.g. 12194 = 121.94 mm)
    int32_t  surfaceHeight;  // hundredths of mm (e.g. 7408  =  74.08 mm)
} TouchyMTDeviceInfo;

typedef void (*TouchyMTFrameHandler)(
    const TouchyMTTouch * _Nullable touches,
    int32_t count,
    double timestamp,
    int32_t frame,
    void * _Nullable context
);

/// Returns true if MultitouchSupport private framework can be loaded dynamically.
bool touchy_mt_is_available(void);

/// Inspects the first built-in multitouch device without starting streaming.
bool touchy_mt_get_builtin_device_info(TouchyMTDeviceInfo * _Nonnull outInfo);

/// Starts streaming contact frames from the built-in trackpad(s).
/// Returns number of built-in devices started, or -1 on error.
int32_t touchy_mt_start_builtin(
    TouchyMTFrameHandler _Nonnull handler,
    void * _Nullable context,
    TouchyMTDeviceInfo * _Nullable outPrimaryInfo
);

/// Stops streaming contact frames and unregisters callbacks.
void touchy_mt_stop(void);

/// DisplayServices dynamic wrappers for built-in display brightness.
bool touchy_ds_is_available(void);
bool touchy_ds_can_change_brightness(CGDirectDisplayID displayID);
bool touchy_ds_get_brightness(CGDirectDisplayID displayID, float * _Nonnull outBrightness);
bool touchy_ds_set_brightness(CGDirectDisplayID displayID, float brightness);

#ifdef __cplusplus
}
#endif

#endif /* TOUCHY_MULTITOUCH_BRIDGE_H */
