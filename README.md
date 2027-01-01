# edge-npu

[![CI](https://github.com/Urvish-Kosta/edge-npu/actions/workflows/ci.yml/badge.svg)](https://github.com/Urvish-Kosta/edge-npu/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A small neural-network accelerator in SystemVerilog, taken from RTL to a finished
chip layout with open-source tools. It multiplies INT8 matrices on an 8 x 8 array,
fetches its own work over AXI4, and runs a real quantised network.

![Chip layout](docs/images/layout.png)

<!-- results:start -->
| | |
|---|---|
| Digit recognition accuracy | 97.1% in INT8, 97.3% in floating point |
| Time per image | 376 cycles, 3.8 us at 100 MHz |
| Clock | 100 MHz, setup and hold met in slow, typical and fast corners with extracted wires |
| Peak | 6.4 GOPS (one operation = one INT8 multiply-accumulate) |
| Chip area | 1.89 mm2 in IHP 130 nm, 8 KiB SRAM |

Time per image assumes a memory latency of 1 cycle; the array is then used at 71% of its peak.
At 20 cycles latency it takes 509 cycles per image.
<!-- results:end -->

All numbers come from scripts in this repository. Full tables:
[docs/results/results.md](docs/results/results.md).

> **Scope.** This is a layout, not a chip: it has not been manufactured, it has no I/O
> pads, and a few physical issues are [still open](docs/physical-design.md#open-issues). Results come from simulation and static timing analysis. No power figure is
> given. Only fully connected layers have been demonstrated.

## How it works

Software writes a list of tile descriptors to memory and starts the accelerator. The
hardware then works through the list on its own and raises an interrupt when done.

```mermaid
flowchart LR
    CPU[Host CPU] -- AXI4-Lite --> REG[Registers]
    REG --> SEQ[Sequencer]
    MEM[(Memory)] -- AXI4 read --> RD[Read engine]
    RD --> SEQ
    RD --> W[(Weights<br/>2 SRAM banks)]
    RD --> X[(Inputs<br/>2 SRAM banks)]
    W --> PE[8 x 8 INT8<br/>array]
    X --> PE
    PE --> RQ[Requantise<br/>4 lanes]
    RQ --> WR[Write engine]
    WR -- AXI4 write --> MEM
```

- **Overlapped work.** One tile computes while the next one loads into the other SRAM
  bank and the previous result is written out.
- **Results feed the next layer directly.** Output and input share one memory layout, so
  layers chain without software in between.
- **Any input size.** Long sums continue across tiles.
- **Built around real memories.** Buffers are IHP SRAM macros, 64 bits wide: exactly
  eight INT8 values.

Reasoning and rejected alternatives: [docs/design.md](docs/design.md).
The physical design, including what went wrong: [docs/physical-design.md](docs/physical-design.md).

## Getting started

Tested on Ubuntu 24.04. No hardware or commercial tool is needed.

```bash
sudo apt install verilator g++ make
pip install -r requirements.txt
make test       # random jobs, bus stalls, and the digit classifier
```

| Command | What it does |
|---|---|
| `make test` | Trains and quantises the network, runs all functional tests |
| `make mutants` | Breaks the RTL on purpose; the tests must notice |
| `make layout` | RTL to GDS. Needs OpenROAD and several hours; see [layout/README.md](layout/README.md) |
| `make check` | Design rules, layout versus schematic, gate-level simulation |
| `make report` | Rebuilds the result tables from the logs |

## Programming it

[model/npu_model.py](model/npu_model.py) contains a bit-exact model and a small compiler
that turns layers into descriptors:

```python
p = Program()
x_addr = p.put_x(x)                                  # INT8, inputs by samples
y_addr = p.layer(layer1, x_addr, rows, samples)
z_addr = p.layer(layer2, y_addr, rows2, samples, fence=True)
```

[scripts/digits.py](scripts/digits.py) is a complete example, from training to a memory
image. The descriptor format is at the top of [rtl/npu_ctrl.sv](rtl/npu_ctrl.sv), and the
register map at the top of [rtl/npu_regs.sv](rtl/npu_regs.sv).

## Repository layout

```
rtl/       Accelerator
model/     Bit-exact model and tile compiler
scripts/   Test generation, network training, mutation checks, reports
tb/        AXI memory model and testbench
layout/    Synthesis, floorplan, routing, signoff and checks
docs/      Design notes, layout image and generated results
```

## Limitations

- One read request is in flight at a time, so long memory latency costs performance. The
  results table shows how much.
- Convolution has to be rearranged into matrix form by software. That is not included.
- A bus error is reported but does not stop the job.
- There is no scan chain, so the chip could not be production-tested as it stands.

## Possible next steps

- Overlap read requests to hide memory latency.
- Address generation for convolution.
- Scan insertion, I/O pads and metal fill, towards a real tape-out.

## Author and license

Urvish Kosta. Released under the [MIT License](LICENSE). The IHP process files are
downloaded separately and have their own license (Apache 2.0).
