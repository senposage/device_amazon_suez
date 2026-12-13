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
