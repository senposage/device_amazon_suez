#include <android/log.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include "ion.h"
#include "ion_drv.h"

struct dest_desc { uint32_t type; uintptr_t target; uint32_t max_length; uint32_t offset; };
struct native_buffer { int version; int fds; int ints; int data[]; };
typedef int (*method)(void*,uint32_t,const uint8_t*,uint32_t,bool,const uint8_t*,uint32_t,const struct dest_desc*,uint8_t);

static method original_decrypt;
static pthread_once_t resolve_once = PTHREAD_ONCE_INIT;
static void resolve_decrypt(void) {
    void *lib = dlopen("liboemcrypto.so", RTLD_NOW | RTLD_NOLOAD);
    if (lib) original_decrypt = (method)dlsym(lib, "_ZN12MTKTEEClient10DecryptCTREjPKhjbS1_jPK24OEMCrypto_DestBufferDesch");
}

int secure_decrypt(void *,uint32_t,const uint8_t*,uint32_t,bool,const uint8_t*,uint32_t,const struct dest_desc*,uint8_t)
 __asm__("_ZN12MTKTEEClient10DecryptCTREjPKhjbS1_jPK24OEMCrypto_DestBufferDesch");

int secure_decrypt(void *self,uint32_t session,const uint8_t *input,uint32_t length,bool encrypted,
                   const uint8_t *iv,uint32_t block,const struct dest_desc *dest,uint8_t flags) {
    pthread_once(&resolve_once, resolve_decrypt);
    method original = original_decrypt;
    if (!original) return 29;
    if (!dest || dest->type!=1 || !dest->target)
        return original(self,session,input,length,encrypted,iv,block,dest,flags);

    const struct native_buffer *native=(const struct native_buffer *)dest->target;
    if(native->version!=12 || native->fds!=1 || native->ints!=0) {
        __android_log_print(6,"SuezDRMCompat","invalid secure native handle");
        return 29;
    }
    int ion=open("/dev/ion",O_RDWR|O_CLOEXEC);
    if (ion<0) { __android_log_print(6,"SuezDRMCompat","open ion failed %d",errno); return 29; }
    struct ion_fd_data imported={.fd=native->data[0]};
    if(ioctl(ion,ION_IOC_IMPORT,&imported)<0) {
        __android_log_print(6,"SuezDRMCompat","secure import failed %d",errno);
        close(ion); return 29;
    }
    ion_sys_data_t params={0};
    params.sys_cmd=ION_SYS_GET_SECURE_HANDLE;
    params.get_phys_param.handle=imported.handle;
    struct ion_custom_data custom={.cmd=ION_CMD_SYSTEM,.arg=(unsigned long)&params};
    int result=29;
    if(ioctl(ion,ION_IOC_CUSTOM,&custom)<0 || !params.get_phys_param.phy_addr ||
       dest->offset>params.get_phys_param.len ||
       dest->max_length>params.get_phys_param.len-dest->offset ||
       length>dest->max_length) {
        __android_log_print(6,"SuezDRMCompat","secure handle validation failed errno=%d",errno);
    } else {
        struct dest_desc translated=*dest;
        translated.target=params.get_phys_param.phy_addr;
        result=original(self,session,input,length,encrypted,iv,block,&translated,flags);
    }
    struct ion_handle_data release={.handle=imported.handle};
    if(ioctl(ion,ION_IOC_FREE,&release)<0)
        __android_log_print(6,"SuezDRMCompat","secure import release failed %d",errno);
    close(ion);
    return result;
}
