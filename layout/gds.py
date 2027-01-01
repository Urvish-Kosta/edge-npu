#!/usr/bin/env python3
"""Merge the routed DEF with the cell and SRAM layouts into a GDS, using the klayout module.

usage: gds.py PLATFORM DEF OUT.gds"""
import pathlib
import sys

import klayout.db as db

P, deff, out = pathlib.Path(sys.argv[1]).resolve(), sys.argv[2], sys.argv[3]
SRAM = "RM_IHPSG13_1P_256x64_c2_bm_bist"
tech = db.Technology()
tech.load(str(P / "sg13g2.lyt"))
opt = tech.load_layout_options
cfg = opt.lefdef_config
cfg.map_file = str(P / "sg13g2.map")
cfg.read_lef_with_def = False
cfg.lef_files = [str(P / "lef" / f) for f in ("sg13g2_tech.lef", "sg13g2_stdcell.lef", f"{SRAM}.lef")]
cfg.macro_resolution_mode = 1          # leave cells empty; the real layouts come from GDS
cfg.produce_fills = True
opt.lefdef_config = cfg
ly = db.Layout()
ly.read(deff, opt)
top = ly.top_cell().name
used = {c.name for c in ly.each_cell()}
lib_cells = set()
for f in ("sg13g2_stdcell.gds", f"{SRAM}.gds"):
    lib = db.Layout()
    lib.read(str(P / "gds" / f))
    lib_cells |= {c.name for c in lib.each_cell()}
    ly.read(str(P / "gds" / f))
# Drop library cells this design does not use
for c in [c for c in ly.top_cells() if c.name != top]:
    ly.prune_cell(c.cell_index(), -1)
empty = [c.name for c in ly.each_cell() if c.name in used and c.name != top and c.is_empty() and not c.name.startswith("VIA")]
missing = [n for n in empty if n not in lib_cells]
if missing:
    sys.exit(f"cells without layout: {missing[:5]}")
ly.write(out)
b = ly.cell(top).dbbox()
print(f"GDS {out}: top={top} size={b.width():.1f}x{b.height():.1f}um cells={ly.cells()}")
