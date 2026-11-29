#!/system/bin/sh
set -eu

# Run in a scratch copy of the supplied Magisk payload on an arm64 Android host.
# The inputs and outputs are regular files, separate from any boot partition.
stock=$1
[ -f "$stock" ] && [ ! -b "$stock" ]
sha1=$(sha1sum "$stock")
stock_hash=${sha1%% *}
BOOTMODE=true PREINITDEVICE=userdata KEEPVERITY=true KEEPFORCEENCRYPT=false \
    RECOVERYMODE=false sh ./boot_patch.sh "$stock"
[ -s new-boot.img ]
mkdir verify-rom
cd verify-rom
../magiskboot unpack ../new-boot.img
../magiskboot cpio ramdisk.cpio "extract .backup/.magisk config"
chmod 0600 config
grep -Fx PREINITDEVICE=userdata config
grep -Fx "SHA1=$stock_hash" config
