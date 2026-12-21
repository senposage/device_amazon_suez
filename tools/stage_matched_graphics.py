#!/usr/bin/env python3
"""Stage a complete, hash-verified Suez graphics set into target-files."""
import argparse
import hashlib
import shutil
from pathlib import Path

from verify_graphics_ota import MATCHED_GRAPHICS


def stage_graphics(source: Path, system: Path) -> None:
    errors = []
    for relative, expected in MATCHED_GRAPHICS.items():
        path = source / relative
        destination = system / relative
        if path.is_symlink() or not path.is_file():
            errors.append(f"{path}: expected a regular source file")
            continue
        if destination.is_symlink() or not destination.is_file():
            errors.append(f"{destination}: expected a regular target file")
            continue
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if digest != expected:
            errors.append(f"{path}: expected {expected}, found {digest}")
    if errors:
        raise ValueError("Suez release blocked by mismatched graphics libraries:\n" + "\n".join(errors))
    for relative in MATCHED_GRAPHICS:
        shutil.copyfile(source / relative, system / relative)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("target_system", type=Path)
    args = parser.parse_args()
    try:
        stage_graphics(args.source, args.target_system)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print("Staged all four verified Suez graphics libraries.")


if __name__ == "__main__":
    main()
