LOCAL_PATH := $(call my-dir)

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
