/* Reuse the exact stock Bluetooth host ABI and M32 HID integration.
 * Reconnect the selected device or accept its pairing only after explicit confirmation.
 */
#include "m32-hid.h"
extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern char *dlerror(void);
extern unsigned int strlen(const char *);
extern int puts(const char *);
extern unsigned sleep(unsigned);
extern int usleep(unsigned);
extern void (*signal(int, void (*)(int)))(int);
static int adapter = -1, bonded, stop, reconnect, confirm, pairing;
static BtEnum pairing_variant;
static uint32_t pairing_value;
static BtAddress target;
static void confirmed(int sig) { (void)sig; __atomic_store_n(&confirm, 1, __ATOMIC_RELEASE); }
static void retry(int sig) { (void)sig; __atomic_store_n(&reconnect, 1, __ATOMIC_RELEASE); }
static void stopped(int sig) { (void)sig; __atomic_store_n(&stop, 1, __ATOMIC_RELEASE); }
static void state(BtEnum value) { __atomic_store_n(&adapter, value, __ATOMIC_RELEASE); printf("adapter=%d\n", value); fflush(0); }
static void properties(BtEnum status, int count, BtProperty *items)
{
    if (status || !items) return;
    for (int i = 0; i < count; ++i) {
        if(items[i].type==2 && items[i].length==6 && items[i].value) {
            const unsigned char *a=items[i].value;
            printf("LOCAL_ADDRESS=%02x:%02x:%02x:%02x:%02x:%02x\n",a[0],a[1],a[2],a[3],a[4],a[5]); fflush(0);
        }
        if (items[i].type != 8 || items[i].length < 0 || items[i].length % 6) continue;
        const BtAddress *addresses = items[i].value;
        for (int n = 0; addresses && n < items[i].length / 6; ++n) {
            bool same = true;
            for (int j = 0; j < 6; ++j) if (addresses[n].bytes[j] != target.bytes[j]) same = false;
            if (same) __atomic_store_n(&bonded, 1, __ATOMIC_RELEASE);
        }
    }
}
static void remote(BtEnum s, BtAddress *a, int n, BtProperty *p) { (void)s; (void)a; (void)n; (void)p; }
static void found(int n, BtProperty *p) { (void)n; (void)p; }
static void discovery(BtEnum s) { (void)s; }
static void pin(BtAddress *a, BtName *n, uint32_t c, bool m) { (void)a; (void)n; (void)c; (void)m; puts("Pairing requested; existing-bond reconnect only"); fflush(0); }
static void ssp(BtAddress *a, BtName *n, uint32_t c, BtEnum v, uint32_t k)
{
    (void)n; (void)c;
    if(!a) return;
    for(int i=0;i<6;++i) if(a->bytes[i]!=target.bytes[i]) return;
    if(v!=0 && v!=2) { puts("Unsupported pairing method; no automatic acceptance"); fflush(0); return; }
    pairing_variant=v; pairing_value=k;
    __atomic_store_n(&pairing,1,__ATOMIC_RELEASE);
    printf("PAIR_CONFIRM variant=%d passkey=%06u (SIGUSR2 only after user confirmation)\n",v,k); fflush(0);
}
static void bond(BtEnum s, BtAddress *a, BtEnum b)
{
    printf("bond status=%d state=%d\n",s,b); fflush(0);
    if(!a) return;
    for(int i=0;i<6;++i) if(a->bytes[i]!=target.bytes[i]) return;
    if(b==2 && !s) { __atomic_store_n(&bonded,1,__ATOMIC_RELEASE); __atomic_store_n(&reconnect,1,__ATOMIC_RELEASE); }
    if(b==0) { __atomic_store_n(&bonded,0,__ATOMIC_RELEASE); __atomic_store_n(&pairing,0,__ATOMIC_RELEASE); }
}
static void acl(BtEnum s, BtAddress *a, BtEnum b) { (void)a; printf("ACL status=%d state=%d\n", s,b); fflush(0); }
static void thread(BtEnum s) { (void)s; }
static bool alarm(uint64_t ms, bool wake, void (*cb)(void *), void *a) { (void)ms; (void)wake; (void)cb; (void)a; return false; }
static int wake(const char *n) { (void)n; return 1; }
static LenovoCallbacks callbacks = {
    .size=sizeof(callbacks), .adapter_state=state, .adapter_properties=properties,
    .remote_properties=remote, .device_found=found, .discovery_state=discovery,
    .pin_request=pin, .ssp_request=ssp, .bond_state=bond, .acl_state=acl, .thread_event=thread
};
static LenovoCallouts callouts = { .size=sizeof(callouts), .set_wake_alarm=alarm, .acquire_wake_lock=wake, .release_wake_lock=wake };
static int hex(char c) { if(c>='0'&&c<='9')return c-'0'; if(c>='a'&&c<='f')return c-'a'+10; if(c>='A'&&c<='F')return c-'A'+10; return -1; }
int probe_main(int argc, char **argv)
{
    if (argc != 2 || strlen(argv[1]) != 17) return 64;
    for (int i=0;i<6;++i) {
        int a=hex(argv[1][i*3]), b=hex(argv[1][i*3+1]);
        if(a<0||b<0||(i<5&&argv[1][i*3+2]!=':')) return 64;
        target.bytes[i]=(uint8_t)(a*16+b);
    }
    if(argv[1][17]) return 64;
    signal(2,stopped); signal(15,stopped); signal(10,retry); signal(12,confirmed);
    void *library=dlopen("libbluetooth.so",2);
    if(!library) { puts(dlerror()); return 1; }
    const LenovoCore *core=dlsym(library,"bluetoothInterface");
    if(!core||core->size!=sizeof(*core)||!core->init||!core->enable||!core->set_os_callouts||!core->get_adapter_property) return 2;
    int result=core->init(&callbacks,false);
    printf("native_init=%d\n",result); fflush(0);
    if(result||core->set_os_callouts(&callouts)||core->enable(false)) return 3;
    for(int i=0;i<300 && !__atomic_load_n(&stop,__ATOMIC_ACQUIRE) && __atomic_load_n(&adapter,__ATOMIC_ACQUIRE)!=1;++i) usleep(100000);
    if(__atomic_load_n(&adapter,__ATOMIC_ACQUIRE)!=1) return 4;
    core->get_adapter_property(2);
    char name[]="Lenovo M7 Debian";
    BtProperty label={.type=1,.length=sizeof(name)-1,.value=name};
    if(!core->set_adapter_property || core->set_adapter_property(&label)) return 5;
    int connectable=2;
    BtProperty scan={.type=7,.length=sizeof(connectable),.value=&connectable};
    if(!core->set_adapter_property || core->set_adapter_property(&scan)) return 5;
    if(core->get_adapter_property(8)) return 5;
    for(int i=0;i<50 && !__atomic_load_n(&bonded,__ATOMIC_ACQUIRE);++i) usleep(100000);
    if(m32_hid_init(core)) return 7;
    if(__atomic_load_n(&bonded,__ATOMIC_ACQUIRE)) m32_hid_connect(&target);
    else { puts("No saved bond for target; pair from phone and confirm passkey"); fflush(0); }
    while(!__atomic_load_n(&stop,__ATOMIC_ACQUIRE)) {
        if(__atomic_exchange_n(&confirm,0,__ATOMIC_ACQ_REL) && __atomic_load_n(&pairing,__ATOMIC_ACQUIRE)) {
            printf("confirmed pairing reply=%d\n",core->ssp_reply(&target,pairing_variant,1,pairing_value)); fflush(0);
            __atomic_store_n(&pairing,0,__ATOMIC_RELEASE);
        }
        if(__atomic_exchange_n(&reconnect,0,__ATOMIC_ACQ_REL) && __atomic_load_n(&bonded,__ATOMIC_ACQUIRE) && m32_hid_state()!=0) {
            printf("requested reconnect=%d\n",m32_hid_connect(&target)); fflush(0);
        }
        sleep(1);
    }
    m32_hid_disconnect(&target); m32_hid_cleanup(); core->disable(); sleep(2); core->cleanup();
    return 0;
}
