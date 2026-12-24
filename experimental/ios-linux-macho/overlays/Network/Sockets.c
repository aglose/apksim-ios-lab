// Socket addresses and varargs live on this side. All descriptors are nonblocking. The runner's
// Darwin socket layer does address and errno translation and enforces the network setting.
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int failed(int fd) {
  int error = errno;
  close(fd);
  return -error;
}

static int nonblocking(int fd) {
  if (fd < 0) return -errno;
  if (fcntl(fd, F_SETFL, O_NONBLOCK)) return failed(fd);
  return fd;
}

// Listeners default to localhost, so testing an app cannot expose a port to other machines.
int apx_nw_socket(const char *host, int port, int listener, int datagram, int reuse, int version) {
  struct addrinfo *list, hint = {.ai_socktype = datagram ? SOCK_DGRAM : SOCK_STREAM,
                                .ai_family = version == 6 || (!version && strchr(host, ':')) ? AF_INET6 : AF_INET};
  char service[12];
  snprintf(service, sizeof service, "%d", port);
  if (getaddrinfo(host, service, &hint, &list)) return -EHOSTUNREACH;
  int fd = nonblocking(socket(list->ai_family, list->ai_socktype, 0));
  if (fd >= 0) {
    if (reuse && setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof reuse)) {
      fd = failed(fd);
    } else if (listener) {
      if (bind(fd, list->ai_addr, list->ai_addrlen) || listen(fd, SOMAXCONN)) fd = failed(fd);
    } else if (connect(fd, list->ai_addr, list->ai_addrlen) && errno != EINPROGRESS) {
      fd = failed(fd);
    }
  }
  freeaddrinfo(list);
  return fd;
}

int apx_nw_error(int fd) {
  int error;
  socklen_t len = sizeof error;
  return getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &len) ? errno : error;
}

int apx_nw_accept(int fd) {
  return nonblocking(accept(fd, NULL, NULL));
}

int apx_nw_address(int fd, int peer, char *host) {
  struct sockaddr_storage s;
  struct sockaddr *a = (struct sockaddr *)&s;
  socklen_t n = sizeof s;
  if (peer ? getpeername(fd, a, &n) : getsockname(fd, a, &n)) return -errno;
  if (a->sa_family == AF_INET6) {
    struct sockaddr_in6 *p = (struct sockaddr_in6 *)a;
    inet_ntop(AF_INET6, &p->sin6_addr, host, INET6_ADDRSTRLEN);
    return ntohs(p->sin6_port);
  }
  struct sockaddr_in *p = (struct sockaddr_in *)a;
  inet_ntop(AF_INET, &p->sin_addr, host, INET6_ADDRSTRLEN);
  return ntohs(p->sin_port);
}

ssize_t apx_nw_write(int fd, const void *bytes, size_t count) {
  ssize_t n = send(fd, bytes, count, 0);
  return n < 0 ? -errno : n;
}

ssize_t apx_nw_read(int fd, void *bytes, size_t count) {
  ssize_t n = recv(fd, bytes, count, 0);
  return n < 0 ? -errno : n;
}
