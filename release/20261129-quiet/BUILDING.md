# Suez November 29, 2026 graphics and camera release

This snapshot records the LineageOS 18.1 / Android 11 sources used for the graphics and camera release. The manifest pins the platform and toolchain revisions. It points to the release device and kernel commits. The [platform patch index](platform/bases.tsv) records the exact preimage commit for each modified platform project.

## Source setup

From an empty Android build directory, with the Android build prerequisites and a current Repo launcher installed, run the following.

```sh
repo init -u https://github.com/senposage/device_amazon_suez.git \
  -b codex/suez-18.1-quiet-20261129 \
  -m release/20261129-quiet/manifest.xml
repo sync -c
bash device/amazon/suez/release/20261129-quiet/apply-platform-patches.sh
```

The patch script checks every project revision and patch before changing the checkout. The patch set carries the release changes for Soong, AudioFlinger, native graphics and sensors, HAL interfaces, Camera2, Gallery2, NetworkStack, Keymaster, libhidl, and the Lineage kernel build rules.

The original build used the manifest's Linaro project and SDK tools. Provide the legacy clang prebuilt with compatible host ncurses and tinfo libraries if your host requires them. Keep host library links local to the checkout.

## Vendor and packaging inputs

- **Long's August 10, 2026 full OTA** named `lineage-18.1-20260810-UNOFFICIAL-suez.zip`. SHA-256 is `cd826540bbf9bf7fc248596c319b82b07d08311f1fb94d13ac7c882a1bf083fd`. It supplies the baseline proprietary components and the four matched graphics libraries used in the final OTA.
- **Fire OS 5.3.7.3 for Suez** supplies the 32-bit camera stack. The camera entries in `proprietary-files.txt` identify the required files. Combine the expanded Long system and the original Fire OS camera files into an extraction tree before running `device/amazon/suez/extract-files.sh <expanded-tree>`. The extraction script generates the vendor makefiles and runs the hash-checked camera and gralloc compatibility patches.
- **Suez Magisk v31.0 installer input** named `amonet-magisk-preinit-installer-v31.0-20261108.zip`. SHA-256 is `c5747d58c9f5a8022db49f83ed6abcc1c17e94d6e4fcef5ce16175f1fafa8697`. The packager uses its Magisk payload. The `tools/` directory contains the integration source and verification. [Upstream Magisk v31.0](https://github.com/topjohnwu/Magisk/tree/v31.0)
- The November 29 APK update is built from the [Kernel Adiutor Suez branch](https://github.com/senposage/KernelAdiutor/tree/09b08a623fe62d5f8860b8320514be83baf4d001). The device tree bundles this voltage-first build. The APK SHA-256 is 74a578e7f6fafe31192bd054fe6c866bc5664b3fde25f540a0ace8da1af98fe6.

## Build and package

```sh
export OUT_DIR=out-suez
source build/envsetup.sh
lunch lineage_suez-userdebug
m -j5 target-files-package otatools

device/amazon/suez/release/20261129-quiet/package-ota.sh \
  /absolute/path/to/generated-target-files.zip \
  /absolute/path/to/lineage-18.1-20260810-UNOFFICIAL-suez.zip \
  /absolute/path/to/amonet-magisk-preinit-installer-v31.0-20261108.zip \
  /absolute/path/to/output.zip
```

Packaging requires an ARM64 QEMU user emulator, the Android host tools and JDK, Python 3, and host `debugfs`. The package script stages both ABIs of `libui` and `libhwui` from the Long OTA, rebuilds the system image, patches a regular boot-image file with Magisk, and signs the finished OTA. It verifies all four library hashes from the final ZIP. The output uses the existing Suez TWRP OTA path. Proprietary binaries require the original inputs above.


## Changes in this release

- Finish PowerVR initialization before init starts the graphics HALs and SurfaceFlinger.
- Stop both PowerVR gralloc workers when their pipe reaches EOF.
- Default camera-provider and IMGSRV logging to errors. Set the debug.suez.camera.verbose property and restart the camera provider to enable its debug output.
- Quiet routine kernel logging from the camera sensors, connectivity, bandwidth monitor, and inactive hang detector.
- Bundle Kernel Adiutor with voltage-first apply on boot.

The validated file is `lineage-18.1-20261129-UNOFFICIAL-suez-graphics-camera-quiet.zip`. Its SHA-256 is `03d9d884f15eb36230ff694c28833f0a368b4051ce16e59b41d14db2cc9b60d9`.
