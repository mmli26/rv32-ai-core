#!/usr/bin/env python3
"""Mutation test for the verification flow.

Each mutation injects one realistic pipeline bug into a scratch copy of the RTL,
rebuilds the Verilator model, and runs the test programs. A mutation is "killed"
if at least one program fails. Every mutation must be killed; a surviving mutation
means the tests have a blind spot.

Usage (from sim/ after `make test` has built the programs):  python3 -I mutation_test.py
"""
import glob
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

MUTATIONS = [
    ("no EX/MEM->EX forwarding", "rtl/core/forward_unit.sv",
     "else if (mem_valid && mem_reg_write && mem_rd == src) return 2'b01;",
     "else if (1'b0) return 2'b01;"),
    ("no MEM/WB->EX forwarding", "rtl/core/forward_unit.sv",
     "else if (wb_valid  && wb_reg_write  && wb_rd  == src) return 2'b10;",
     "else if (1'b0) return 2'b10;"),
    ("no register-file write-through", "rtl/core/register_file.sv",
     "else if (we && rd_addr == a) return rd_data;", "else if (1'b0) return rd_data;"),
    ("no load-use stall", "rtl/core/hazard_unit.sv",
     "load_use = ex_valid && id_valid", "load_use = 1'b0 && id_valid"),
    ("load-use ignores AI.MAC accumulator (rs3)", "rtl/core/hazard_unit.sv",
     "(id_ctrl.uses_rs3 && id_rs3 == ex_rd)", "1'b0"),
    ("no forwarding of AI.MAC accumulator", "rtl/core/forward_unit.sv",
     "assign fwd_rs3 = sel(ex_rs3);", "assign fwd_rs3 = 2'b00;"),
    ("AI.MAC accumulates rs1 instead of rd (original bug)", "rtl/core/execute_stage.sv",
     ".acc(rs3_v)", ".acc(rs1_v)"),
    ("AUIPC adds rs1 instead of PC (original bug)", "rtl/core/execute_stage.sv",
     "assign alu_a    = c.alu_src_pc  ? id_ex.pc  : rs1_v;", "assign alu_a    = rs1_v;"),
    ("misprediction does not squash IF/ID", "rtl/core/hazard_unit.sv",
     "flush_if_id = redirect;", "flush_if_id = 1'b0;"),
    ("misprediction does not squash ID/EX", "rtl/core/hazard_unit.sv",
     "flush_id_ex = redirect || load_use;", "flush_id_ex = load_use;"),
    ("BLT compares unsigned", "rtl/core/execute_stage.sv",
     "FUNCT3_BLT:  br_cond = ($signed(rs1_v) <  $signed(rs2_v));", "FUNCT3_BLT:  br_cond = (rs1_v < rs2_v);"),
    ("predicted-taken path never verified (target check dropped)", "rtl/core/execute_stage.sv",
     "redirect    = id_ex.valid && ((next_pc_actual != next_pc_pred) || c.fence_i);",
     "redirect    = id_ex.valid && ((actual_taken != id_ex.pred_taken) || c.fence_i);"),
    ("LH does not sign-extend", "rtl/core/memory_stage.sv",
     "FUNCT3_LH:  ld_val = {{16{ld_shift[15]}}, ld_shift[15:0]};", "FUNCT3_LH:  ld_val = {16'h0, ld_shift[15:0]};"),
    ("SB writes the wrong byte lane", "rtl/core/memory_stage.sv",
     "FUNCT3_SB: dmem_we = 4'b0001 << off;", "FUNCT3_SB: dmem_we = 4'b0001;"),
    ("VDOT4 treats lanes as unsigned", "rtl/core/alu.sv",
     "dot4    = $signed({{24{a[7]}},  a[7:0]})", "dot4    = $signed({24'h0,  a[7:0]})"),
    ("CLIP8 off-by-one upper bound", "rtl/core/alu.sv",
     "else if ($signed(a) > 32'sd127)", "else if ($signed(a) > 32'sd128)"),
    ("FENCE.I does not refetch", "rtl/core/execute_stage.sv",
     "|| c.fence_i);", ");"),
]


def run(cmd, cwd):
    return subprocess.run(cmd, cwd=cwd, shell=True, capture_output=True, text=True)


def main():
    progs = sorted(glob.glob(os.path.join(ROOT, "sw/build/*.hex")))
    if not progs:
        sys.exit("no programs in sw/build; run `make test` first")
    rtl_files = open(os.path.join(ROOT, "sim/rtl.f")).read().split()
    survived = []
    for name, path, old, new in MUTATIONS:
        tmp = tempfile.mkdtemp(prefix="mut_")
        try:
            shutil.copytree(os.path.join(ROOT, "rtl"), os.path.join(tmp, "rtl"))
            f = os.path.join(tmp, path)
            src = open(f).read()
            if src.count(old) != 1:
                sys.exit("mutation '%s': pattern not found exactly once in %s" % (name, path))
            open(f, "w").write(src.replace(old, new))
            b = run("verilator --cc --exe --build -j 0 -O2 -Wno-fatal --top-module soc_top -Mdir obj %s %s "
                    "-CFLAGS '-O2 -std=c++17 -I%s/sim' >/dev/null" %
                    (" ".join(rtl_files), os.path.join(ROOT, "sim/tb_soc.cpp"), ROOT), tmp)
            if b.returncode:
                print("  %-58s BUILD ERROR\n%s" % (name, b.stderr[-2000:]))
                survived.append(name)
                continue
            killed_by = None
            for p in progs:
                r = run("obj/Vsoc_top +program=%s +max_cycles=200000" % p, tmp)
                if r.returncode != 0:
                    killed_by = "%s: %s" % (os.path.basename(p), r.stdout.strip().splitlines()[-2][:70])
                    break
            print("  %-58s %s" % (name, "KILLED  (" + killed_by + ")" if killed_by else "SURVIVED"))
            if not killed_by:
                survived.append(name)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    print("%d/%d mutations killed" % (len(MUTATIONS) - len(survived), len(MUTATIONS)))
    sys.exit(1 if survived else 0)


if __name__ == "__main__":
    main()
