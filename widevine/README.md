# Suez Widevine secure AVC compatibility

This is an experimental ROM-integrated secure AVC path. It uses the Suez
Widevine/OEMCrypto and TEE libraries as a matched set. It must not replace the
known-good Suez gralloc, HWC, libui or libhwui libraries. The normal Suez
video decoder remains in use for all components other than
`OMX.MTK.VIDEO.DECODER.AVC.secure`.

The secure component comes from the Karnak Fire OS 7.3.3.1 decoder with
ELF import/SONAME changes for the Suez compatibility functions. Its exact
SHA-256 is `f677043ea59592e202c97ade6249e82e69d2f04fe157c8faf9194a35f65f1e54`.
The compatibility code uses offsets and layouts specific to that exact
32-bit binary; updating it without auditing the offsets is unsafe. The
original Suez decoder is the Long 20260810 release decoder, with its SONAME
changed and the existing UI/atomic dependencies added; its SHA-256 is
`82816d235f98e6fada4fde63897cf8651df4db3d1e517fdc8f508e1524540817`.

The get-parameter shim maps the Karnak frame-interval and free-input queries
to the corresponding Suez driver IDs. Without both mappings, one query
consumed input completions before the other could return them. Output usage
is translated to Suez's secure gralloc usage while retaining PROTECTED; the
real gralloc secure token is passed to the Suez driver. The secure codec
exposes a minimum of five from its existing six output buffers so Android
reserves only one, without increasing the pool. The DRM shim imports only a
secure ION buffer and checks its bounds before calling OEMCrypto.

A normal-UID test app played a 1,500-sample video (200 clear lead-in and
1,300 encrypted samples) to end of stream at normal presentation timing on
13 December 2026. SurfaceFlinger reported protected DEVICE composition.
The clip contains no audio. This is not certification or proof that commercial
services, other formats, seek, simultaneous sessions, or a freshly flashed
ROM work. Verify these separately. The kernel secure ION changes are required.
The test used transient bind mounts, not a release ROM; later source edits
and full-ROM boot remain to be validated.

Build inputs and packaging follow release/20261129-quiet/BUILDING.md in the device tree. After syncing that release, check out the codex/suez-camera-mic-build branch of both senposage device_amazon_suez and kernel_amazon_suez, then re-extract vendor blobs and regenerate vendor makefiles from this device tree before building.

## 2026-12-13 browser and heap investigation

On the flashed test ROM, Android did not advertise the secure AVC component
in MediaCodecList even though creating it by name worked. Adding the separate
secure-only codec entry made Chrome report support for hardware-secure AVC.
The entry is part of the device tree; a test bind mount is not persistent.

The ION allocator visits higher heap IDs first. The software Codec2 path uses
an all-heaps mask, so the added secure heap could be selected for buffers
that must be CPU-mapped. The kernel now restricts that heap to an explicit
secure-only mask. Kernel #25 stopped the observed secure-heap mapping errors,
and the full L1 video-only sample still reached end of stream.

The Bitmovin demo selected an L3 session. Its early AAC request produced
ERROR_DRM_NO_LICENSE before the session received its license; tracing showed
the corresponding clear/encrypted blocks succeed after keys arrived. A native
L3 video test also played the entire clip. Do not classify the initial
no-license status by itself as a confirmed AAC decoder failure.

Its non-secure AVC decoder reports minimum 3 and actual 6 output buffers.
The Chrome surface requires four undequeued buffers, so ACodec tries 10, 9,
8 and 7, all rejected by the component. Forcing an L1 stream also reaches
the secure decoder but fails the same negotiation: the existing workaround
advertises a minimum of five against the same six-buffer pool, while the
Chrome surface reserves four. The native SurfaceView test uses a different
reservation and completes. Fullscreen/overlay command-line tests did not
resolve the Chrome path. Do not misreport counts or reduce the decoder's
minimum without validating buffer lifetime and sustained playback.

## Chrome AVC buffer negotiation

On 13 December, a Chrome Bitmovin playback trace showed the ordinary Suez AVC
component reject counts 10 through 7 before registering any output buffer.
The decoder checks the requested increase against a private extra-buffer
allowance. A temporary test set that allowance and synchronized the internal
port count after SetParameter accepted the request; all 10 initial buffers
registered, followed by 23 on format change, and the user confirmed playback.
This uses the exact checked-in Suez AVC binary; Android.mk checks its SHA-256
because the workaround depends on that binary's private layout. The production
change is restricted to the observed six-buffer, three-minimum configuration.

This is a non-secure AVC result. It does not establish secure L1 playback,
protected composition, other decoder versions, or long-duration stability.

## Secure HEVC resume and picture-in-picture investigation

On Suez, Prime Video resumed with a black screen after its first decoded frames
were dropped as late. The secure decoder then stopped returning output until a
seek flushed both ports. The paired ACodec and SurfaceFlinger workaround queues
player-discarded protected HEVC frames with a sentinel timestamp; SurfaceFlinger
rejects and returns those buffers without displaying stale video. The buffer
and fence follow its existing rejected-buffer path. Device testing confirmed
resume without the previous replay burst or lasting audio/video drift, although
video can start a little after audio while the decoder catches up. Disable the
paired behavior with `debug.suez.hevc.discard=0` for diagnosis.
`debug.suez.hevc.renderdrop=0` disables the ACodec workaround entirely.
Both changes must be built and deployed together.

The device proxy enables the tested Karnak secure HEVC buffer negotiation by
default; `debug.suez.hevc.pool=0` disables it for diagnosis. Its private decoder
offsets depend on the exact donor binary, whose SHA-256 is checked at build
time. The snapshot in `experiments/` records the earlier test implementation.

Protected picture-in-picture remains black. SurfaceFlinger and the HWC1 dump
showed the protected video being assigned client composition in PiP, while the
same source used hardware composition full-screen. The vendor hardware-support
query accepted the captured PiP dimensions and rotation; layer grouping, plane
availability and other HWC constraints remain under investigation. Do not
force protected video into GPU composition or substitute unmatched graphics
libraries.
