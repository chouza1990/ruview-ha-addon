/*
 * udpfilter - UDP pass-through that keeps only CSI frames of one subcarrier count.
 *
 * ESP32 CSI frames (ADR-018, magic 0xC5110001) carry n_subcarriers at bytes 6..7.
 * The RE750C extender alternates 64- and 128-subcarrier frames, which makes the
 * derived variance/motion series bimodal. This filter listens on --listen and
 * forwards to --forward, dropping CSI frames whose subcarrier count != --keep.
 * Non-CSI datagrams are forwarded untouched.
 *
 * usage: udpfilter <listen_port> <forward_ip:port> <keep_subcarriers|0=all>
 */
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

static volatile sig_atomic_t g_stop = 0;
static void on_sig(int s) { (void)s; g_stop = 1; }

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: %s <listen_port> <forward_ip:port> <keep_subcarriers|0=all>\n", argv[0]);
        return 2;
    }
    long listen_port = strtol(argv[1], NULL, 10);
    char *hostport = argv[2];
    long keep = strtol(argv[3], NULL, 10);

    char *colon = strrchr(hostport, ':');
    if (!colon) { fprintf(stderr, "bad forward address: %s\n", hostport); return 2; }
    *colon = 0;
    long fwd_port = strtol(colon + 1, NULL, 10);

    signal(SIGTERM, on_sig);
    signal(SIGINT, on_sig);

    int in = socket(AF_INET, SOCK_DGRAM, 0);
    if (in < 0) { perror("socket in"); return 1; }
    int one = 1;
    setsockopt(in, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    struct sockaddr_in la = {0};
    la.sin_family = AF_INET;
    la.sin_addr.s_addr = htonl(INADDR_ANY);
    la.sin_port = htons((uint16_t)listen_port);
    if (bind(in, (struct sockaddr *)&la, sizeof la) < 0) { perror("bind in"); return 1; }
    struct timeval tv = {1, 0};
    setsockopt(in, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);

    int out = socket(AF_INET, SOCK_DGRAM, 0);
    if (out < 0) { perror("socket out"); return 1; }
    struct sockaddr_in fa = {0};
    fa.sin_family = AF_INET;
    fa.sin_port = htons((uint16_t)fwd_port);
    if (inet_pton(AF_INET, hostport, &fa.sin_addr) != 1) { fprintf(stderr, "bad forward ip: %s\n", hostport); return 2; }

    fprintf(stderr, "[udpfilter] %ld -> %s:%ld  keep_subcarriers=%ld (0=all)\n",
            listen_port, hostport, fwd_port, keep);

    unsigned char buf[4096];
    unsigned long long recv_n = 0, fwd_n = 0, drop_n = 0, other_n = 0, last_report = 0;
    for (;;) {
        ssize_t n = recvfrom(in, buf, sizeof buf, 0, NULL, NULL);
        if (n < 0) {
            if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) {
                if (g_stop) break;
                continue;
            }
            perror("recvfrom"); break;
        }
        recv_n++;
        if (keep != 0 && n >= 20) {
            uint32_t magic = (uint32_t)buf[0] | ((uint32_t)buf[1] << 8) |
                             ((uint32_t)buf[2] << 16) | ((uint32_t)buf[3] << 24);
            if (magic == 0xC5110001u) {
                unsigned ns = (unsigned)buf[6] | ((unsigned)buf[7] << 8);
                if ((long)ns != keep) { drop_n++; goto report; }
            } else {
                other_n++;
            }
        }
        if (sendto(out, buf, (size_t)n, 0, (struct sockaddr *)&fa, sizeof fa) < 0) {
            perror("sendto");
        } else {
            fwd_n++;
        }
    report:
        if (recv_n - last_report >= 2000) {
            last_report = recv_n;
            fprintf(stderr, "[udpfilter] recv=%llu fwd=%llu drop=%llu other=%llu\n",
                    recv_n, fwd_n, drop_n, other_n);
        }
    }
    fprintf(stderr, "[udpfilter] stop recv=%llu fwd=%llu drop=%llu other=%llu\n",
            recv_n, fwd_n, drop_n, other_n);
    return 0;
}
