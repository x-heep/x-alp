// Copyright 2025 EPFL and Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: tb_elf_dpi.cpp
// Description: DPI-C wrapper around the Verilator TB's ELF loader, so the
// QuestaSim testbench reads firmware exactly as the Verilator one does.

#include "svdpi.h"
#include "tb_elfloader.hh"

static TbElfLoader elf_loader;

extern "C" {

// 0 on success
int tb_elf_read(const char *filename) {
  return elf_loader.read_elf(filename);
}

// 1 while there is a section left, 0 after the last one
int tb_elf_next_section(long long *addr, long long *len) {
  return elf_loader.get_section(addr, len);
}

// Copy len bytes at base+offset into buf; 0 on success
int tb_elf_read_chunk(long long base, long long offset, const svOpenArrayHandle buf, long long len) {
  char *dst = static_cast<char *>(svGetArrayPtr(buf));
  if (dst == nullptr) return -1;
  return elf_loader.read_section_chunk(base, offset, dst, len);
}
}
