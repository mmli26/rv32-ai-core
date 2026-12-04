// Verilator harness for soc_top.
//  * Loads +program=<hex> into both the RTL RAM and the reference ISS.
//  * Lockstep: every instruction retired by the RTL is compared with the ISS
//    (PC, instruction word, rd write, store address/data/byte-enables).
//  * Ends on a TOHOST write (1 = pass, (n<<1)|1 = test n failed), a lockstep
//    mismatch, an illegal instruction, a hang, or +max_cycles.
//  * Prints performance counters gathered from the core's event outputs.
// Options: +program=F  +max_cycles=N  +trace (print every retirement)  +vcd=F
//          +stats=F (append one CSV line with the counters)
#include <cinttypes>
#include <cstdio>
#include <memory>
#include <string>

#include "Vsoc_top.h"
#include "iss.h"
#include "verilated.h"
#if VM_TRACE
#include "verilated_vcd_c.h"
#endif

static std::string plusarg(const char* name) {
  const char* v = Verilated::commandArgsPlusMatch(name);
  if (!v || !*v) return "";
  std::string s(v);
  auto eq = s.find('=');
  return eq == std::string::npos ? "1" : s.substr(eq + 1);
}

int main(int argc, char** argv) {
  auto ctx = std::make_unique<VerilatedContext>();
  ctx->commandArgs(argc, argv);
  auto top = std::make_unique<Vsoc_top>(ctx.get());

  std::string prog = plusarg("program");
  if (prog.empty()) { fprintf(stderr, "usage: +program=<file.hex>\n"); return 2; }
  uint64_t max_cycles = plusarg("max_cycles").empty() ? 2000000 : std::stoull(plusarg("max_cycles"));
  bool trace = !plusarg("trace").empty();
  std::string stats_file = plusarg("stats");

  Iss iss;
  if (!iss.load_hex(prog)) { fprintf(stderr, "cannot read %s\n", prog.c_str()); return 2; }

#if VM_TRACE
  std::unique_ptr<VerilatedVcdC> vcd;
  if (!plusarg("vcd").empty()) {
    ctx->traceEverOn(true);
    vcd = std::make_unique<VerilatedVcdC>();
    top->trace(vcd.get(), 99);
    vcd->open(plusarg("vcd").c_str());
  }
#endif
  uint64_t t = 0;
  auto tick = [&](int clk) {
    top->clk = clk;
    top->eval();
#if VM_TRACE
    if (vcd) vcd->dump(t);
#endif
    t++;
  };

  top->rst_n = 0;
  tick(0); tick(1); tick(0); tick(1);
  top->rst_n = 1;

  uint64_t cycles = 0, retired = 0, ctrl = 0, branches = 0, mispred = 0, lu = 0;
  uint64_t last_retire = 0;
  int status = -1;            // -1 running, 0 pass, 1 fail
  std::string why;

  while (status < 0) {
    tick(0);                  // settle combinational outputs for this cycle

    if (top->rvfi_valid) {
      retired++;
      last_retire = cycles;
      Retire e = iss.step();
      bool dut_we = top->rvfi_rd_we && top->rvfi_rd_addr != 0;
      if (e.mmio_load && dut_we && e.rd_we && top->rvfi_rd_addr == e.rd) {
        iss.x[e.rd] = e.rd_val = top->rvfi_rd_wdata;   // device value is not modelled
      }
      char buf[512];
      bool bad = false;
      if (top->rvfi_pc != e.pc || top->rvfi_instr != e.instr) {
        snprintf(buf, sizeof buf, "PC/instr: dut pc=%08x insn=%08x, ref pc=%08x insn=%08x",
                 top->rvfi_pc, top->rvfi_instr, e.pc, e.instr);
        bad = true;
      } else if (dut_we != e.rd_we || (e.rd_we && (top->rvfi_rd_addr != e.rd || top->rvfi_rd_wdata != e.rd_val))) {
        snprintf(buf, sizeof buf, "rd write @pc=%08x insn=%08x: dut we=%d x%u=%08x, ref we=%d x%u=%08x",
                 e.pc, e.instr, dut_we, top->rvfi_rd_addr, top->rvfi_rd_wdata, e.rd_we, e.rd, e.rd_val);
        bad = true;
      } else if (top->rvfi_mem_wstrb != e.st_strb ||
                 (e.st_strb && (top->rvfi_mem_addr != e.st_addr || top->rvfi_mem_wdata != e.st_data))) {
        snprintf(buf, sizeof buf, "store @pc=%08x: dut strb=%x [%08x]=%08x, ref strb=%x [%08x]=%08x",
                 e.pc, top->rvfi_mem_wstrb, top->rvfi_mem_addr, top->rvfi_mem_wdata,
                 e.st_strb, e.st_addr, e.st_data);
        bad = true;
      } else if (top->rvfi_illegal || e.illegal) {
        snprintf(buf, sizeof buf, "illegal/unsupported instruction %08x at pc=%08x", e.instr, e.pc);
        bad = true;
      }
      if (trace)
        printf("%8" PRIu64 "  pc=%08x  %08x  %s\n", cycles, top->rvfi_pc, top->rvfi_instr,
               dut_we ? ("x" + std::to_string(top->rvfi_rd_addr) + "=" +
                         [&] { char h[16]; snprintf(h, 16, "%08x", top->rvfi_rd_wdata); return std::string(h); }())
                            .c_str()
                      : "");
      if (bad) { status = 1; why = std::string("LOCKSTEP MISMATCH ") + buf; }
    }

    if (top->putchar_valid) { putchar(top->putchar_data); fflush(stdout); }
    if (top->ev_ctrl_flow) ctrl++;
    if (top->ev_branch) branches++;
    if (top->ev_mispredict) mispred++;
    if (top->ev_load_use) lu++;

    if (status < 0 && top->tohost_valid) {
      uint32_t v = top->tohost_data;
      if (v == 1) { status = 0; why = "PASS"; }
      else { status = 1; why = "FAIL: program reported failure in test " + std::to_string(v >> 1); }
    }

    tick(1);                  // commit
    cycles++;
    if (status < 0 && cycles - last_retire > 1000) { status = 1; why = "HANG: no retirement for 1000 cycles"; }
    if (status < 0 && cycles >= max_cycles) { status = 1; why = "TIMEOUT"; }
  }

  printf("%s\n", why.c_str());
  printf("cycles=%" PRIu64 " retired=%" PRIu64 " CPI=%.3f ctrl_flow=%" PRIu64 " branches=%" PRIu64
         " mispredicts=%" PRIu64 " mispredict_rate=%.1f%% load_use_stalls=%" PRIu64 "\n",
         cycles, retired, retired ? (double)cycles / retired : 0.0, ctrl, branches, mispred,
         ctrl ? 100.0 * mispred / ctrl : 0.0, lu);
  if (!stats_file.empty()) {
    if (FILE* f = fopen(stats_file.c_str(), "a")) {
      fprintf(f, "%s,%s,%" PRIu64 ",%" PRIu64 ",%" PRIu64 ",%" PRIu64 ",%" PRIu64 ",%" PRIu64 "\n",
              prog.c_str(), status == 0 ? "PASS" : "FAIL", cycles, retired, ctrl, branches, mispred, lu);
      fclose(f);
    }
  }
#if VM_TRACE
  if (vcd) vcd->close();
#endif
  top->final();
  return status;
}
