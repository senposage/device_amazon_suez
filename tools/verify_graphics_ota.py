#!/usr/bin/env python3

import argparse
import hashlib
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile


# Taken from the boot-tested November 21, 2026 Suez media/pre-init v2 ROM.
# Keep libui and libhwui together across both ABIs.
MATCHED_GRAPHICS = {
    "lib/libui.so": "d87fa9027c5b71ed6e4401a6394adbf9f5eabd6be0933afaea3dde132a1d8582",
    "lib/libhwui.so": "15fe298c6d13a6c66aed333822b8d6e9ac8055e09528fb5f32c791477088c753",
    "lib64/libui.so": "d181501eda89630605fd1d447c8ecc15e7b40c1b03e8f4c63260329f40a2cc4b",
    "lib64/libhwui.so": "f2d29220881915479f3fa411aaab65d5eb6c3a2fc22ec86f9a4a1feef093e18e",
}
BLOCK_SIZE = 4096
SYSTEM_BLOCK_LIMIT = 2037045760 // BLOCK_SIZE


def restore_system_image(ota, stage):
    lines = ota.read("system.transfer.list").decode().splitlines()
    if len(lines) < 4 or lines[0] != "4" or lines[2:4] != ["0", "0"]:
        raise ValueError("expected a full Suez version 4 system transfer list")

    compressed = stage / "system.new.dat.br"
    with ota.open("system.new.dat.br") as source, compressed.open("wb") as output:
        shutil.copyfileobj(source, output)

    image = stage / "system.img"
    with subprocess.Popen(["brotli", "-d", "-c", str(compressed)], stdout=subprocess.PIPE) as brotli:
        with image.open("wb") as output:
            for line in lines[4:]:
                operation, ranges = line.split()
                if operation not in ("new", "erase", "zero"):
                    raise ValueError(f"unexpected system transfer operation: {operation}")
                count, *bounds = map(int, ranges.split(","))
                if not count or count != len(bounds) or count % 2:
                    raise ValueError(f"invalid system transfer range: {ranges}")
                for start, end in zip(bounds[::2], bounds[1::2]):
                    if not 0 <= start < end <= SYSTEM_BLOCK_LIMIT:
                        raise ValueError(f"system transfer exceeds the Suez partition: {start}-{end}")
                    if operation != "new":
                        continue
                    output.seek(start * BLOCK_SIZE)
                    remaining = (end - start) * BLOCK_SIZE
                    while remaining:
                        chunk = brotli.stdout.read(min(remaining, 1024 * 1024))
                        if not chunk:
                            raise ValueError("truncated system transfer payload")
                        output.write(chunk)
                        remaining -= len(chunk)
        if brotli.stdout.read(1):
            brotli.kill()
            raise ValueError("system transfer payload has unused data")
        if brotli.wait():
            raise ValueError("could not decompress the system transfer payload")
    return image


def verify_graphics(ota, stage_system=None):
    errors = []
    with TemporaryDirectory(prefix="suez-graphics-") as directory:
        stage = Path(directory)
        image = restore_system_image(ota, stage)
        for relative, expected in MATCHED_GRAPHICS.items():
            path = f"/system/{relative}"
            extracted = stage / relative.replace("/", "-")
            result = subprocess.run(["debugfs", "-R", f'dump {path} "{extracted}"', str(image)],
                                    check=False, capture_output=True, text=True)
            if result.returncode or not extracted.is_file():
                errors.append(f"{path}: extraction failed or file missing")
                continue
            digest = hashlib.sha256(extracted.read_bytes()).hexdigest()
            if digest != expected:
                errors.append(f"{path}: expected {expected}, found {digest}")
        if stage_system is not None and not errors:
            for relative in MATCHED_GRAPHICS:
                destination = stage_system / relative
                if not destination.is_file() or destination.is_symlink():
                    errors.append(f"{destination}: expected a regular target-files library")
            if not errors:
                for relative in MATCHED_GRAPHICS:
                    shutil.copyfile(stage / relative.replace("/", "-"), stage_system / relative)
    if errors:
        raise ValueError("Suez release blocked by mismatched graphics libraries:\n" + "\n".join(errors))


def main():
    parser = argparse.ArgumentParser(description="Verify matched graphics libraries in a Suez ROM ZIP")
    parser.add_argument("rom_zip", type=Path)
    parser.add_argument("--stage-system", type=Path, metavar="TARGET_FILES_SYSTEM",
                        help="stage the verified set in an extracted target-files SYSTEM directory")
    args = parser.parse_args()
    try:
        with ZipFile(args.rom_zip) as ota:
            verify_graphics(ota, args.stage_system)
    except (KeyError, OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print("Verified all four matched Suez graphics libraries.")


if __name__ == "__main__":
    main()
