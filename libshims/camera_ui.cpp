#include <new>
#include <ui/GraphicBuffer.h>
#include <ui/GraphicBufferMapper.h>

using android::GraphicBuffer;
using android::GraphicBufferMapper;
using android::PixelFormat;
using android::Rect;
using android::status_t;

// The four 32-bit camera blobs allocate these objects before calling the
// constructors below. tools/patch_camera_buffers.py supplies the storage.
static_assert(sizeof(GraphicBuffer) == 152, "Recheck the camera blob allocations");
static_assert(sizeof(GraphicBufferMapper) == 8, "Recheck the camera mapper allocations");
static_assert(sizeof(android::RefBase) == 8, "The camera blobs call RefBase directly");

extern "C" void _ZN7android13GraphicBufferC1Ejjij(
        GraphicBuffer* buffer, uint32_t width, uint32_t height, PixelFormat format,
        uint32_t usage) {
    new (buffer) GraphicBuffer(width, height, format, 1, usage, "suez-camera");
}

extern "C" void _ZN7android13GraphicBufferC1EjjijjP13native_handleb(
        GraphicBuffer* buffer, uint32_t width, uint32_t height, PixelFormat format,
        uint32_t usage, uint32_t stride, native_handle_t* handle, bool keepOwnership) {
    new (buffer) GraphicBuffer(width, height, format, 1, usage, stride, handle, keepOwnership);
}

extern "C" status_t _ZN7android13GraphicBuffer4lockEjPPv(
        GraphicBuffer* buffer, uint32_t usage, void** address) {
    return buffer->lock(usage, address);
}

extern "C" status_t _ZN7android19GraphicBufferMapper4lockEPK13native_handleiRKNS_4RectEPPv(
        GraphicBufferMapper* mapper, buffer_handle_t handle, int32_t usage, const Rect& bounds,
        void** address) {
    return mapper->lock(handle, static_cast<uint32_t>(usage), bounds, address);
}

extern "C" status_t _ZN7android19GraphicBufferMapper9lockYCbCrEPK13native_handleiRKNS_4RectEP13android_ycbcr(
        GraphicBufferMapper* mapper, buffer_handle_t handle, int32_t usage, const Rect& bounds,
        android_ycbcr* layout) {
    return mapper->lockYCbCr(handle, static_cast<uint32_t>(usage), bounds, layout);
}
