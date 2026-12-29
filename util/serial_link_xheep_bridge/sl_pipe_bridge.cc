// Copyright 2026 [Gabriele De Benedetto]
// SPDX-License-Identifier: Apache-2.0
// See LICENSE.txt for full terms and conditions.

#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <signal.h>

static int tx_fd = -1, rx_fd = -1;

extern "C" int sl_bridge_init(const char *tx, const char *rx, int first) {
  signal(SIGPIPE, SIG_IGN);
  mkfifo(tx, 0600); mkfifo(rx, 0600);           
  if (first) { tx_fd = open(tx, O_WRONLY); rx_fd = open(rx, O_RDONLY); }
  else       { rx_fd = open(rx, O_RDONLY); tx_fd = open(tx, O_WRONLY); }
  return (tx_fd < 0 || rx_fd < 0) ? -1 : 0;
}

extern "C" int sl_bridge_xchg(int v) {
  unsigned char b = v, r;
  if (write(tx_fd, &b, 1) != 1) return -1;
  if (read(rx_fd, &r, 1) != 1) return -1;      
  return r;
}
