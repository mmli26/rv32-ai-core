// Instruction-set simulator used as the golden reference for lockstep checking.
// Implements exactly the ISA the RTL claims: RV32I (minus SYSTEM/CSRs), RV32M,
// FENCE/FENCE.I as no-ops, and the custom-0 AI extension (docs/isa_extension.md).
// It is written independently of the RTL: no shared code, only the ISA spec.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

struct Retire {
  uint32_t pc = 0, instr = 0;
  bool illegal = false;
  bool rd_we = false;       // only true for writes to x1..x31
  uint32_t rd = 0, rd_val = 0;
  uint32_t st_strb = 0, st_addr = 0, st_data = 0;
  bool mmio_load = false;   // load from a device register: value comes from the DUT
};

class Iss {
 public:
  static constexpr uint32_t RAM_BYTES = 64 * 1024;
  std::vector<uint32_t> mem;
  uint32_t x[32] = {0};
  uint32_t pc = 0;

  Iss() : mem(RAM_BYTES / 4, 0) {}

  bool load_hex(const std::string& path) {
    FILE* f = fopen(path.c_str(), "r");
    if (!f) return false;
    char line[128];
    uint32_t idx = 0;
    while (fgets(line, sizeof line, f)) {
      if (line[0] == '@') { idx = (uint32_t)strtoul(line + 1, nullptr, 16); continue; }
      char* end;
      uint32_t w = (uint32_t)strtoul(line, &end, 16);
      if (end == line) continue;
      if (idx < mem.size()) mem[idx] = w;
      idx++;
    }
    fclose(f);
    return true;
  }

  static int32_t s(uint32_t v) { return (int32_t)v; }
  static uint32_t sext(uint32_t v, int bits) {
    uint32_t m = 1u << (bits - 1);
    v &= (bits == 32) ? 0xffffffffu : ((1u << bits) - 1);
    return (v ^ m) - m;
  }

  uint32_t ram_rd(uint32_t a) const { return a < RAM_BYTES ? mem[a >> 2] : 0; }

  Retire step() {
    Retire r;
    uint32_t in = ram_rd(pc);
    r.pc = pc;
    r.instr = in;
    uint32_t op = in & 0x7f, rd = (in >> 7) & 31, f3 = (in >> 12) & 7;
    uint32_t rs1 = (in >> 15) & 31, rs2 = (in >> 20) & 31, f7 = in >> 25;
    uint32_t a = x[rs1], b = x[rs2];
    uint32_t imm_i = sext(in >> 20, 12);
    uint32_t imm_s = sext(((in >> 25) << 5) | ((in >> 7) & 31), 12);
    uint32_t imm_b = sext(((in >> 31) << 12) | (((in >> 7) & 1) << 11) |
                          (((in >> 25) & 63) << 5) | (((in >> 8) & 15) << 1), 13);
    uint32_t imm_u = in & 0xfffff000u;
    uint32_t imm_j = sext(((in >> 31) << 20) | (((in >> 12) & 255) << 12) |
                          (((in >> 20) & 1) << 11) | (((in >> 21) & 1023) << 1), 21);
    uint32_t npc = pc + 4;
    bool wr = false;
    uint32_t val = 0;

    switch (op) {
      case 0x37: wr = true; val = imm_u; break;                        // LUI
      case 0x17: wr = true; val = pc + imm_u; break;                   // AUIPC
      case 0x6f: wr = true; val = pc + 4; npc = pc + imm_j; break;     // JAL
      case 0x67:                                                       // JALR
        if (f3 != 0) { r.illegal = true; break; }
        wr = true; val = pc + 4; npc = (a + imm_i) & ~1u; break;
      case 0x63: {                                                     // branches
        bool t;
        switch (f3) {
          case 0: t = a == b; break;
          case 1: t = a != b; break;
          case 4: t = s(a) < s(b); break;
          case 5: t = s(a) >= s(b); break;
          case 6: t = a < b; break;
          case 7: t = a >= b; break;
          default: r.illegal = true; t = false;
        }
        if (t) npc = pc + imm_b;
        break;
      }
      case 0x03: {                                                     // loads
        uint32_t addr = a + imm_i, w = ram_rd(addr & ~3u), sh = (addr & 3) * 8;
        wr = true;
        switch (f3) {
          case 0: val = sext(w >> sh, 8); break;
          case 1: val = sext(w >> sh, 16); break;
          case 2: val = w; break;
          case 4: val = (w >> sh) & 0xff; break;
          case 5: val = (w >> sh) & 0xffff; break;
          default: r.illegal = true; wr = false;
        }
        if (addr >= RAM_BYTES) r.mmio_load = true;
        break;
      }
      case 0x23: {                                                     // stores
        uint32_t addr = a + imm_s, sh = (addr & 3) * 8, strb;
        switch (f3) {
          case 0: strb = 1u << (addr & 3); break;
          case 1: strb = 3u << (addr & 3); break;
          case 2: strb = 15; break;
          default: r.illegal = true; strb = 0;
        }
        if (r.illegal) break;
        r.st_strb = strb;
        r.st_addr = addr & ~3u;
        r.st_data = b << sh;
        if (addr < RAM_BYTES) {
          uint32_t& m = mem[addr >> 2];
          for (int i = 0; i < 4; i++)
            if (strb & (1u << i)) m = (m & ~(0xffu << (8 * i))) | (r.st_data & (0xffu << (8 * i)));
        }
        break;
      }
      case 0x13: {                                                     // OP-IMM
        wr = true;
        uint32_t sh = imm_i & 31;
        switch (f3) {
          case 0: val = a + imm_i; break;
          case 2: val = s(a) < s(imm_i); break;
          case 3: val = a < imm_i; break;
          case 4: val = a ^ imm_i; break;
          case 6: val = a | imm_i; break;
          case 7: val = a & imm_i; break;
          case 1: if (f7 != 0) r.illegal = true; val = a << sh; break;
          case 5:
            if (f7 == 0) val = a >> sh;
            else if (f7 == 0x20) val = (uint32_t)(s(a) >> sh);
            else r.illegal = true;
            break;
        }
        break;
      }
      case 0x33: {                                                     // OP
        wr = true;
        if (f7 == 0x01) {
          int64_t sa = s(a), sb = s(b);
          uint64_t ua = a, ub = b;
          switch (f3) {
            case 0: val = (uint32_t)(sa * sb); break;
            case 1: val = (uint32_t)((sa * sb) >> 32); break;
            case 2: val = (uint32_t)((uint64_t)(sa * (int64_t)ub) >> 32); break;
            case 3: val = (uint32_t)((ua * ub) >> 32); break;
            case 4: val = b == 0 ? 0xffffffffu : (a == 0x80000000u && b == 0xffffffffu) ? a : (uint32_t)(s(a) / s(b)); break;
            case 5: val = b == 0 ? 0xffffffffu : a / b; break;
            case 6: val = b == 0 ? a : (a == 0x80000000u && b == 0xffffffffu) ? 0 : (uint32_t)(s(a) % s(b)); break;
            case 7: val = b == 0 ? a : a % b; break;
          }
        } else if (f7 == 0x00) {
          switch (f3) {
            case 0: val = a + b; break;
            case 1: val = a << (b & 31); break;
            case 2: val = s(a) < s(b); break;
            case 3: val = a < b; break;
            case 4: val = a ^ b; break;
            case 5: val = a >> (b & 31); break;
            case 6: val = a | b; break;
            case 7: val = a & b; break;
          }
        } else if (f7 == 0x20 && f3 == 0) {
          val = a - b;
        } else if (f7 == 0x20 && f3 == 5) {
          val = (uint32_t)(s(a) >> (b & 31));
        } else {
          r.illegal = true;
        }
        break;
      }
      case 0x0f:                                                       // FENCE / FENCE.I
        if (f3 > 1) r.illegal = true;
        break;
      case 0x0b: {                                                     // custom-0 AI ops
        if (f7 != 0) { r.illegal = true; break; }
        wr = true;
        switch (f3) {
          case 0: val = x[rd] + (uint32_t)((int64_t)s(a) * s(b)); break;   // AI.MAC
          case 1: {                                                         // AI.VDOT4
            int32_t acc = 0;
            for (int i = 0; i < 4; i++)
              acc += (int32_t)(int8_t)(a >> (8 * i)) * (int32_t)(int8_t)(b >> (8 * i));
            val = (uint32_t)acc;
            break;
          }
          case 2: val = s(a) < 0 ? 0 : a; break;                           // AI.RELU
          case 3: val = s(a) >= s(b) ? a : b; break;                       // AI.SMAX
          case 4: val = s(a) <= s(b) ? a : b; break;                       // AI.SMIN
          case 5: val = s(a) < -128 ? 0xffffff80u : s(a) > 127 ? 0x7fu : a; break;  // AI.CLIP8
          default: r.illegal = true;
        }
        break;
      }
      default:
        r.illegal = true;
    }

    if (r.illegal) { wr = false; npc = pc + 4; r.st_strb = 0; }
    if (wr && rd != 0) {
      x[rd] = val;
      r.rd_we = true;
      r.rd = rd;
      r.rd_val = val;
    }
    pc = npc;
    return r;
  }
};
