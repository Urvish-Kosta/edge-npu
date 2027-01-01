#!/usr/bin/env python3
"""Layout versus schematic with IHP's rule deck.

Standard cells are compared down to transistors. The SRAM macros are IHP's own blocks and
are treated as sealed: their 349 pins and all wiring to them are compared, not their insides.

usage: lvs.py PLATFORM GDS NETLIST.cdl REPORT.lvsdb

NETLIST.cdl is the design netlist from OpenROAD. The cell and SRAM schematics from the
kit are added here. Two adjustments are needed: "/" before a subcircuit name is an older
CDL notation that KLayout would count as a pin, and buses must be written a<0>, because
KLayout drops a[0]."""
import pathlib
import re
import sys

P, gds, cdl, report = pathlib.Path(sys.argv[1]).resolve(), *sys.argv[2:5]
sys.path.insert(0, str(P / "../../util"))
import klayout_lvs  # noqa: E402

SRAM = "RM_IHPSG13_1P_256x64_c2_bm_bist"
text = ""
for f in ("sg13g2_stdcell", SRAM):
    text += (P / "cdl" / f"{f}.cdl").read_text().replace(" / ", " ") + "\n"
full = pathlib.Path(cdl).with_name("lvs_input.cdl")
full.write_text(text + re.sub(r"\\?\[(\d+)\\?\]", r"<\1>", pathlib.Path(cdl).read_text()))

# The launcher first reads the netlist with a generic reader, which rejects the kit's
# resistors. Skip that: the deck reads the file again with its own reader.
original, calls = klayout_lvs.LvsDeck.read_schematic, []


def read_schematic(self, reader):
    calls.append(1)
    if len(calls) > 1:
        original(self, reader)


klayout_lvs.LvsDeck.read_schematic = read_schematic


def seal(netlist):
    """Empty the SRAM circuit, then drop what only it used."""
    box = [c for c in netlist.each_circuit() if c.name.upper() == SRAM.upper()]
    assert len(box) == 1, "SRAM macro not found"
    box[0].blank()
    while True:
        loose = [c for c in netlist.each_circuit() if c.name.upper() != "NPU" and not any(True for _ in c.each_ref())]
        if not loose:
            return box[0].pin_count()
        for c in loose:
            netlist.remove(c)


align = klayout_lvs.LvsDeck.align


def open_diodes(netlist):
    """KLayout reads antenna diodes at the top level, so expand their cell here too."""
    for c in [c for c in netlist.each_circuit() if c.name.upper() == "SG13G2_ANTENNANP"]:
        netlist.flatten_circuit(c)


def sealed_align(self):
    pins = seal(self.netlist()), seal(self.schematic)
    print(f"SRAM sealed, pins in layout and schematic: {pins}")
    open_diodes(self.netlist())
    open_diodes(self.schematic)
    align(self)


klayout_lvs.LvsDeck.align = sealed_align
sys.exit(klayout_lvs.main(["--deck", str(P / "lvs/sg13g2_lvs.py"), "--in-gds", gds, "--cdl-file", str(full),
                           "--top-cell", "npu", "--report-file", report]))
