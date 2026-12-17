#define _POSIX_C_SOURCE 200809L
#define _XOPEN_SOURCE 700

#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <limits.h>
#include <linux/input.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

struct capture {
    char path[PATH_MAX];
    int fd;
    bool down[KEY_MAX + 1];
};

static uint64_t monotonic_ms(void)
{
    struct timespec now;
    if (clock_gettime(CLOCK_MONOTONIC, &now) < 0)
        return 0;
    return (uint64_t)now.tv_sec * 1000 + now.tv_nsec / 1000000;
}

static bool in_standalone(void)
{
    FILE *command_line = fopen("/proc/1/comm", "r");
    if (!command_line)
        return false;
    char buffer[4096];
    bool guest = fgets(buffer, sizeof(buffer), command_line) &&
                 !strncmp(buffer, "m7-init", 7);
    fclose(command_line);
    return guest;
}

static void open_new(struct capture *devices, size_t capacity)
{
    glob_t entries;
    if (glob("/sys/class/input/event*/device", 0, NULL, &entries))
        return;
    for (size_t i = 0; i < entries.gl_pathc; ++i) {
        char sysfs[PATH_MAX];
        const char *fixture_parent = "/sys/devices/virtual/misc/uhid/";
        const char *path = entries.gl_pathv[i];
        if (!realpath(path, sysfs) || strncmp(sysfs, fixture_parent, strlen(fixture_parent)))
            continue;

        const char *event = path + strlen("/sys/class/input/");
        size_t event_length = strcspn(event, "/");
        char node[PATH_MAX];
        snprintf(node, sizeof(node), "/dev/input/%.*s", (int)event_length, event);
        int slot = -1;
        bool already_open = false;
        for (size_t j = 0; j < capacity; ++j) {
            if (devices[j].fd < 0)
                slot = (int)j;
            else if (!strcmp(devices[j].path, node))
                already_open = true;
        }
        if (already_open || slot < 0)
            continue;

        int fd = open(node, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
        if (fd < 0)
            continue;
        struct input_id id;
        struct stat metadata;
        char name[256] = {0};
        if (fstat(fd, &metadata) != 0 || ioctl(fd, EVIOCGID, &id) != 0 ||
            id.bustype != BUS_BLUETOOTH || ioctl(fd, EVIOCGNAME(sizeof(name)), name) < 0) {
            close(fd);
            continue;
        }
        struct capture *device = &devices[slot];
        device->fd = fd;
        memcpy(device->path, node, strlen(node) + 1);
        memset(device->down, 0, sizeof(device->down));
        enum { BITS_PER_WORD = sizeof(unsigned long) * CHAR_BIT };
        unsigned long keys[KEY_MAX / BITS_PER_WORD + 1] = {0};
        int held = -1;
        if (ioctl(fd, EVIOCGKEY(sizeof(keys)), keys) >= 0) {
            held = 0;
            for (unsigned key = 0; key <= KEY_MAX; ++key) {
                bool down = keys[key / BITS_PER_WORD] & (1UL << (key % BITS_PER_WORD));
                device->down[key] = down;
                held += down;
            }
        }
        printf("EVDEV ADDED node=%s bus=%04x vendor=%04x product=%04x mode=%04o held=%d name=%s parent=%s\n",
               node, id.bustype, id.vendor, id.product, metadata.st_mode & 0777, held, name, sysfs);
    }
    globfree(&entries);
}

static bool read_events(struct capture *device)
{
    struct input_event events[16];
    ssize_t count;
    while ((count = read(device->fd, events, sizeof(events))) > 0) {
        if (count % sizeof(*events))
            return false;
        for (size_t i = 0; i < (size_t)count / sizeof(*events); ++i) {
            const struct input_event *event = &events[i];
            if (event->type == EV_KEY && event->code <= KEY_MAX) {
                if ((event->value == 0 || event->value == 1) &&
                    device->down[event->code] == (bool)event->value)
                    printf("EVDEV DUPLICATE node=%s code=%u value=%d\n",
                           device->path, event->code, event->value);
                if (event->value == 0 || event->value == 1)
                    device->down[event->code] = (bool)event->value;
            }
            if (event->type == EV_KEY || event->type == EV_REL ||
                (event->type == EV_SYN && event->code == SYN_DROPPED))
                printf("EVDEV EVENT node=%s type=%u code=%u value=%d\n",
                       device->path, event->type, event->code, event->value);
        }
    }
    return count < 0 && (errno == EAGAIN || errno == EINTR);
}

int main(int argc, char **argv)
{
    if (!in_standalone()) {
        fputs("evdev-watch requires standalone Linux PID1\n", stderr);
        return 1;
    }
    char *end;
    unsigned long seconds = argc == 2 ? strtoul(argv[1], &end, 10) : 0;
    if (!seconds || seconds > 180 || *end)
        return 2;
    setvbuf(stdout, NULL, _IOLBF, 0);
    struct capture devices[8];
    for (size_t i = 0; i < 8; ++i)
        devices[i].fd = -1;
    uint64_t deadline = monotonic_ms() + seconds * 1000;
    const struct timespec rescan = { .tv_nsec = 20000000 };
    do {
        open_new(devices, 8);
        for (size_t i = 0; i < 8; ++i) {
            struct capture *device = &devices[i];
            if (device->fd < 0 || read_events(device))
                continue;
            printf("EVDEV REMOVED node=%s", device->path);
            for (unsigned key = 0; key <= KEY_MAX; ++key) {
                if (device->down[key])
                    printf(" last-seen-down=%u", key);
            }
            putchar('\n');
            close(device->fd);
            device->fd = -1;
        }
        nanosleep(&rescan, NULL);
    } while (monotonic_ms() < deadline);
    return 0;
}
