#!/usr/bin/env python3

import argparse
import hashlib
from pathlib import Path

# Fire OS 5.3.7.3 ARM Thumb allocation sites, also resized in the LineageOS 16
# camera runtime. Android 11's 32-bit GraphicBuffer takes 152 bytes and its
# GraphicBufferMapper takes 8 bytes.
ALLOCATIONS = {
    "libcam_utils.so": (
        "c0c9580c3da9ec282c30cef7ccc1b3ead20770240d22b438b0a9b3995c95c6ab",
        "139fd0c6906ad3a666f315c4c20a8058f70144abc68f092313290439491ee370",
        ((0x14366, 128, 152), (0x155B4, 128, 152)),
    ),
    "libcam.camnode.so": (
        "5736c11864a71066f261d05c4f409b035007eee3461c6309cf7474510dab352a",
        "d508cbf30c699f7ea1f984e4dda7a2dc54ca8e8038bbf8ef847f60fb7bee0941",
        ((0x3995A, 128, 152), (0x39EDE, 128, 152)),
    ),
    "libcam.client.so": (
        "afe837dc8edbc46953685d8b23caf72d68083b6ab74a7787a6be1c18d99722c2",
        "bca975134cec9fea92bf8ada7088da43c6690b60f4c35d676126c4bab385754a",
        ((0x1E1D0, 128, 152), (0x1BD2C, 4, 8)),
    ),
    "libmtk_mmutils.so": (
        "464fe21b101992708feef420a6f8a84ab5bd213764f7313661085c0f902e5644",
        "a7f31fb45ad00abe349cf5e02d0aab32af8c98386340cc02c311cbaf365ddff6",
        ((0x2CCC, 128, 152), (0x2458, 4, 8)),
    ),
}
ADAPTER_STOCK = "ea601e8973a6be2b5580fc4a71015d6d0219566a731ebf16570b5afe6aafae05"
ADAPTER_PATCHED = "070ab105d96d611d9685b3207d01d262be2f549f35adfc0fe49f19ecc298b3c3"
SKIA_NEEDED = 0x7C784
DYNAMIC_END = 0x7C7E4  # First DT_NULL.


def resize_allocations(data, sites):
    for offset, old_size, new_size in sites:
        if data[offset : offset + 2] != bytes((old_size, 0x20)):  # movs r0, #size
            raise ValueError(f"unexpected allocation instruction at 0x{offset:x}")
        data[offset] = new_size


def remove_unused_skia_dependency(data):
    # LineageOS 16 satisfied this unused DT_NEEDED with an empty library.
    # Drop the entry while keeping the rest of the ELF at the same offsets.
    data[SKIA_NEEDED : DYNAMIC_END + 8] = data[SKIA_NEEDED + 8 : DYNAMIC_END + 8] + bytes(8)


def prepare_patch(path, stock_hash, patched_hash, patch):
    data = bytearray(path.read_bytes())
    current_hash = hashlib.sha256(data).hexdigest()
    if current_hash == patched_hash:
        return None
    if current_hash != stock_hash:
        raise ValueError(f"{path}: unexpected SHA-256 {current_hash}")
    patch(data)
    if hashlib.sha256(data).hexdigest() != patched_hash:
        raise ValueError(f"{path}: patched SHA-256 mismatch")
    return data


def main():
    parser = argparse.ArgumentParser(description="Patch Suez camera blobs for Android 11")
    parser.add_argument("blob_dir", type=Path)
    args = parser.parse_args()

    pending = {}
    for name, (stock_hash, patched_hash, sites) in ALLOCATIONS.items():
        path = args.blob_dir / name
        pending[path] = prepare_patch(
            path, stock_hash, patched_hash, lambda data: resize_allocations(data, sites)
        )
    adapter = args.blob_dir / "libcam.camadapter.so"
    pending[adapter] = prepare_patch(
        adapter, ADAPTER_STOCK, ADAPTER_PATCHED, remove_unused_skia_dependency
    )

    for path, data in pending.items():
        if data is not None:
            path.write_bytes(data)


if __name__ == "__main__":
    main()
