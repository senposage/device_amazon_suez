#!/usr/bin/env bash
set -euo pipefail
if [ "$#" -ne 4 ]; then
    printf 'Usage: %s TARGET_FILES.zip VERIFIED_GRAPHICS_OTA_OR_DIR MAGISK_INSTALLER.zip OUTPUT.zip\n' "$0" >&2
    exit 2
fi
target_zip=$(realpath "$1")
graphics_input=$(realpath "$2")
installer=$(realpath "$3")
output=$(realpath -m "$4")
test ! -e "$output"
test -d "$(dirname "$output")"
here=$(cd "$(dirname "$0")" && pwd)
device=$(cd "$here/../.." && pwd)
top=$(cd "$device/../../.." && pwd)
cd "$top"
out=$(realpath "${OUT_DIR:-out}")
host=$out/host/linux-x86
jdk=$top/prebuilts/jdk/jdk11/linux-x86/bin
export PATH="$host/bin:$jdk:$PATH"
export LD_LIBRARY_PATH="$host/lib64"
qemu=$(command -v qemu-aarch64-static || command -v qemu-aarch64)
qemu=$(realpath "$qemu")
key=$top/build/make/target/product/security/testkey

# The verified November 8 input wraps unmodified Magisk v31.0 binaries.
printf '%s  %s\n' c5747d58c9f5a8022db49f83ed6abcc1c17e94d6e4fcef5ce16175f1fafa8697 \
    "$installer" | sha256sum -c -
work=$(mktemp -d "$out/suez-ota.XXXXXXXX")
printf 'Packaging in %s\n' "$work"
mkdir "$work/target"
unzip -q "$target_zip" -d "$work/target"
if [ -d "$graphics_input" ]; then
    python3 "$device/tools/stage_matched_graphics.py" "$graphics_input" "$work/target/SYSTEM"
else
    python3 "$device/tools/verify_graphics_ota.py" "$graphics_input" --stage-system "$work/target/SYSTEM"
fi
rm -- "$work/target/IMAGES/system.img" "$work/target/IMAGES/system.map"
add_img_to_target_files -a "$work/target"
ota_from_target_files --backup true --extracted_input_target_files "$work/target" \
    "$target_zip" "$work/stock.zip"
unzip -p "$work/stock.zip" boot.img > "$work/boot.img"

unzip -oq "$installer" 'magisk/*' -d "$work"
(
    cd "$work/magisk"
    mv magiskboot magiskboot.arm64
    cat > magiskboot <<'WRAPPER'
#!/usr/bin/env bash
set -e
here=$(cd "$(dirname "$0")" && pwd)
exec "$MAGISK_QEMU" "$here/magiskboot.arm64" "$@"
WRAPPER
    cat > getprop <<'GETPROP'
#!/usr/bin/env bash
case "$1" in
    ro.build.version.sdk) printf '%s\n' 30 ;;
    ro.product.cpu.abi) printf '%s\n' arm64-v8a ;;
esac
GETPROP
    chmod 0755 magiskboot magiskboot.arm64 getprop
    export MAGISK_QEMU=$qemu
    export PATH=$PWD:$PATH
    bash "$device/tools/patch_magisk_rom_boot.sh" "$work/boot.img"
)
python3 "$device/tools/package_magisk_rom.py" "$work/stock.zip" "$work/magisk/new-boot.img" \
    "$work/magisk/verify-rom/config" "$installer" "$work/unsigned.zip"
java -Djava.library.path="$host/lib64" -jar "$host/framework/signapk.jar" \
    -w "$key.x509.pem" "$key.pk8" "$work/unsigned.zip" "$work/signed.zip"
unzip -tq "$work/signed.zip"
unzip -p "$work/signed.zip" boot.img | cmp - "$work/magisk/new-boot.img"
python3 "$device/tools/verify_graphics_ota.py" "$work/signed.zip"
cp --no-clobber -- "$work/signed.zip" "$output"
cmp "$work/signed.zip" "$output"
sha256sum "$output"
