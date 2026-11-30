#!/usr/bin/env python3

import argparse
import hashlib
from pathlib import Path

from patch_gralloc_pipe_eof import PATCHES


STOCK = "ce1b94cb5d96df61483e3a5fcf46cf9ced51d9a7513853722c83b74f448c6323"
PATCHED = "4d9153d8d1818731b82fb7773bede193ad5fc41041b7b39e0caeacc048efe678"
OFFSET = 0x47C8


def main():
    parser = argparse.ArgumentParser(description="Fix Suez ARM32 gralloc buffer unregister")
    parser.add_argument("blob", type=Path)
    args = parser.parse_args()
    data = bytearray(args.blob.read_bytes())
    current = hashlib.sha256(data).hexdigest()
    if current in (PATCHED, PATCHES["lib"].patched_sha256):
        return
    if current != STOCK:
        raise SystemExit(f"{args.blob}: unexpected SHA-256 {current}")
    if data[OFFSET : OFFSET + 2] != b"\xa1\x69":
        raise SystemExit(f"{args.blob}: unexpected instruction at 0x{OFFSET:x}")

    # gralloc_unregister_buffer has already released the registration here.
    # Skip the log that reads its refcount, then take the normal mutex unlock
    # and return path at 0x4754.
    data[OFFSET : OFFSET + 2] = b"\xc4\xe7"  # b.n 0x4754
    if hashlib.sha256(data).hexdigest() != PATCHED:
        raise SystemExit(f"{args.blob}: patched SHA-256 mismatch")
    args.blob.write_bytes(data)


if __name__ == "__main__":
    main()
