#
# Copyright (C) 2012 The Android Open-Source Project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

# WARNING: Everything listed here will be built on ALL platforms,
# including x86, the emulator, and the SDK.  Modules must be uniquely
# named (liblights.tuna), and must build everywhere, or limit themselves
# to only building on ARM if they include assembly. Individual makefiles
# are responsible for having their own logic, for fine-grained control.

LOCAL_PATH := $(call my-dir)

ifeq ($(TARGET_DEVICE),suez)

ifneq ($(TARGET_SIMULATOR),true)
include $(call first-makefiles-under,$(LOCAL_PATH))
endif

# first-makefiles-under updates LOCAL_PATH as it descends into subtrees.
# my-dir may only be called before the first nested include on this Make
# version, so reset it to this known in-tree path explicitly.
LOCAL_PATH := device/amazon/suez

# The MTK Bluetooth vendor library links against the release NVRAM blob.
# The blob is installed by suez-vendor.mk as libnvram.so, but Make still
# needs a named module to produce the ABI TOC used while linking
# libbluetooth_mtk.  Keep this module uninstallable so ownership of the
# installed file remains with the generated proprietary vendor makefile.
include $(CLEAR_VARS)
LOCAL_MODULE := libnvram_vendor
LOCAL_MODULE_CLASS := SHARED_LIBRARIES
LOCAL_MODULE_SUFFIX := .so
LOCAL_SRC_FILES_32 := ../../../vendor/amazon/suez/proprietary/vendor/lib/libnvram.so
LOCAL_SRC_FILES_64 := ../../../vendor/amazon/suez/proprietary/vendor/lib64/libnvram.so
LOCAL_MULTILIB := both
LOCAL_PROPRIETARY_MODULE := true
LOCAL_UNINSTALLABLE_MODULE := true
# These release blobs are already stripped.  Re-stripping a multilib
# uninstallable prebuilt makes the 32-bit output overwrite the 64-bit link
# input on this legacy Make build.
LOCAL_STRIP_MODULE := false
# The vendor makefile installs this blob's legacy dependencies directly;
# they intentionally do not have Make modules of their own.
LOCAL_CHECK_ELF_FILES := false
include $(BUILD_PREBUILT)

include $(CLEAR_VARS)

FIRMWARE_SYMLINK := $(TARGET_OUT_ETC)/firmware
$(FIRMWARE_SYMLINK): $(LOCAL_INSTALLED_MODULE)
	@echo "firmware link: $@"
	@mkdir -p $(dir $@)
	@rm -rf $@
	$(hide) ln -sf /vendor/etc/firmware $@

ALL_DEFAULT_INSTALLED_MODULES += $(FIRMWARE_SYMLINK)

endif
