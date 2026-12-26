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
will work. This path has not yet been validated on a booted ROM.
