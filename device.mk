DEVICE := device/amazon/suez
VENDOR := vendor/amazon/suez

# extract_utils.sh's setup_vendor registers PRODUCT_SOONG_NAMESPACES as
# vendor/amazon/ in suez-vendor.mk, but the soong_namespace{} it generates
# actually lives at vendor/amazon/suez/Android.bp, one level deeper. Without
# this, Make-side modules (e.g. libbluetooth_mtk) can't resolve prebuilt
# Soong modules declared under vendor/amazon/suez (e.g. libnvram).
PRODUCT_SOONG_NAMESPACES += $(VENDOR)

# Device overlay
DEVICE_PACKAGE_OVERLAYS += $(DEVICE)/overlay

# liboemcrypto.so's TEEClientFactory checks a property (via property_get)
# to decide which MTK TEE backend to use before ever touching /dev/trustzone;
# without it, Widevine silently reports "No tee" and falls back to L3,
# regardless of the kernel actually having a working in-house TEE
# (CONFIG_MTK_IN_HOUSE_TEE_SUPPORT=y) and the Modular DRM TA being present.
# The exact property name differs by liboemcrypto.so build: karnak's newer
# (Treble-era) copy checks "ro.vendor.mtk_in_house_tee_support", while
# suez's own native (pre-Treble) copy checks the property_get() call site
# disassembled directly out of createTEEClient() -- it uses the bare,
# unprefixed name "mtk_in_house_tee_support" with no "ro." or "vendor."
# at all (confirmed by resolving the PC-relative literal it loads before
# calling property_get(), which points straight at that exact string in
# .rodata). All three are harmless to set regardless of which library
# ends up in use.
PRODUCT_PROPERTY_OVERRIDES += \
    ro.vendor.mtk_in_house_tee_support=true \
    ro.mtk_in_house_tee_support=true \
    mtk_in_house_tee_support=true

$(call inherit-product, $(SRC_TARGET_DIR)/product/languages_full.mk)

# Device uses high-density artwork where available
PRODUCT_AAPT_CONFIG := normal mdpi
PRODUCT_AAPT_PREF_CONFIG := mdpi

# BootAnimation
TARGET_SCREEN_WIDTH := 1200
TARGET_SCREEN_HEIGHT := 1920

# Permissions
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.bluetooth_le.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.bluetooth_le.xml \
    frameworks/native/data/etc/android.hardware.bluetooth.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.bluetooth.xml \
    frameworks/native/data/etc/android.hardware.camera.front.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.front.xml \
    frameworks/native/data/etc/android.hardware.camera.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.xml \
    frameworks/native/data/etc/android.hardware.sensor.accelerometer.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.accelerometer.xml \
    frameworks/native/data/etc/android.hardware.sensor.light.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.light.xml \
    frameworks/native/data/etc/android.hardware.touchscreen.multitouch.jazzhand.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.touchscreen.multitouch.jazzhand.xml \
    frameworks/native/data/etc/android.hardware.usb.accessory.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.accessory.xml \
    frameworks/native/data/etc/android.hardware.usb.host.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.host.xml \
    frameworks/native/data/etc/android.hardware.wifi.direct.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.direct.xml \
    frameworks/native/data/etc/android.hardware.wifi.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.xml \
    frameworks/native/data/etc/android.software.sip.voip.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.sip.voip.xml \
    frameworks/native/data/etc/android.hardware.opengles.aep.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.opengles.aep.xml \
    frameworks/native/data/etc/tablet_core_hardware.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/tablet_core_hardware.xml

# Init
PRODUCT_PACKAGES += \
    fix-symlinks.sh \
    fstab.mt8173 \
    init.mt8173.rc \
    init.mt8173.usb.rc \
    ueventd.mt8173.rc \
    rgx.fw \
    md32_d.bin \
    md32_p.bin

# Audio
PRODUCT_PACKAGES += \
    audio.r_submix.mt8163 \
    audio.usb.default \
    audio.a2dp.default \
    audio_policy.stub \
    audio.r_submix.default \
    libaudio-resampler \
    libaudioroute \
    libaudiospdif \
    libtinyalsa \
    libalsautils \
    libtinycompress \
    libtinyxml \
    tinymix \
    tinypcminfo \
    tinycap \
    tinyplay

PRODUCT_COPY_FILES += \
    $(DEVICE)/audio/mixer_paths.xml:system/etc/mixer_paths.xml \
    $(DEVICE)/audio/audio_policy.conf:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy.conf \
    $(DEVICE)/audio/audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_configuration.xml

# Modern audio policy ENGINE config (product strategies + volume groups with
# explicit indexMin/indexMax), adapted from the AOSP enginedefault "phone"
# example. This is read by engineConfig::parse() BEFORE the legacy
# audio_policy_configuration.xml volume fallback above, and avoids a real bug
# in that legacy path: AudioPolicyManager::initStreamVolume() silently
# no-ops whenever indexMin/indexMax is negative, and the legacy volume-file
# parser always assigns -1/-1 for standard streams (a "let AudioService set
# the real range later" convention that never actually gets reconciled here),
# leaving every volume group's native range stuck at 0/0 and volume
# adjustment permanently broken. With this present, the engine config parses
# successfully and legacy parsing (and its -1/-1 bug) is never reached.
PRODUCT_COPY_FILES += \
    $(DEVICE)/audio/audio_policy_engine_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_configuration.xml \
    $(DEVICE)/audio/audio_policy_engine_product_strategies.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_product_strategies.xml \
    $(DEVICE)/audio/audio_policy_engine_stream_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_stream_volumes.xml \
    $(DEVICE)/audio/audio_policy_engine_default_stream_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_default_stream_volumes.xml

PRODUCT_COPY_FILES += \
    $(TOPDIR)frameworks/av/services/audiopolicy/config/a2dp_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/a2dp_audio_policy_configuration.xml \
    $(TOPDIR)frameworks/av/services/audiopolicy/config/audio_policy_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_volumes.xml \
    $(TOPDIR)frameworks/av/services/audiopolicy/config/default_volume_tables.xml:$(TARGET_COPY_OUT_VENDOR)/etc/default_volume_tables.xml \
    $(TOPDIR)frameworks/av/services/audiopolicy/config/r_submix_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/r_submix_audio_policy_configuration.xml \
    $(TOPDIR)frameworks/av/services/audiopolicy/config/usb_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/usb_audio_policy_configuration.xml

# Bluetooth
PRODUCT_PACKAGES += \
    libbt-vendor \
    libbluetooth_mtk

# Bromite Webview
PRODUCT_PACKAGES += \
    bromite-webview

# The device-tree PR requires both platform changes. Do not silently build
# a ROM that advertises the fixes without including them.
ifneq ($(shell grep -Fq 'boolean useCaptureModule = false;' packages/apps/Camera2/src/com/android/camera/one/config/OneCameraFeatureConfigCreator.java 2>/dev/null && echo yes),yes)
$(error Apply patches/suez-pr1 using device/amazon/suez/tools/apply-pr1-platform.sh before building)
endif
ifneq ($(shell grep -Fq 'Suez: rebooting to recovery without writing the BCB' system/core/init/reboot.cpp 2>/dev/null && echo yes),yes)
$(error Apply patches/suez-pr1 using device/amazon/suez/tools/apply-pr1-platform.sh before building)
endif

# Camera
PRODUCT_COPY_FILES += \
    $(DEVICE)/rootdir/etc/init.suez.camera-video.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.suez.camera-video.rc

# DRM
PRODUCT_PACKAGES += \
    libdrm

# Graphics
PRODUCT_PACKAGES += \
    libion \
    libunwind

# Headphones
PRODUCT_PACKAGES += \
    audiofix

# Media
PRODUCT_PACKAGES += \
    libnbaio_mono

PRODUCT_COPY_FILES += \
    $(DEVICE)/media/media_codecs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs.xml \
    $(DEVICE)/media/media_codecs_performance.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_performance.xml \
    $(DEVICE)/media/media_codecs_mediatek_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_mediatek_audio.xml \
    $(DEVICE)/media/media_codecs_mediatek_video.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_mediatek_video.xml \
    $(DEVICE)/media/media_profiles.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_profiles_V1_0.xml \
    $(DEVICE)/media/mtk_omx_core.cfg:system/etc/mtk_omx_core.cfg

PRODUCT_COPY_FILES += \
    frameworks/av/media/libstagefright/data/media_codecs_google_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_audio.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_telephony.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_telephony.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_video_le.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_video_le.xml

# Mediatek build
MTK_PROJECT_NAME := $(DEVICE)/ProjectConfig.mk

# network
PRODUCT_PACKAGES += \
    netd
    
# IPv6 tethering
PRODUCT_PACKAGES += \
    ebtables \
    ethertypes

# Sensors
PRODUCT_PACKAGES += \
    libsensorndkbridge

# Shims
PRODUCT_PACKAGES += \
    libshim_lab126 \
    libshim_atomic \
    libshim_ui \
    libshim_gui \
    libshim_crypto \
    libshim_binder \
    libshim_media \
    libshim_sensor \
    libshim_xlog \
    libshim_camera \
    libshim_camera_ui \
    libshim_audio \
    libshim_aeabi

# Wifi
PRODUCT_PACKAGES += \
    libwpa_client \
    hostapd \
    hostapd_cli \
    libwifi-hal-mt66xx \
    wpa_supplicant \

PRODUCT_COPY_FILES += \
    $(DEVICE)/wifi/wpa_supplicant.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/wpa_supplicant.conf \
    $(DEVICE)/wifi/p2p_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/p2p_supplicant_overlay.conf \
    $(DEVICE)/wifi/wpa_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/wpa_supplicant_overlay.conf

# EXFat
WITH_EXFAT := true

# PROP Overrides
PRODUCT_BUILD_PROP_OVERRIDES += BUILD_UTC_DATE=0

# HIDL
-include $(DEVICE)/hidl.mk

# Seccomp
PRODUCT_COPY_FILES += \
    $(DEVICE)/seccomp/mediacodec-seccomp.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/mediacodec.policy \
    $(DEVICE)/seccomp/mediaswcodec-seccomp.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/mediaswcodec.policy \
    $(DEVICE)/seccomp/mediaextractor-seccomp.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/mediaextractor.policy

# call dalvik heap config
$(call inherit-product, frameworks/native/build/tablet-7in-hdpi-1024-dalvik-heap.mk)

# Suez-specific Kernel Auditor build with the matched DVFS controls.
PRODUCT_PACKAGES += \
    KernelAuditor

# call hwui memory config
$(call inherit-product-if-exists, frameworks/native/build/phone-xxhdpi-2048-hwui-memory.mk)

# Get non-open-source specific aspects
$(call inherit-product-if-exists, $(VENDOR)/suez-vendor.mk)

# system partition is nearly full (~10% free) with no room to grow (the
# BOARD_SYSTEMIMAGE_PARTITION_SIZE already equals the physical partition
# size, confirmed via `blockdev --getsize64`), so drop packages added by
# the inherited common_mobile.mk that aren't essential, to make room for
# gapps: Backgrounds (wallpaper collection, ~16MB) and Eleven (music
# player, ~7MB, redundant with any gapps-provided music app).
PRODUCT_PACKAGES := $(filter-out Backgrounds Eleven,$(PRODUCT_PACKAGES))

# Suez secure AVC compatibility: keep the original decoder for all other codecs.
PRODUCT_PACKAGES += libMtkOmxVdecEx libsuez_decoder_compat libsuez_drm_compat
PRODUCT_COPY_FILES += \
    $(DEVICE)/prebuilts/widevine/libsuez_vdec_original.so:$(TARGET_COPY_OUT_VENDOR)/lib/libsuez_vdec_original.so \
    $(DEVICE)/prebuilts/widevine/libsuez_wv_karnak.so:$(TARGET_COPY_OUT_VENDOR)/lib/libsuez_wv_karnak.so
