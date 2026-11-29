#!/sbin/sh
set -eu

die() {
    echo "Suez Magisk: $*" >&2
    exit 1
}

partition_name() {
    resolved=$(readlink -f "$1") || return 1
    sed -n 's/^PARTNAME=//p' "/sys/class/block/${resolved##*/}/uevent"
}

read_data_mount() {
    data_device=
    data_options=
    while IFS=' ' read -r source mountpoint filesystem options rest; do
        [ "$mountpoint" = /data ] || continue
        data_device=$source
        data_options=$options
        break
    done < /proc/mounts
}

mode=$1
boot=$2
[ -b "$boot" ] && [ "$(partition_name "$boot")" = boot_x ] ||
    die "the ROM boot destination does not resolve to the Suez boot payload"

read_data_mount
if [ -z "$data_device" ]; then
    mount /data || die "mount Data in TWRP before installing"
    read_data_mount
fi
[ -b "$data_device" ] && [ "$(partition_name "$data_device")" = userdata ] ||
    die "TWRP Data is not mounted from userdata"
case ",$data_options," in
    *,rw,*) ;;
    *) die "TWRP Data is read-only" ;;
esac

[ "$mode" = check ] && exit 0
[ "$mode" = install ] || die "invalid installer operation"
payload=/tmp/install/suez-magisk
for file in magisk magiskboot magiskinit boot_patch.sh util_functions.sh addon.d.sh stub.apk; do
    [ -s "$payload/$file" ] || die "missing payload file $file"
done

umask 077
mkdir -p /data/adb /data/adb/magisk
chmod 0700 /data/adb
# Match Magisk v31's userdata path selection before its first boot.
preinit=/data/adb
if [ -d /data/unencrypted ]; then
    preinit=/data/unencrypted/magisk
    mkdir -p "$preinit"
    chown 0:0 "$preinit"
    chmod 0700 "$preinit"
fi
chown 0:0 /data/adb /data/adb/magisk
chmod -R 0755 "$payload"
cp -a "$payload/." /data/adb/magisk/
[ -d "$preinit" ] || die "pre-init backing directory is missing"
sync
echo "Suez Magisk: userdata pre-init storage ready at $preinit"
