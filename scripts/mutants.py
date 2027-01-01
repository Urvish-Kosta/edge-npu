#!/usr/bin/env python3
"""Break the RTL in known ways and confirm that the tests notice each one."""
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
MUTANTS = [
    ("pe_array.sv", "$signed(w[8*r +: 8])", "$signed({1'b0, w[8*r +: 7]})"),
    ("pe_array.sv", "first_q ? '0 : acc[r][c]", "acc[r][c]"),
    ("requant_lane.sv", "(12'(q8) + 12'sd1) >>> 1", "12'(q8) >>> 1"),
    ("requant_lane.sv", "PW'(t3[1]) <<< 5", "PW'(t3[1]) <<< 4"),
    ("requant_lane.sv", "p5 >>> {sh[5][5:3], 3'd0}", "p5 >>> {1'b0, sh[5][4:3], 3'd0}"),
    ("requant_lane.sv", "z > 12'($signed(hi))", "z > 12'sd127"),
    ("requant_lane.sv", "q8 <= -11'sd1024", "q8 <= f7[10:0]"),
    ("npu_ctrl.sv", "lat <= 3'd1;", "lat <= 3'd0;"),
    ("npu_ctrl.sv", "!nxt.fence || (", "1'b1 || ("),
    ("npu_ctrl.sv", "nxt_wb <= ~nxt_wb;", ""),
    ("npu_ctrl.sv", "cur.k[7:0] + (drain_go", "cur.k[7:0] + 8'd1 + (drain_go"),
    ("npu_ctrl.sv", "(step == 4'd15) cs", "(step == 4'd14) cs"),
    ("npu_ctrl.sv", "cur.last ? C_WAIT : C_IDLE", "C_WAIT"),
    ("axi_read.sv", "5'd16 - {1'b0, addr[6:3]}", "5'd16"),
    ("axi_read.sv", "(!arvalid || arready)", "1'b1"),
    ("axi_write.sv", "rptr == 4'd7", "rptr == 4'd6"),
    ("axi_write.sv", "open_q && (rptr != wptr)", "open_q"),
    ("npu_regs.sv", "if (s_wdata[1]) done_q <= 1'b0;", ""),
]
jobs = sorted(str(p)[:-4] for p in (ROOT / "build/rand").glob("*.img"))
assert jobs, "run 'make test' first"
survivors = 0
for n, (name, old, new) in enumerate(MUTANTS):
    work = ROOT / "build" / "mutant"
    shutil.rmtree(work, ignore_errors=True)
    shutil.copytree(ROOT / "rtl", work / "rtl")
    path = work / "rtl" / name
    text = path.read_text()
    if text.count(old) != 1:
        sys.exit(f"mutant {n}: pattern {old!r} found {text.count(old)} times")
    path.write_text(text.replace(old, new))
    b = subprocess.run(["verilator", "--cc", "--exe", "--build", "-O3", "-Wno-fatal", "-Wno-lint",
                        "--x-initial", "unique", "--top-module", "npu", "--Mdir", str(work / "obj"),
                        *sorted(map(str, (work / "rtl").glob("*.sv"))), str(ROOT / "tb/tb_npu.cpp")],
                       capture_output=True, text=True)
    if b.returncode:
        sys.exit(f"mutant {n} did not build:\n{b.stderr[-2000:]}")
    try:
        r = subprocess.run([str(work / "obj/Vnpu"), "stall", "9", *jobs], capture_output=True, text=True, timeout=120)
        caught = r.returncode != 0
    except subprocess.TimeoutExpired:
        caught = True
    survivors += not caught
    print(f"{'caught  ' if caught else 'SURVIVED'} {name}: {old} -> {new}", flush=True)
summary = f"MUTANTS caught={len(MUTANTS) - survivors} total={len(MUTANTS)}"
print(summary)
(ROOT / "build/mutants.log").write_text(summary + "\n")
sys.exit(survivors != 0)
