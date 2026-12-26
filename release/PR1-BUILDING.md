# Camera and recovery changes

Before building Suez after merging PR 1, from the Android source root run:

```sh
bash device/amazon/suez/tools/apply-pr1-platform.sh
```

The script checks both patches before changing either checkout, and is safe to
rerun. The device product configuration refuses a build if either source change
is missing. The November 29 release snapshot is unchanged.

The recovery change bypasses the bootloader control block only for a plain
Suez recovery reboot. It does not write any partition or change TWRP, and it
does not falsely claim that recovery commands requiring persistent BCB data
will work. The user validated the ROM recovery-menu reboot after flashing the December 26 build.

## December 26 device checks

- The installed patched Camera2 APK matches SHA-256
  98bb3faa11797e0221b2fac791ad45d2a0f1ece7f5295ea1af45f409bb570948.
- The default STILL_IMAGE_CAMERA action resolves to
  com.android.camera2/com.android.camera.CameraActivity.
- The installed shared media profile matches the source SHA-256
  f144e806fb2275e7c441b5ef0ac1dd7f3078a052ac77f8ce24cc8acacabcd4e6.
- Two rear-camera 1280x720 recordings were finalized and indexed in MediaStore.
  The retained log shows recorder stop and file saving without a camera/media
  fatal crash or reboot. This was not a frame-by-frame playback validation.
- Still-photo and front-camera capture need a retained test result.
- Camera startup/recording still logs a missing mem_bw_ctrl driver warning;
  the two observed recordings completed despite that warning.

The media profiles and HAL compatibility changes are shared by applications
using those interfaces. Forcing PhotoModule is specific to the bundled
Camera2 app; other apps still need to use a supported legacy-camera path.
