# Suez release ZIPs

Before giving the user a full ROM ZIP, run `python3 tools/verify_graphics_ota.py ROM_ZIP` against the final ZIP, with Android host tools on PATH for `brotli` and host `debugfs` installed. Treat a failed or skipped check as a release blocker. Use the boot-tested 32-bit and 64-bit `libui.so` and `libhwui.so` together.

For a recovery patch that replaces any of those libraries, verify the installed versions it accepts and the replacement files for both ABIs. Keep the matched set together. Update the pinned hashes only after a replacement set passes a boot test.
