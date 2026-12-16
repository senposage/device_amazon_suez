#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <android/log.h>
#include <string.h>
#include <OMX_Component.h>
struct usage_params { OMX_U32 size; OMX_VERSIONTYPE version; OMX_U32 port; OMX_U32 usage; };
static OMX_ERRORTYPE (*original_extension)(OMX_HANDLETYPE, OMX_STRING, OMX_INDEXTYPE *);
static OMX_ERRORTYPE (*original_parameter)(OMX_HANDLETYPE, OMX_INDEXTYPE, OMX_PTR);
static OMX_INDEXTYPE usage_index=(OMX_INDEXTYPE)0;
static OMX_ERRORTYPE secure_extension(OMX_HANDLETYPE c, OMX_STRING name, OMX_INDEXTYPE *index) {
    OMX_ERRORTYPE rc=original_extension(c,name,index);
    if (!strcmp(name,"OMX.google.android.index.getAndroidNativeBufferUsage") && rc==OMX_ErrorNone) {
        usage_index=*index;
    }
    return rc;
}
static OMX_ERRORTYPE secure_parameter(OMX_HANDLETYPE c, OMX_INDEXTYPE idx, OMX_PTR data) {
    OMX_ERRORTYPE rc=original_parameter(c,idx,data);
    if (rc==OMX_ErrorNone && idx==OMX_IndexParamPortDefinition && data) {
        OMX_PARAM_PORTDEFINITIONTYPE *port=(OMX_PARAM_PORTDEFINITIONTYPE *)data;
        if (port->nPortIndex==1 && port->nBufferCountMin==3 && port->nBufferCountActual>=5)
            port->nBufferCountMin=5;
    }
    if(rc==OMX_ErrorNone && usage_index && idx==usage_index && data) {
        struct usage_params *p=(struct usage_params *)data;
        if(p->size>=sizeof(*p) && p->port==1) {
            p->usage &= ~0x10000033U; p->usage |= 0x01000000U;
            p->usage |= 0x4000U;
        }
    }
    return rc;
}
/* This layout is specific to the checked-in Suez AVC decoder. Android 11's
 * SurfaceTexture may require more buffers than the decoder's default pool.
 * Allow its own port-definition code to accept the request, then synchronize
 * the count used by UseBuffer, which otherwise remains at the old value. */
static OMX_ERRORTYPE (*normal_set_parameter)(OMX_HANDLETYPE, OMX_INDEXTYPE, OMX_PTR);
static OMX_ERRORTYPE suez_normal_set_parameter(OMX_HANDLETYPE h, OMX_INDEXTYPE index, OMX_PTR data) {
    OMX_COMPONENTTYPE *component = h;
    OMX_PARAM_PORTDEFINITIONTYPE *port = data;
    if (index == OMX_IndexParamPortDefinition && port && port->nPortIndex == 1 && component->pComponentPrivate) {
        unsigned char *state = component->pComponentPrivate;
        OMX_U32 *actual = (OMX_U32 *)(state + 500);
        OMX_U32 *registered = (OMX_U32 *)(state + 592);
        OMX_U32 *populated = (OMX_U32 *)(state + 516);
        OMX_U32 *extra = (OMX_U32 *)(state + 5184);
        OMX_U32 requested = port->nBufferCountActual;
        if (*actual == 6 && *registered == 0 && *populated == 0 && *extra == 0 &&
            port->nBufferCountMin == 3 && requested >= 7 && requested <= 10 &&
            port->format.video.nFrameWidth == *(OMX_U32 *)(state + 532) &&
            port->format.video.nFrameHeight == *(OMX_U32 *)(state + 536)) {
            *extra = requested - *actual;
            OMX_ERRORTYPE rc = normal_set_parameter(h, index, data);
            if (rc != OMX_ErrorNone) {
                *extra = 0;
            } else if (*actual == 6 && *registered == 0 && *populated == 0) {
                *actual = requested;
            }
            return rc;
        }
    }
    return normal_set_parameter(h, index, data);
}

struct pending { void *component; void *library; };
static struct pending pending[64];
static pthread_mutex_t lock=PTHREAD_MUTEX_INITIALIZER;
void *MtkOmxComponentCreate(const char *name) {
    const char *library=strcmp(name,"OMX.MTK.VIDEO.DECODER.AVC.secure")==0
        ? "libsuez_wv_karnak.so" : "libsuez_vdec_original.so";
    void *lib=dlopen(library,RTLD_NOW|RTLD_LOCAL);
    if(!lib) { __android_log_print(4,"SuezDecoderCompat","suez-decoder: load %s failed: %s\n",library,dlerror()); return NULL; }
    void *(*create)(const char *)=dlsym(lib,"MtkOmxComponentCreate");
    if(!create) { __android_log_print(4,"SuezDecoderCompat","suez-decoder: create symbol missing\n"); dlclose(lib); return NULL; }
    void *component=create(name);
    if(!component) { __android_log_print(4,"SuezDecoderCompat","suez-decoder: create %s failed\n",name); dlclose(lib); return NULL; }
    if (!strcmp(name, "OMX.MTK.VIDEO.DECODER.AVC.secure")) {
        OMX_COMPONENTTYPE *codec = (OMX_COMPONENTTYPE *)component;
        original_extension = codec->GetExtensionIndex;
        original_parameter = codec->GetParameter;
        codec->GetExtensionIndex = secure_extension;
        codec->GetParameter = secure_parameter;
    } else if (!strcmp(name, "OMX.MTK.VIDEO.DECODER.AVC")) {
        OMX_COMPONENTTYPE *codec = (OMX_COMPONENTTYPE *)component;
        normal_set_parameter = codec->SetParameter;
        codec->SetParameter = suez_normal_set_parameter;
    }
    pthread_mutex_lock(&lock);
    unsigned i;
    for(i=0;i<64;i++) if(!pending[i].component) { pending[i].component=component; pending[i].library=lib; break; }
    pthread_mutex_unlock(&lock);
    if(i==64) { __android_log_print(4,"SuezDecoderCompat","suez-decoder: pending table full\n"); return NULL; }
    return component;
}
void MtkOmxSetCoreGlobal(void *component,void *global) {
    void *lib=NULL;
    pthread_mutex_lock(&lock);
    for(unsigned i=0;i<64;i++) if(pending[i].component==component) {
        lib=pending[i].library; pending[i].component=NULL; pending[i].library=NULL; break;
    }
    pthread_mutex_unlock(&lock);
    if(!lib) { __android_log_print(4,"SuezDecoderCompat","suez-decoder: component mapping missing\n"); return; }
    void (*set_global)(void *,void *)=dlsym(lib,"MtkOmxSetCoreGlobal");
    if(!set_global) { __android_log_print(4,"SuezDecoderCompat","suez-decoder: core global symbol missing\n"); return; }
    set_global(component,global);
}
