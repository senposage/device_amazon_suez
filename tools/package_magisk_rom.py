#!/usr/bin/env python3

import argparse
import copy
import hashlib
import re
import shutil
import struct
from pathlib import Path, PurePosixPath
from zipfile import ZIP_DEFLATED, ZipFile

from verify_graphics_ota import verify_graphics


UPDATER = "META-INF/com/google/android/updater-script"
BACKUPTOOL = "install/bin/backuptool.sh"
DATA_INSTALLER = "install/bin/prepare_magisk_data.sh"
BOOT_DEVICE = "/dev/block/platform/mtk-msdc.0/by-name/boot"
BOOT_LIMIT = 16 * 1024 * 1024
INSTALLER_SHA256 = "c5747d58c9f5a8022db49f83ed6abcc1c17e94d6e4fcef5ce16175f1fafa8697"


def boot_kernel(image):
    if len(image) < 2048 or image[:8] != b"ANDROID!":
        raise ValueError("expected Android boot image")
    kernel_size = struct.unpack_from("<I", image, 8)[0]
    page_size, header_version = struct.unpack_from("<II", image, 36)
    if header_version != 0 or page_size != 2048 or not 0 < kernel_size <= len(image) - page_size:
        raise ValueError("unexpected Suez boot image layout")
    return image[page_size:page_size + kernel_size]


def prepare_updater(script):
    original_write = f'package_extract_file("boot.img", "{BOOT_DEVICE}");'
    original_backup = 'run_program("/tmp/install/bin/backuptool.sh", "backup",'
    if (script.count(original_write) != 1 or script.count(original_backup) != 1
            or 'getprop("ro.product.device") == "suez"' not in script):
        raise ValueError("expected the full Suez OTA installer and its original boot mapping")

    def step(mode, failure):
        return (
            'assert(run_program("/sbin/sh", "/tmp/install/bin/prepare_magisk_data.sh", '
            f'"{mode}", "{BOOT_DEVICE}") == "0" || abort("{failure}"));'
        )

    script = script.replace(
        original_backup, step("check", "Unable to prepare Suez Magisk storage.") + "\n" + original_backup
    )
    return script.replace(
        original_write,
        step("install", "Unable to install Suez Magisk pre-init data.") + "\n"
        + f'assert(package_extract_file("boot.img", "{BOOT_DEVICE}"));',
    )


def prepare_backuptool(script):
    loop = "  for script in $(find /tmp/addon.d/ -name '*.sh' |sort -n); do\n"
    if script.count(loop) != 1:
        raise ValueError("unexpected LineageOS addon.d loop")
    # This full OTA already carries its patched boot image. Preserve the
    # trampoline for later OTAs without running a competing repatch here.
    return script.replace(loop, loop + '    [ "${script##*/}" = 99-magisk.sh ] && continue\n')


def package(rom, patched, config, installer, output):
    if hashlib.sha256(installer.read_bytes()).hexdigest() != INSTALLER_SHA256:
        raise ValueError("unexpected attached Magisk installer SHA-256")
    boot = patched.read_bytes()
    if not 0 < len(boot) <= BOOT_LIMIT:
        raise ValueError("patched boot image exceeds the Suez boot partition")
    if output.resolve() == rom.resolve():
        raise ValueError("output must differ from the original OTA")

    tmp = output.with_suffix(output.suffix + ".tmp")
    try:
        with ZipFile(rom) as original, ZipFile(installer) as magisk:
            stock_boot = original.read("boot.img")
            if stock_boot == boot or boot_kernel(stock_boot) != boot_kernel(boot):
                raise ValueError("Magisk patch must preserve the ROM kernel")
            flags = dict(line.split("=", 1) for line in config.read_text().splitlines() if "=" in line)
            if (flags.get("PREINITDEVICE") != "userdata" or flags.get("KEEPVERITY") != "true"
                    or flags.get("SHA1") != hashlib.sha1(stock_boot).hexdigest()):
                raise ValueError("patched boot configuration does not match this Suez OTA")

            verify_graphics(original)
            replacements = {
                "boot.img": boot,
                UPDATER: prepare_updater(original.read(UPDATER).decode()).encode(),
                BACKUPTOOL: prepare_backuptool(original.read(BACKUPTOOL).decode()).encode(),
            }
            with ZipFile(tmp, "w") as result:
                for entry in original.infolist():
                    if re.fullmatch(r"META-INF/[^/]+\.(?:MF|SF|RSA|DSA|EC)", entry.filename, re.I):
                        continue
                    if entry.filename in replacements:
                        result.writestr(copy.copy(entry), replacements[entry.filename])
                    else:
                        with original.open(entry) as source, result.open(copy.copy(entry), "w") as dest:
                            shutil.copyfileobj(source, dest, length=1024 * 1024)
                result.write(Path(__file__).with_name("prepare_magisk_data.sh"),
                             DATA_INSTALLER, compress_type=ZIP_DEFLATED)
                for entry in magisk.infolist():
                    parts = PurePosixPath(entry.filename).parts
                    if entry.is_dir() or len(parts) < 2 or parts[0] != "magisk":
                        continue
                    if ".." in parts:
                        raise ValueError("invalid Magisk payload entry")
                    result.writestr("install/suez-magisk/" + "/".join(parts[1:]),
                                    magisk.read(entry), compress_type=ZIP_DEFLATED)
        tmp.replace(output)
    finally:
        tmp.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description="Integrate the verified Suez Magisk v31 patch into a full OTA")
    parser.add_argument("rom_zip", type=Path)
    parser.add_argument("patched_boot", type=Path)
    parser.add_argument("verified_magisk_config", type=Path)
    parser.add_argument("magisk_installer", type=Path)
    parser.add_argument("unsigned_zip", type=Path)
    args = parser.parse_args()
    package(args.rom_zip, args.patched_boot, args.verified_magisk_config,
            args.magisk_installer, args.unsigned_zip)


if __name__ == "__main__":
    main()
