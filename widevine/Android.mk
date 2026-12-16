LOCAL_PATH := $(call my-dir)

# The AVC accounting workaround uses private fields in this exact vendor blob.
SUEZ_VDEC_SHA256 := $(shell sha256sum $(LOCAL_PATH)/../prebuilts/widevine/libsuez_vdec_original.so | cut -d' ' -f1)
ifneq ($(SUEZ_VDEC_SHA256),82816d235f98e6fada4fde63897cf8651df4db3d1e517fdc8f508e1524540817)
$(error Unexpected Suez AVC decoder; revalidate the buffer-accounting workaround)
endif

include $(CLEAR_VARS)
LOCAL_MODULE := libMtkOmxVdecEx
LOCAL_SRC_FILES := decoder_proxy.c
LOCAL_C_INCLUDES := frameworks/native/headers/media_plugin/media/openmax
LOCAL_SHARED_LIBRARIES := liblog libdl
LOCAL_MULTILIB := 32
LOCAL_VENDOR_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libsuez_decoder_compat
LOCAL_SRC_FILES := decoder_compat.c
LOCAL_SHARED_LIBRARIES := liblog libdl
LOCAL_MULTILIB := 32
LOCAL_VENDOR_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libsuez_drm_compat
LOCAL_SRC_FILES := drm_compat.c
LOCAL_C_INCLUDES := kernel/amazon/suez/drivers/staging/android/uapi kernel/amazon/suez/drivers/staging/android/ion/mtk
LOCAL_SHARED_LIBRARIES := liblog libdl
LOCAL_MULTILIB := 32
LOCAL_VENDOR_MODULE := true
include $(BUILD_SHARED_LIBRARY)
