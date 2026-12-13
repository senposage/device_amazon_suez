#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <android/log.h>
#include <string.h>
#include <sys/system_properties.h>
int mapper_lock(void *self,const void *handle,unsigned int usage,const void *rect,void **out)
  __asm__("_ZN7android19GraphicBufferMapper4lockEPK13native_handlejRKNS_4RectEPPv");
int mapper_lock(void *self,const void *handle,unsigned int usage,const void *rect,void **out) {
    typedef int (*fn)(void *,const void *,unsigned int,const void *,void **,int *,int *);
    void *lib=dlopen("libui.so",RTLD_NOW | RTLD_NOLOAD);
    fn call=lib ? (fn)dlsym(lib,"_ZN7android19GraphicBufferMapper4lockEPK13native_handlejRKNS_4RectEPPvPiS9_") : NULL;
    if(!call) { __android_log_print(4,"SuezDecoderCompat","compat: mapper symbol missing\n"); return -ENOSYS; }
    int pixel=0,stride=0;
    int ret=call(self,handle,usage,rect,out,&pixel,&stride);
    return ret;
}
int dp_invalidate(void *self, void *timeout) __asm__("_ZN12DpBlitStream10invalidateEP7timeval");
int dp_invalidate(void *self, void *timeout) {
    typedef int (*fn)(void *);
    void *lib=dlopen("libdpframework.so",RTLD_NOW | RTLD_NOLOAD);
    fn call=lib ? (fn)dlsym(lib,"_ZN12DpBlitStream10invalidateEv") : NULL;
    if(!call) { __android_log_print(4,"SuezDecoderCompat","compat: invalidate symbol missing\n"); return -ENOSYS; }
    int ret=call(self);
    return ret;
}
int android_atomic_acquire_load(volatile const int *p) { return __atomic_load_n(p,__ATOMIC_ACQUIRE); }
int suezprop_get(const char *key,char *value,const char *fallback) {
    if (!strcmp(key,"ro.vendor.mtk_sec_video_path_support")) { strcpy(value,"1"); return 1; }
    int n=__system_property_get(key,value);
    if(!n && fallback) { strcpy(value,fallback); n=strlen(value); }
    return n;
}
int ion_alloc_camera(int fd, size_t size, size_t alignment, unsigned int flags, int *handle) {
    typedef int (*fn)(int,size_t,size_t,unsigned int,unsigned int,int *);
    void *lib=dlopen("libion.so",RTLD_NOW | RTLD_NOLOAD);
    fn call=lib ? (fn)dlsym(lib,"ion_alloc") : NULL;
    if(!call) return -ENOSYS;
    int ret=call(fd,size,alignment,1U<<12,flags,handle);
    return ret;
}
#include <stdint.h>
struct vdec_addr { uint64_t va, pa, size; };
struct vdec_frame {
    struct vdec_addr base, post;
    uint32_t fields[15];
    uint32_t secure_handle, ree_va, share_handle;
};
typedef int (*output_cb)(unsigned long, struct vdec_frame **, unsigned int, char, void *);
static output_cb original_output;
static __thread uint32_t last_secure_token;
static int trace_output(unsigned long context, struct vdec_frame **frame,
                        unsigned int param, char mode, void *extra) {
    last_secure_token=0;
    int result = original_output(context, frame, param, mode, extra);
    if (!result && frame && *frame) {
        /* These fields describe the pinned 32-bit Karnak decoder only.  Do
         * not ever hand an MVA to the secure Suez video driver as a token. */
        uint32_t old=(*frame)->secure_handle;
        unsigned char *v=(unsigned char *)(uintptr_t)context;
        unsigned n=*(unsigned *)(v+500), matches=0;
        uint32_t *matched=NULL;
        if (last_secure_token && old && n<=64) {
            for(unsigned which=0;which<2;which++) {
                unsigned char *entries=*(unsigned char **)(v+1140+which*4);
                if(!entries) continue;
                for(unsigned i=0;i<n;i++) {
                    uint32_t *stored=(uint32_t *)(entries+i*176+124);
                    if(*stored==old) { matched=stored; matches++; }
                }
            }
        }
        if(matches!=1) {
            __android_log_print(6,"SuezDecoderCompat", "secure output token mapping failed (%u)", matches);
            *frame=NULL;
            return -1;
        }
        *matched=last_secure_token;
        (*frame)->secure_handle=last_secure_token;
    }
    return result;
}
int suez_vdec_set_param(void *handle, unsigned int type, void *input, void *output) {
    typedef int (*fn)(void *,unsigned int,void *,void *);
    void *lib=dlopen("libvcodecdrv.so",RTLD_NOW | RTLD_NOLOAD);
    fn call=lib ? (fn)dlsym(lib,"eVDecDrvSetParam") : NULL;
    if (!call) {
        __android_log_print(6,"SuezDecoderTrace","video driver SetParam symbol unavailable");
        return -ENOSYS;
    }
    if (type==22) {
        dlclose(lib); return 0;
    }
    if (type==23 && input) {
        uintptr_t *registration=(uintptr_t *)input;
        original_output=(output_cb)registration[2];
        registration[2]=(uintptr_t)trace_output;
    }
    unsigned int mapped=type==23 ? 22 : type;
    int result=call(handle,mapped,input,output);
    dlclose(lib); return result;
}
struct native_h { int version, fds, ints; int data[]; };
int suez_trace_meta(void *self, void *header, uint32_t *out) {
    typedef int (*fn)(void *,void *,uint32_t *);
    void *lib=dlopen("libsuez_wv_karnak.so",RTLD_NOW|RTLD_NOLOAD);
    void *anchor=lib ? dlsym(lib,"_ZN10MtkOmxVdec11GetM4UFrameEP21__VDEC_DRV_FRAMEBUF_TPh") : NULL;
    if(!anchor) return 0;
    uintptr_t base=((uintptr_t)anchor & ~(uintptr_t)1)-0xe790;
    int ok=((fn)(base+0xe1f1))(self,header,out);
    if(ok && out && *out) {
        struct native_h *h=(struct native_h *)(uintptr_t)*out;
        if(h->version==12 && h->fds>0 && h->fds<=8 && h->ints>=0 && h->ints<=256) {
            void *g=dlopen("libgralloc_extra.so",RTLD_NOW|RTLD_NOLOAD);
            typedef int (*get_fn)(const void *,int *,int *);
            get_fn get=g?(get_fn)dlsym(g,"gralloc_extra_getSecureBuffer"):NULL;
            int kind=0, token=0;
            if(get && !get(h,&kind,&token) && kind==1 && token)
                last_secure_token=(uint32_t)token;
            if(g) dlclose(g);
        }
    }
    if(lib) dlclose(lib);
    return ok;
}

int suez_trace_decode(void *handle,void *bits,void *frame,void *extra) {
 typedef int (*fn)(void *,void *,void *,void *);
 void *lib=dlopen("libvcodecdrv.so",RTLD_NOW|RTLD_NOLOAD);
 fn call=lib?(fn)dlsym(lib,"eVDecDrvDecodeEx"):NULL;
 if(!call) return -1;
 int rc=call(handle,bits,frame,extra);
 dlclose(lib);return rc;
}

int suez_trace_get(void *handle,unsigned int type,void *input,void *output) {
 typedef int (*fn)(void *,unsigned int,void *,void *);
 void *lib=dlopen("libvcodecdrv.so",RTLD_NOW|RTLD_NOLOAD); fn call=lib?(fn)dlsym(lib,"eVDecDrvGetParam"):NULL;
 if(!call) return -1;
 unsigned mapped=type==20?19:type==21?20:type; int rc=call(handle,mapped,input,output);
 dlclose(lib); return rc;
}

#include <android/fdsan.h>
#include <stdlib.h>
void *suez_fence_sp_destroy(void **sp) {
 void *obj=*sp; if(!obj) return sp;
 int old=__atomic_fetch_sub((int *)obj,1,__ATOMIC_RELEASE);
 if(old==1) {
  __atomic_thread_fence(__ATOMIC_ACQUIRE);
  int *fdp=(int *)((char *)obj+4); int fd=*fdp;
  if(fd>=0) {
   uint64_t expected=android_fdsan_create_owner_tag(ANDROID_FDSAN_OWNER_TYPE_UNIQUE_FD,(uintptr_t)fdp);
   uint64_t actual=android_fdsan_get_owner_tag(fd);
   if(actual==expected) android_fdsan_close_with_tag(fd,expected);
   else __android_log_print(6,"SuezFenceCompat","refusing to close unexpected fence owner");
  }
  typedef void (*delete_fn)(void *); delete_fn del=(delete_fn)dlsym(RTLD_DEFAULT,"_ZdlPv");
  if(del) del(obj); else free(obj);
 }
 return sp;
}
