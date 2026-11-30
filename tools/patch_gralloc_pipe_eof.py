#!/usr/bin/env python3

import argparse
import hashlib
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Patch:
    original_sha256: str
    patched_sha256: str
    offset: int
    original: bytes
    replacement: bytes


# The legacy gralloc client subchannel waits on a pipe with select(). At EOF,
# select() marks the pipe readable and tee() returns zero. The original code
# retries instead of exiting, spinning in every process with a stale channel.
# Send EOF through the existing tee failure path, which frees the worker's
# buffer and exits. Short positive reads and complete messages keep their
# original behavior.
PATCHES = {
    "lib": Patch(
        "4d9153d8d1818731b82fb7773bede193ad5fc41041b7b39e0caeacc048efe678",
        "25c60267c58401b8834967147db149e61dbfa2ac0f76838bf88f0326bacae9d5",
        0x7E9A,
        bytes.fromhex("3fdb"),  # blt.n 0x7f1c
        bytes.fromhex("3fdd"),  # ble.n 0x7f1c
    ),
    "lib64": Patch(
        "8b34636f0055afd5b8c941f673c75a5a49ac6e765a2c483c8e6141f6846d54f0",
        "495deab76ade86048250f8b3cf04daba518180c8ab10e52ef3d3471f6a486f18",
        0xB794,
        bytes.fromhex("f40300aab407f8b7"),  # mov x20, x0; tbnz x20, #63, 0xb88c
        bytes.fromhex("140000f1ad070054"),  # subs x20, x0, #0; b.le 0xb88c
    ),
}


def patched_blob(path, patch):
    original = path.read_bytes()
    digest = hashlib.sha256(original).hexdigest()
    if digest == patch.patched_sha256:
        return None
    if digest != patch.original_sha256:
        raise ValueError(f"{path}: unexpected SHA-256 {digest}")

    end = patch.offset + len(patch.original)
    if original[patch.offset:end] != patch.original:
        raise ValueError(f"{path}: unexpected instructions at 0x{patch.offset:x}")
    patched = original[:patch.offset] + patch.replacement + original[end:]
    if hashlib.sha256(patched).hexdigest() != patch.patched_sha256:
        raise ValueError(f"{path}: patched SHA-256 mismatch")
    return patched


def main():
    parser = argparse.ArgumentParser(description="Stop the Suez gralloc worker at pipe EOF")
    parser.add_argument("vendor", type=Path, help="extracted vendor partition directory")
    args = parser.parse_args()

    pending = {}
    try:
        for abi, patch in PATCHES.items():
            path = args.vendor / abi / "hw" / "gralloc.mt8173.img.so"
            patched = patched_blob(path, patch)
            if patched is not None:
                pending[path] = patched
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")

    for path, patched in pending.items():
        path.write_bytes(patched)
        print(f"Patched gralloc pipe EOF handling in {path}")


if __name__ == "__main__":
    main()
