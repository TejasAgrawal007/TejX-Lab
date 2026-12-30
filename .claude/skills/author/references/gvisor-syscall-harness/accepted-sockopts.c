/* What an accepted TCP socket has of its listener's options, printed one row at a time.
 *
 * MOMENT: the option is `first` when the client connects and `second` before accept(). `waiting` is what the
 *         accepted socket has. `deferred` is the same with TCP_DEFER_ACCEPT, changed before the first data.
 * EDGE:   the option has a special value (zero, negative, too large) before bind().
 *
 * Run it on Linux, on the pin and on a solution with three-ways.sh, and compare with compare-sockopts.py.
 * For another feature that copies state from one object to another, change the table and the three moments. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <linux/in6.h>
#include <linux/tcp.h>
#include <netinet/ip.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>
#ifndef IPV6_UNICAST_HOPS
#define IPV6_UNICAST_HOPS 16
#endif

enum kind { INT, LINGER_ON, LINGER_OFF, SECONDS, MICROSECONDS };
struct option { const char *name; int level, number; enum kind kind; int first, second; int edges[8], count; };
#define ROW(level, number, kind, first, second, ...) \
  {#number, level, number, kind, first, second, {__VA_ARGS__}, sizeof((int[]){__VA_ARGS__}) / sizeof(int)}
#define FLAG(level, number) {#number, level, number, INT, 1, 0, {0, 2, -1}, 3}
static const struct option options[] = {
  ROW(SOL_SOCKET, SO_SNDBUF, INT, 30000, 40000, 0, 1, -1, 1 << 30), ROW(SOL_SOCKET, SO_RCVBUF, INT, 30000, 40000, 0, 1, -1, 1 << 30),
  ROW(SOL_SOCKET, SO_LINGER, LINGER_ON, 7, 9, 0, -1, 100000), ROW(SOL_SOCKET, SO_LINGER, LINGER_OFF, 0, 0, 0, 5),
  ROW(SOL_SOCKET, SO_RCVTIMEO, SECONDS, 3, 8, 0, -1, 2147483647), ROW(SOL_SOCKET, SO_SNDTIMEO, SECONDS, 3, 8, 0, -1, 2147483647),
  ROW(SOL_SOCKET, SO_RCVTIMEO, MICROSECONDS, 0, 0, 1, 123456, -5), ROW(SOL_SOCKET, SO_SNDTIMEO, MICROSECONDS, 0, 0, 1, 123456, -5),
  FLAG(SOL_SOCKET, SO_TIMESTAMP), FLAG(SOL_SOCKET, SO_KEEPALIVE), FLAG(SOL_SOCKET, SO_OOBINLINE), FLAG(SOL_SOCKET, SO_REUSEADDR),
  FLAG(SOL_SOCKET, SO_REUSEPORT), FLAG(SOL_SOCKET, SO_BROADCAST), ROW(SOL_SOCKET, SO_MARK, INT, 3, 5, 0, -1),
  ROW(SOL_SOCKET, SO_PRIORITY, INT, 3, 5, 0, 7), ROW(SOL_SOCKET, SO_RCVLOWAT, INT, 7, 9, 0, -1),
  FLAG(IPPROTO_TCP, TCP_NODELAY), FLAG(IPPROTO_TCP, TCP_CORK), FLAG(IPPROTO_TCP, TCP_INQ), FLAG(IPPROTO_TCP, TCP_QUICKACK),
  ROW(IPPROTO_TCP, TCP_LINGER2, INT, 7, 9, 0, -1, 60, 121, 100000), ROW(IPPROTO_TCP, TCP_SYNCNT, INT, 4, 5, 0, 1, 127, 128),
  ROW(IPPROTO_TCP, TCP_WINDOW_CLAMP, INT, 8192, 9000, 0, 1, 65535, 1 << 21, -1), ROW(IPPROTO_TCP, TCP_MAXSEG, INT, 1000, 900, 0, 88),
  ROW(IPPROTO_TCP, TCP_USER_TIMEOUT, INT, 12345, 23456, 0, -1), ROW(IPPROTO_TCP, TCP_KEEPIDLE, INT, 77, 88, 0, 1),
  ROW(IPPROTO_TCP, TCP_DEFER_ACCEPT, INT, 3, 7, 0, -1),
  ROW(IPPROTO_IP, IP_TTL, INT, 42, 43, -1, 0, 1, 255, 256), ROW(IPPROTO_IP, IP_TOS, INT, 0x20, 0x40, 0, 1, 3, 0xff, 0x100),
  ROW(IPPROTO_IP, IP_MTU_DISCOVER, INT, 0, 2, 0, 1, 3, 4, 5, 6),
  FLAG(IPPROTO_IP, IP_RECVTOS), FLAG(IPPROTO_IP, IP_RECVTTL), FLAG(IPPROTO_IP, IP_PKTINFO), FLAG(IPPROTO_IP, IP_RECVERR),
  FLAG(IPPROTO_IP, IP_RECVORIGDSTADDR),
  ROW(IPPROTO_IPV6, IPV6_UNICAST_HOPS, INT, 42, 43, -1, 0, 1, 255, 256), ROW(IPPROTO_IPV6, IPV6_TCLASS, INT, 0x20, 0x40, -1, 0, 3, 0xff, 0x100),
  FLAG(IPPROTO_IPV6, IPV6_RECVTCLASS), FLAG(IPPROTO_IPV6, IPV6_RECVHOPLIMIT), FLAG(IPPROTO_IPV6, IPV6_RECVPKTINFO),
  FLAG(IPPROTO_IPV6, IPV6_RECVERR), FLAG(IPPROTO_IPV6, IPV6_RECVORIGDSTADDR),
};
static const char *const kinds[] = {"", "", "/off", "", "/us"}, *const families[] = {"v4", "v6", "mapped"};

static int set(int fd, const struct option *o, int value) {
  struct linger l = {o->kind == LINGER_ON, value};
  struct timeval t = {o->kind == SECONDS ? value : 0, o->kind == MICROSECONDS ? value : 0};
  const void *data = &value; socklen_t size = sizeof value;
  if (o->kind == LINGER_ON || o->kind == LINGER_OFF) data = &l, size = sizeof l;
  if (o->kind == SECONDS || o->kind == MICROSECONDS) data = &t, size = sizeof t;
  return setsockopt(fd, o->level, o->number, data, size) ? errno : 0;
}

static const char *get(int fd, const struct option *o) {
  static char buffers[16][48]; static int next; char *out = buffers[next++ % 16];
  struct linger l = {0, 0}; struct timeval t = {0, 0}; int value = 0; void *data = &value; socklen_t size = sizeof value;
  if (o->kind == LINGER_ON || o->kind == LINGER_OFF) data = &l, size = sizeof l;
  if (o->kind == SECONDS || o->kind == MICROSECONDS) data = &t, size = sizeof t;
  if (getsockopt(fd, o->level, o->number, data, &size)) sprintf(out, "errno%d", errno);
  else if (data == &l) sprintf(out, "%d,%d", l.l_onoff, l.l_linger);
  else if (data == &t) sprintf(out, "%ld.%06ld", (long)t.tv_sec, (long)t.tv_usec);
  else sprintf(out, "%d", value);
  return out;
}

static struct sockaddr_storage address; static socklen_t length;
static int opened[64], count;
static int track(int fd) { if (fd < 0) perror("socket call"); return opened[count++] = fd; }
static void close_all(void) { while (count) close(opened[--count]); }

static int listener(int family, const struct option *before_bind, int value, int *error) {
  int fd = track(socket(family ? AF_INET6 : AF_INET, SOCK_STREAM, 0));
  memset(&address, 0, sizeof address);
  if (family) {
    struct sockaddr_in6 *a = (void *)&address; a->sin6_family = AF_INET6; length = sizeof *a;
    inet_pton(AF_INET6, family == 1 ? "::1" : "::ffff:127.0.0.1", &a->sin6_addr);
  } else {
    struct sockaddr_in *a = (void *)&address; a->sin_family = AF_INET; length = sizeof *a;
    a->sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  }
  if (before_bind) *error = set(fd, before_bind, value);
  if (bind(fd, (void *)&address, length) || listen(fd, 8) || getsockname(fd, (void *)&address, &length)) perror("listener");
  return fd;
}
static int client(void) {
  int fd = track(socket(address.ss_family, SOCK_STREAM, 0));
  if (connect(fd, (void *)&address, length)) perror("connect");
  return fd;
}
static int accepted(int fd) { return track(accept(fd, 0, 0)); }

int main(void) {
  for (int family = 0; family < 3; family++) for (unsigned i = 0; i < sizeof options / sizeof *options; i++) {
    int supported = socket(family ? AF_INET6 : AF_INET, SOCK_STREAM, 0);
    if (supported < 0) { printf("SKIPPED %s errno=%d\n", families[family], errno); break; }
    close(supported);
    const struct option *o = &options[i]; int deferral = o->level == IPPROTO_TCP && o->number == TCP_DEFER_ACCEPT;
    if (o->level == IPPROTO_IPV6 && !family) continue;
    int fd = listener(family, 0, 0, 0); client(); const char *standard = get(accepted(fd), o);
    if (o->first != o->second) {
      fd = listener(family, 0, 0, 0); set(fd, o, o->first); const char *first = get(fd, o);
      int c = client(); struct pollfd ready = {fd, POLLIN, 0}; poll(&ready, 1, deferral ? 50 : 2000);
      set(fd, o, o->second); const char *second = get(fd, o), *waiting, *deferred = "-";
      if (deferral && write(c, "x", 1) != 1) perror("write");
      waiting = get(accepted(fd), o);
      if (!deferral) {
        int seconds = 5; fd = listener(family, 0, 0, 0);
        if (setsockopt(fd, IPPROTO_TCP, TCP_DEFER_ACCEPT, &seconds, sizeof seconds)) perror("TCP_DEFER_ACCEPT");
        set(fd, o, o->first); c = client(); set(fd, o, o->second);
        if (write(c, "x", 1) != 1) perror("write");
        deferred = get(accepted(fd), o);
      }
      printf("MOMENT %s %s%s first=%s second=%s waiting=%s deferred=%s default=%s\n", families[family], o->name, kinds[o->kind], first, second, waiting, deferred, standard);
    }
    for (int j = 0; j < o->count; j++) {
      int error = 0; fd = listener(family, o, o->edges[j], &error); const char *mine = get(fd, o); int c = client();
      if (deferral && write(c, "x", 1) != 1) perror("write");
      printf("EDGE %s %s%s value=%d errno=%d listener=%s accepted=%s default=%s\n", families[family], o->name, kinds[o->kind], o->edges[j], error, mine, get(accepted(fd), o), standard);
    }
    close_all();
  }
  return 0;
}
