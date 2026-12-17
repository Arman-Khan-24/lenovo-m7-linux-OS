#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

int main(void)
{
    char cmdline[4096];
    FILE *cmd = fopen("/proc/1/comm", "r");
    if (!cmd || !fgets(cmdline, sizeof(cmdline), cmd) || strncmp(cmdline, "m7-init", 7))
        return 1;
    fclose(cmd);
    int socket_fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
    if (socket_fd < 0) {
        perror("logdw socket");
        return 1;
    }
    struct sockaddr_un address = { .sun_family = AF_UNIX, .sun_path = "/dev/socket/logdw" };
    if (bind(socket_fd, (struct sockaddr *)&address, sizeof(address))) {
        perror(address.sun_path);
        close(socket_fd);
        return 1;
    }
    setvbuf(stdout, NULL, _IOLBF, 0);
    for (;;) {
        /* Android Pie logdw header (11), priority (1), tag, body. */
        char packet[4096];
        ssize_t size = recv(socket_fd, packet, sizeof(packet), 0);
        if (size < 0 && errno == EINTR)
            continue;
        if (size <= 0)
            break;
        if (size <= 12 || (unsigned char)packet[11] > 7)
            continue;
        const char *tag = packet + 12;
        const char *body = memchr(tag, 0, (size_t)size - 12);
        if (!body || ++body >= packet + size)
            continue;
        if (strstr(tag, "bt_") || strstr(tag, "btif") || strstr(tag, "Bluetooth") ||
            strstr(tag, "WMT") || strstr(tag, "wmt") || strstr(tag, "SDP") || strstr(tag, "L2CAP") || strstr(tag, "hwservicemanager")) {
            int length = (int)(packet + size - body);
            printf("ANDROID_LOG %s %.*s\n", tag, length, body);
        }
    }
    close(socket_fd);
    return 1;
}
