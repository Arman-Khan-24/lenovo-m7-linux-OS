/* Minimal Bionic Audio HAL bridge for Lenovo Tab M7 (audio.primary.mt6580.so).
 * Avoids Android audioserver/framework and avoids ALSA mmap kernel crashes.
 */
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

extern void *dlopen(const char *, int);
extern void *dlsym(void *, const char *);
extern char *dlerror(void);
extern int printf(const char *, ...);
extern int puts(const char *);
extern int fflush(void *);
extern void *memset(void *, int, size_t);
extern void *memcpy(void *, const void *, size_t);
extern int strcmp(const char *, const char *);
extern unsigned int strlen(const char *);
extern int atoi(const char *);
extern unsigned sleep(unsigned);
extern int usleep(unsigned);
extern int socket(int, int, int);
extern int connect(int, const void *, unsigned int);
extern int read(int, void *, size_t);
extern int close(int);
extern void (*signal(int, void (*)(int)))(int);

struct hw_module_t;
struct hw_device_t;

struct hw_module_methods_t {
    int (*open)(const struct hw_module_t *module, const char *id, struct hw_device_t **device);
};

struct hw_module_t {
    uint32_t tag;
    uint16_t module_api_version;
    uint16_t hal_api_version;
    const char *id;
    const char *name;
    const char *author;
    struct hw_module_methods_t *methods;
    void *dso;
    uint32_t reserved[32 - 7];
};

struct hw_device_t {
    uint32_t tag;
    uint32_t version;
    struct hw_module_t *module;
    uint32_t reserved[12];
    int (*close)(struct hw_device_t *device);
};

struct audio_offload_info_t {
    uint16_t version;
    uint16_t size;
    uint32_t sample_rate;
    uint32_t channel_mask;
    uint32_t format;
    int32_t stream_type;
    uint32_t bit_rate;
    int64_t duration_us;
    bool has_video;
    bool is_streaming;
    uint32_t bit_width;
    uint32_t offload_buffer_size;
    int32_t usage;
} __attribute__((aligned(8)));

struct audio_config_t {
    uint32_t sample_rate;
    uint32_t channel_mask;
    uint32_t format;
    struct audio_offload_info_t offload_info;
    size_t frame_count;
};

struct audio_stream_t {
    uint32_t (*get_sample_rate)(const struct audio_stream_t *stream);
    int (*set_sample_rate)(struct audio_stream_t *stream, uint32_t rate);
    size_t (*get_buffer_size)(const struct audio_stream_t *stream);
    uint32_t (*get_channels)(const struct audio_stream_t *stream);
    uint32_t (*get_format)(const struct audio_stream_t *stream);
    int (*set_format)(struct audio_stream_t *stream, uint32_t format);
    int (*standby)(struct audio_stream_t *stream);
    int (*dump)(const struct audio_stream_t *stream, int fd);
    uint32_t (*get_device)(const struct audio_stream_t *stream);
    int (*set_device)(struct audio_stream_t *stream, uint32_t device);
    int (*set_parameters)(struct audio_stream_t *stream, const char *kv_pairs);
    char *(*get_parameters)(const struct audio_stream_t *stream, const char *keys);
    int (*add_audio_effect)(const struct audio_stream_t *stream, void *effect);
    int (*remove_audio_effect)(const struct audio_stream_t *stream, void *effect);
};

struct audio_stream_out_t {
    struct audio_stream_t common;
    uint32_t (*get_latency)(const struct audio_stream_out_t *stream);
    int (*set_volume)(struct audio_stream_out_t *stream, float left, float right);
    int32_t (*write)(struct audio_stream_out_t *stream, const void *buffer, size_t bytes);
    int (*get_render_position)(const struct audio_stream_out_t *stream, uint32_t *dsp_frames);
    int (*get_next_write_timestamp)(const struct audio_stream_out_t *stream, int64_t *timestamp);
    int (*set_callback)(struct audio_stream_out_t *stream, void *cb, void *cookie);
    int (*pause)(struct audio_stream_out_t *stream);
    int (*resume)(struct audio_stream_out_t *stream);
    int (*drain)(struct audio_stream_out_t *stream, int type);
    int (*flush)(struct audio_stream_out_t *stream);
    int (*get_presentation_position)(const struct audio_stream_out_t *stream, uint64_t *frames, void *ts);
};

struct audio_hw_device_t {
    struct hw_device_t common;
    uint32_t (*get_supported_devices)(const struct audio_hw_device_t *dev);
    int (*init_check)(const struct audio_hw_device_t *dev);
    int (*set_voice_volume)(struct audio_hw_device_t *dev, float volume);
    int (*set_master_volume)(struct audio_hw_device_t *dev, float volume);
    int (*get_master_volume)(struct audio_hw_device_t *dev, float *volume);
    int (*set_mode)(struct audio_hw_device_t *dev, int mode);
    int (*set_mic_mute)(struct audio_hw_device_t *dev, bool state);
    int (*get_mic_mute)(const struct audio_hw_device_t *dev, bool *state);
    int (*set_parameters)(struct audio_hw_device_t *dev, const char *kv_pairs);
    char *(*get_parameters)(const struct audio_hw_device_t *dev, const char *keys);
    size_t (*get_input_buffer_size)(const struct audio_hw_device_t *dev, const struct audio_config_t *config);
    int (*open_output_stream)(struct audio_hw_device_t *dev, int handle, uint32_t devices,
                              uint32_t flags, struct audio_config_t *config,
                              struct audio_stream_out_t **stream_out, const char *address);
    void (*close_output_stream)(struct audio_hw_device_t *dev, struct audio_stream_out_t *stream_out);
    int (*open_input_stream)(struct audio_hw_device_t *dev, int handle, uint32_t devices,
                             struct audio_config_t *config, void **stream_in,
                             uint32_t flags, const char *address, int source);
    void (*close_input_stream)(struct audio_hw_device_t *dev, void *stream_in);
    int (*dump)(const struct audio_hw_device_t *dev, int fd);
    int (*set_master_mute)(struct audio_hw_device_t *dev, bool mute);
    int (*get_master_mute)(const struct audio_hw_device_t *dev, bool *mute);
};

struct sockaddr_un {
    uint16_t sun_family;
    char sun_path[108];
};

static volatile int stop_flag = 0;
static void on_sig(int sig) { (void)sig; __atomic_store_n(&stop_flag, 1, __ATOMIC_RELEASE); }

/* 48000 / 880 = 54.545 frames/cycle; precomputed 64-entry LUT avoids libm dependency. */
static int16_t sin_lut(uint32_t phase)
{
    static const int16_t q[17] = {
        0, 1608, 3201, 4762, 6278, 7734, 9115, 10409, 11602,
        12684, 13644, 14472, 15161, 15703, 16094, 16330, 16384
    };
    uint32_t idx = (phase >> 26) & 63U;
    uint32_t quad = idx >> 4;
    uint32_t off = idx & 15U;
    int16_t v;
    if (quad == 0) v = q[off];
    else if (quad == 1) v = q[16 - off];
    else if (quad == 2) v = -q[off];
    else v = -q[16 - off];
    return v;
}

static int connect_unix(const char *path)
{
    if (strlen(path) >= 107) return -1;
    int fd = socket(1 /* AF_UNIX */, 1 /* SOCK_STREAM */, 0);
    if (fd < 0) return -1;
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = 1;
    memcpy(addr.sun_path, path, strlen(path) + 1);
    if (connect(fd, &addr, sizeof(addr)) < 0) {
        close(fd);
        return -1;
    }
    return fd;
}

static int is_silent(const int16_t *pcm, size_t samples)
{
    for (size_t i = 0; i < samples; ++i) {
        if (pcm[i] > 4 || pcm[i] < -4) return 0;
    }
    return 1;
}

int probe_main(int argc, char **argv)
{
    if (argc < 2) {
        puts("Usage: m7-audio-hal --selftest | play <unix-socket>");
        return 64;
    }
    signal(2, on_sig);
    signal(15, on_sig);
    signal(13, (void (*)(int))1); /* SIG_IGN for SIGPIPE */

    void *lib = dlopen("/vendor/lib/hw/audio.primary.mt6580.so", 2 /* RTLD_NOW */);
    if (!lib) {
        printf("dlopen failed: %s\n", dlerror());
        return 1;
    }
    struct hw_module_t *hmi = dlsym(lib, "HMI");
    if (!hmi || !hmi->methods || !hmi->methods->open) {
        puts("Missing HMI symbol");
        return 2;
    }
    printf("HMI id=%s name=%s api=0x%x\n", hmi->id ? hmi->id : "?", hmi->name ? hmi->name : "?", hmi->module_api_version);
    fflush(0);

    struct hw_device_t *raw_dev = NULL;
    int rc = hmi->methods->open(hmi, "audio_hw_if", &raw_dev);
    if (rc != 0 || !raw_dev) {
        printf("HMI open failed rc=%d\n", rc);
        return 3;
    }
    struct audio_hw_device_t *dev = (struct audio_hw_device_t *)raw_dev;
    printf("audio_hw_device version=0x%x init_check=%d\n",
           dev->common.version, dev->init_check ? dev->init_check(dev) : -1);
    fflush(0);

    if (dev->set_mode) dev->set_mode(dev, 0 /* AUDIO_MODE_NORMAL */);
    if (dev->set_parameters) dev->set_parameters(dev, "screen_state=true");
    if (dev->set_master_mute) dev->set_master_mute(dev, false);
    if (dev->set_master_volume) dev->set_master_volume(dev, 1.0f);

    struct audio_config_t cfg;
    memset(&cfg, 0, sizeof(cfg));
    cfg.sample_rate = 48000;
    cfg.channel_mask = 0x3; /* AUDIO_CHANNEL_OUT_STEREO */
    cfg.format = 0x1;       /* AUDIO_FORMAT_PCM_16_BIT */

    struct audio_stream_out_t *out = NULL;
    /* AUDIO_DEVICE_OUT_SPEAKER = 2, AUDIO_OUTPUT_FLAG_NONE = 0 */
    rc = dev->open_output_stream(dev, 1, 2, 0, &cfg, &out, NULL);
    if (rc != 0 || !out) {
        printf("open_output_stream failed rc=%d\n", rc);
        return 4;
    }
    size_t buf_sz = out->common.get_buffer_size(&out->common);
    printf("stream rate=%u fmt=0x%x ch=0x%x buf=%u latency=%u\n",
           out->common.get_sample_rate(&out->common),
           out->common.get_format(&out->common),
           out->common.get_channels(&out->common),
           (unsigned)buf_sz,
           out->get_latency ? out->get_latency(out) : 0);
    fflush(0);

    if (out->set_volume) out->set_volume(out, 1.0f, 1.0f);
    if (out->common.set_parameters) out->common.set_parameters(&out->common, "routing=2");

    if (strcmp(argv[1], "--selftest") == 0) {
        int16_t blk[1024 * 2]; /* 4096 bytes matching buf_sz */
        uint32_t phase = 0;
        const uint32_t step = (uint32_t)((880ULL << 32) / 48000ULL);
        puts("Playing 880 Hz tone via audio.primary.mt6580.so...");
        fflush(0);
        for (int iter = 0; iter < 94 && !__atomic_load_n(&stop_flag, __ATOMIC_ACQUIRE); ++iter) {
            for (int i = 0; i < 1024; ++i) {
                int16_t s = sin_lut(phase);
                phase += step;
                blk[2 * i] = s;
                blk[2 * i + 1] = s;
            }
            int32_t w = out->write(out, blk, sizeof(blk));
            if (w < 0) {
                printf("write failed rc=%d\n", w);
                break;
            }
        }
        out->common.standby(&out->common);
        dev->close_output_stream(dev, out);
        dev->common.close(&dev->common);
        puts("Selftest complete");
        return 0;
    }

    if (strcmp(argv[1], "play") == 0 && argc >= 3) {
        const char *sock_path = argv[2];
        int active = 0;
        int silent_blocks = 0;
        int16_t blk[1024 * 2];
        while (!__atomic_load_n(&stop_flag, __ATOMIC_ACQUIRE)) {
            int fd = connect_unix(sock_path);
            if (fd < 0) {
                if (active) {
                    out->common.standby(&out->common);
                    active = 0;
                }
                usleep(200000);
                continue;
            }
            while (!__atomic_load_n(&stop_flag, __ATOMIC_ACQUIRE)) {
                size_t got = 0;
                while (got < sizeof(blk)) {
                    int r = read(fd, (char *)blk + got, sizeof(blk) - got);
                    if (r <= 0) { got = 0; break; }
                    got += (size_t)r;
                }
                if (got != sizeof(blk)) break;
                if (is_silent(blk, 1024 * 2)) {
                    if (active) {
                        if (++silent_blocks > 140) { /* ~3s of 21.3ms blocks */
                            out->common.standby(&out->common);
                            active = 0;
                            silent_blocks = 0;
                        } else {
                            out->write(out, blk, sizeof(blk));
                        }
                    }
                } else {
                    silent_blocks = 0;
                    active = 1;
                    out->write(out, blk, sizeof(blk));
                }
            }
            close(fd);
        }
        if (active) out->common.standby(&out->common);
        dev->close_output_stream(dev, out);
        dev->common.close(&dev->common);
        return 0;
    }

    dev->close_output_stream(dev, out);
    dev->common.close(&dev->common);
    return 64;
}
