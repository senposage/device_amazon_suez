# Suez ROM: secure playback build notes

These notes apply to the current local Suez checkout, not the historical
manifest in the November 29 release directory. Keep the working camera, audio,
kernel, Magisk, Kernel Adiutor and graphics changes already in that checkout.

The secure HEVC proxy, ACodec and SurfaceFlinger changes are a set: build and
ship them together. The proxy checks the exact Karnak decoder and Suez AVC
decoder hashes at build time. The HWC client-target fence fix is in the
hardware/interfaces checkout. The diagnostic Magisk module is not part of the
ROM and should not be installed alongside a ROM that incorporates the fixes.

After a full build of target-files and otatools, use the existing release
packager. It requires QEMU user emulation, Android host tools, debugfs, and
the verified Magisk installer. On this machine the already verified graphics
set is available without the original Long OTA:

```sh
cd /home/legit-su/android-suez
export OUT_DIR=out-suez-camera-mic
# Keep test checkouts under artifacts out of Android makefile discovery.
touch artifacts/.find-ignore
# Apply or verify the Camera2 and plain-recovery platform fixes.
bash device/amazon/suez/tools/apply-pr1-platform.sh
source build/envsetup.sh
lunch lineage_suez-userdebug
m -j5 target-files-package otatools

device/amazon/suez/release/20261129-quiet/package-ota.sh \
  /absolute/path/to/generated-target-files.zip \
  /home/legit-su/android-suez/artifacts/suez-widevine-handoff-20261212/matched-graphics \
  /mnt/e/amonet-magisk-preinit-installer-v31.0-20261108.zip \
  /absolute/path/to/new-output.zip
```

The packager checks all four input graphics hashes before copying any of
them and independently verifies the final OTA. Do not distribute an OTA if
verification fails or is skipped. A boot test is still needed for the final
ROM; tested playback used a temporary instrumented module, while this build
uses the matching integrated source without transition tracing. The separate
USB-init experiment is retained in rootdir but is not included in the recipe.
Prime Video may still start video slightly after audio; protected PiP remains
unresolved.
