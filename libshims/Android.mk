LOCAL_PATH := $(call my-dir)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := lab126.cpp
LOCAL_MODULE := libshim_lab126
LOCAL_SHARED_LIBRARIES := liblog
LOCAL_CFLAGS := -Wno-format-security -Wno-unused-parameter
LOCAL_MODULE_TAGS := optional
# Must install to /system (not /vendor): this shims /system/lib(64)/liblog.so
# itself (see device/amazon/suez/shims.mk), and APEX-bundled binaries resolve
# liblog's dependencies through the "system" linker namespace, which does not
# see /vendor. Installing this as a proprietary/vendor module made it
# invisible to that namespace, causing every APEX binary linked against
# liblog (mediaswcodec, statsd, ...) to fail to link at boot.
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := atomic.cpp
LOCAL_MODULE := libshim_atomic
LOCAL_SHARED_LIBRARIES := libutilscallstack
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := ui.cpp
LOCAL_MODULE := libshim_ui
LOCAL_SHARED_LIBRARIES := libui
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := gui.cpp
LOCAL_MODULE := libshim_gui
LOCAL_SHARED_LIBRARIES := libgui
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := crypto.cpp
LOCAL_MODULE := libshim_crypto
LOCAL_SHARED_LIBRARIES := libcrypto
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := binder.cpp
LOCAL_MODULE := libshim_binder
LOCAL_SHARED_LIBRARIES := libbinder
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := media.cpp
LOCAL_MODULE := libshim_media
LOCAL_SHARED_LIBRARIES := libmedia libutils
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := sensor.cpp
LOCAL_MODULE := libshim_sensor
LOCAL_SHARED_LIBRARIES := libsensor libutils
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_CFLAGS += $(LIBLOG_CFLAGS)
LOCAL_MODULE := libshim_xlog
LOCAL_SRC_FILES := xlog.c
LOCAL_C_INCLUDES += system/core/include/
LOCAL_SHARED_LIBRARIES := libcutils liblog libutils libbinder
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libshim_camera
LOCAL_SRC_FILES := camera.cpp
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_MODULE := libshim_camera_ui
LOCAL_SRC_FILES := camera_ui.cpp
LOCAL_SHARED_LIBRARIES := libui
LOCAL_MULTILIB := 32
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := aeabi.c
LOCAL_MODULE := libshim_aeabi
LOCAL_MODULE_TAGS := optional
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)

include $(CLEAR_VARS)
LOCAL_SRC_FILES := audio/libaudio_shim.c
LOCAL_LDLIBS += -ldl
LOCAL_C_INCLUDES += external/tinyalsa/include system/core/include/cutils
LOCAL_SHARED_LIBRARIES := liblog libtinyalsa
LOCAL_MODULE := libshim_audio
LOCAL_MODULE_TAGS := optional
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_PROPRIETARY_MODULE := true
include $(BUILD_SHARED_LIBRARY)
