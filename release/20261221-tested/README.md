# Suez ROM tested December 21, 2026

The user booted this ROM and confirmed Prime Video playback was good enough.
The integrated non-instrumented playback components have therefore received
a device test; protected PiP and Prime-specific behavior remain as documented
in widevine/README.md.

ROM ZIP: lineage-18.1-20261221-054646-UNOFFICIAL-suez-verified.zip
SHA-256: 819fcbfce6d623d3cb8e6e2da6de99ebecbdb88a3ac009bc43016419652dc231

Source revisions corresponding to the tested build:

| Project | Revision |
| --- | --- |
| device/amazon/suez | d04fd255e69fe05b6f833f8554a0557e8996dccc |
| kernel/amazon/suez | 9a1ef5b6f32c27710d78f7bc67d781c532e760bc |
| frameworks/av | 7086cd3602796338a52215137ed521a043ef1db0 |
| frameworks/native | d39f6b3fbca1e19bef0a8ad317d50f7c2ef64fc3 |
| hardware/interfaces | 515c939e0c1638cb0bb4fd3ee072d65edaefcab0 |
| build/soong | 221be43f29bc4dbf8f30738a8b3751775071c992 |
| packages/apps/Gallery2 | 7425b6ec787577b54c14dc4790050e52d532f605 |
| packages/modules/NetworkStack | 49f03e3b9d4bd36f975d1c30d3a67e229ed48673 |
| system/keymaster | eae32ee3d8de636b8b051c11e884298801a958d2 |
| system/libhidl | 2a566594f1428fdf4d0c40d027d1d445f2084d13 |
| vendor/lineage | 185224566b1d14bb5e1ad169f44aed4ad79935d3 |

The device revision above is the build input; the later documentation-only
commit that adds this file does not change the ROM contents. The four packaged
libui and libhwui libraries were staged from the hash-verified matched set,
not the locally modified GraphicBufferMapper.cpp. The unlinked USB init
experiment was not part of the build. Build outputs, test utilities and local
host compatibility links are not source revisions.

Use release/BUILDING-WIDEVINE.md for local build and verified packaging steps.
