# Audio
# android.hardware.audio.effect@2.0-service is not a real build target --
# this HAL only ships a passthrough-style -impl library (see manifest.xml
# for the matching transport fix), no upstream AOSP variant has a
# standalone service binary for it either.
PRODUCT_PACKAGES += \
	android.hardware.audio@2.0-impl \
    android.hardware.audio@2.0-service \
    android.hardware.audio.effect@2.0-impl \

# Audio effect bundle libraries: suez's own proprietary copies of these
# (previously PRODUCT_COPY_FILES in suez-vendor.mk) are a mismatched/older
# ABI against this AOSP 11 effects framework -- default media playback's
# automatic Equalizer effect (part of libbundlewrapper's Bundle) failed
# SET_CONFIG with EINVAL against the proprietary copy, which cascaded into
# AudioFlinger's createEffect() (IAudioFlinger transaction 41) never
# completing and its own TimeCheck watchdog aborting audioserver every
# ~15s -- tearing down every AudioTrack and stalling video playback since
# apps sync to the audio clock. All of these have real matching AOSP
# source (frameworks/av/media/libeffects/*); build from source instead of
# copying the mismatched prebuilts. libldnhncr.so (MediaTek's own loudness
# enhancer, no AOSP equivalent) stays a proprietary copy in suez-vendor.mk.
PRODUCT_PACKAGES += \
    libbundlewrapper \
    libreverbwrapper \
    libdownmix \
    libvisualizer \
    libaudiopreprocessing \
    libeffectproxy

# Bluetooth
PRODUCT_PACKAGES += \
    android.hardware.bluetooth@1.0-impl-mediatek \
    android.hardware.bluetooth@1.0-service-mediatek

# Camera
PRODUCT_PACKAGES += \
    android.hardware.camera.provider@2.4-impl \
    android.hardware.camera.provider@2.4-service.suez

# Configstore
PRODUCT_PACKAGES += \
    android.hardware.configstore@1.1-service

# DRM
# android.hardware.drm@1.1-service.clearkey/widevine were never real build
# targets in this tree -- android.hardware.drm@1.0-service is the one
# generic HAL that loads whichever vendor mediadrm plugin matches the
# requested scheme, see manifest.xml for the matching fix.
PRODUCT_PACKAGES += \
    android.hardware.drm@1.0-impl \
    android.hardware.drm@1.0-service

# Gatekeeper
PRODUCT_PACKAGES += android.hardware.gatekeeper@1.0-service.software

# Graphics
PRODUCT_PACKAGES += \
    android.hardware.graphics.allocator@2.0-impl \
    android.hardware.graphics.allocator@2.0-service \
    android.hardware.graphics.composer@2.1-impl \
    android.hardware.graphics.composer@2.1-service \
    android.hardware.graphics.mapper@2.0-impl \
    android.hardware.memtrack@1.0-impl \
    android.hardware.memtrack@1.0-service

# Health HAL
PRODUCT_PACKAGES += \
    android.hardware.health@2.0-service \
    android.hardware.health@2.0-service.override

# Keymaster
PRODUCT_PACKAGES += \
    android.hardware.keymaster@3.0-impl \
    android.hardware.keymaster@3.0-service

# Lights
PRODUCT_PACKAGES += \
    android.hardware.light@2.0-service.aw2013

# Livedisplay
PRODUCT_PACKAGES += \
    vendor.lineage.livedisplay@2.0-service-mediatek

# Netutils
PRODUCT_PACKAGES += \
    android.system.net.netd@1.0 \
    netutils-wrapper-1.0

# Power
PRODUCT_PACKAGES += \
    android.hardware.power@1.0-service \
    android.hardware.power@1.0-impl

# RenderScript
PRODUCT_PACKAGES += \
    android.hardware.renderscript@1.0-impl

# Sensors
PRODUCT_PACKAGES += \
    android.hardware.sensors@1.0-impl-mediatek \
    android.hardware.sensors@1.0-service-mediatek

# Trust
PRODUCT_PACKAGES += \
    vendor.lineage.trust@1.0-service
   
# USB
PRODUCT_PACKAGES += \
    android.hardware.usb@1.0-service.basic
    
# WiFi
PRODUCT_PACKAGES += \
    android.hardware.wifi@1.0-service
