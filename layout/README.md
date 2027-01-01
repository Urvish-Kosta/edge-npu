# Layout flow

| Step | Script | Result |
|---|---|---|
| Synthesis | `synth.sh` | IHP standard cells and SRAM macros |
| Floorplan, power, placement | `1_place.tcl` | |
| Clock tree, timing repair | `2_cts.tcl` | |
| Routing | `3_route.tcl` | |
| Extraction and signoff timing | `4_finish.tcl` | DEF, SPEF, final netlist |
| Merge with cell layouts | `gds.py` | GDS |
| Checks | `check.sh` | Design rules, layout versus schematic, gate-level simulation |

```bash
export PLATFORM=$(bash layout/fetch_pdk.sh build/pdk)   # IHP files at a fixed commit
export OPENROAD=/path/to/openroad                  # if it is not on the PATH
make test mutants layout check report
```

Results were produced with OpenROAD v2.0-17598-ga008522d8, the December 2024 build that
Precision Innovations publishes for Ubuntu 22.04. Other versions may need small changes
and will give slightly different numbers. On two cores the flow takes about two hours
and 4 GB of memory, most of it in detailed routing. The checks take another hour and
need KLayout 0.30.5 or later, which is newer than the Ubuntu 24.04 package.
