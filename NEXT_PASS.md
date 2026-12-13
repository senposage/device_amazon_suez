# Suez next-pass ROM audit

## Graphics HAL lookup

- Suez now skips allocator and mapper 3.0 and 4.0 before HIDL service discovery. The device uses allocator 2.0, mapper 2.0 passthrough, and composer 2.1. The cutoff is in libhidlbase so the boot-tested libui and libhwui binaries can be reused.
- Check logcat during cold app launch, keyboard open, and video playback. Confirm the unsupported lookup and lazy-start requests are gone. Verify boot, unlock, and rendering before changing any pinned graphics hashes. Follow the matched-library ZIP check in [AGENTS.md](AGENTS.md).
- On the November 22 build, SystemUI recorded 141 janky frames out of 645 and SurfaceFlinger reported 40 HWC misses.

## NetworkStack

- Handle the shorter `tcp_info` replies from the 3.18 kernel. They lack fields Android 11 uses for TCP stall detection. `TcpInfo.parse` can return without consuming the payload, and `TcpSocketTracker` then interprets that payload as another attribute. One recorded failure was `Bad position 65640/220`.
- The parser now bounds each attribute by its message, skips TCP statistics the kernel cannot supply, and logs a short warning for malformed messages. The 120-byte reply followed by a firewall mark and the malformed attribute boundary both passed host replay.

## MediaTek Vcore and MD32

- The MD32 probe looks for /md32_d.bin and /md32_p.bin. Both files match Fire OS, which includes them in its boot ramdisk. The Lineage build installs them in the system root and recovery ramdisk, where they are unavailable to the early normal-boot probe. The explicit `md32_boot` write in the stock ramdisk runs in factory init.
- VcoreFS now sleeps until both MD32 readiness callbacks fire and sends routine request logs to debug. DDR was at 1,600 MHz during the audit. Firmware startup and DDR policy are outside this change. Before releasing any MD32 enablement, verify cold boot, CPU and GPU clock and voltage readback, and stability at stock clocks and with the existing overclock applied. Measure DDR clock and media latency to confirm the effect.

## Media retest

Hardware H.264 encode and decode, software H.264 surface encode, and AAC encode and decode passed with synthetic media. The first software H.264 decode took 2.2 seconds to produce a frame. Repeat runs took about 150 ms. Retest camera recording and Gallery playback on hardware during the next pass.

## Open before the next full ROM build: idle NetworkStack abort

On December 2 at 22:47 EST, ART aborted the IpClient.wlan0 thread in JNI IsInstanceOf during PacketReader.readPacket on the November 29 ROM. Four seconds later system_server restarted after losing NetworkStack. SurfaceFlinger kept PID 319 and kernel uptime continued. Wi-Fi woke the tablet repeatedly around the event. The cause of the invalid ART thread state is still open. Evidence is in the host Downloads/suez-idle-triage-20261202 directory. Check for the same tombstone across extended Wi-Fi idle and resume at stock clocks.

Investigation on December 3:

- The tablet still has the boot ID from the incident. Live uname identifies kernel #19 (December 1). The DropBox header reporting #18 is stale. The on-device libart.so and libjavacore.so hashes match the retained ROM output.
- Symbolizing libart.so (build ID 1ee2e33a49e1d169a2d5b2b0d73d48af) places PC 0x39df44 at scoped_thread_state_change-inl.h:69, in the destructor of the scoped access created by JNI IsInstanceOf. ART attempted to restore Native using SetState while the thread was Runnable. The assembled code has a separate Runnable-to-Native path. Linux_readBytes was still preparing the Java buffer, before the read syscall. The tombstone records the failed check, but does not establish why execution took that branch.
- Only tombstone_02 among the retained tombstones has that assertion. Both clusters have accumulated time above stock on this boot (LITTLE 1924 MHz, big 2106 MHz). Those counters cannot establish the frequencies at the fault.
- First controlled comparison: use factory voltage defaults and the 1404/1807 MHz stock CPU caps with Wi-Fi and the usual screen-off workload. Verify policy and residency after KA's boot window. Compare overnight runs by boot ID, system_server PID and new tombstone signatures. If repeatable at stock, check the ARM64 runtime and suspend/resume context path for corruption. If limited to the OC profile, isolate one cluster/OPP at a time. A single uneventful idle period is inconclusive.

December 3 corecycler check: two short sweeps stopped on verified-solution mismatches on CPU0, first medium (seed 10563297), then heavy (seed 2428423399). The same matrix seeds passed in the native x86 host build. During the heavy failure window, LITTLE residency advanced only at 1300 and 1404 MHz. Logs are under E:/suez-corecycler/20261203T133743519218Z and 20261203T133905380902Z. This is a separate numerical failure signature. Its relationship to the NetworkStack incident is open.
