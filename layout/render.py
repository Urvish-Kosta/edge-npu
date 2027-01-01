#!/usr/bin/env python3
"""Render the finished layout to PNG. usage: render.py PLATFORM GDS OUT.png"""
import pathlib
import sys

import klayout.db as db
import klayout.lay as lay

P, gds, out = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
ly = db.Layout()
ly.read(gds)
v = lay.LayoutView()
v.show_layout(ly, True) if hasattr(v, "show_layout") else v.load_layout(gds, True)
v.set_config("background-color", "#0d1117")
v.set_config("grid-visible", "false")
v.set_config("text-visible", "false")
v.set_config("cell-box-visible", "false")
v.max_hier()
v.clear_layers()
# GDS layer: colour. Lower metals first, so that the power grid ends up on top.
for layer, colour in ((8, 0x4F6D8F), (10, 0x3FA7D6), (30, 0x59CD90), (50, 0xF79D5C), (67, 0xEE6352),
                      (126, 0xFAC05E), (134, 0xE8E8E8)):
    p = lay.LayerProperties()
    p.source_layer, p.source_datatype = layer, 0
    p.fill_color = p.frame_color = colour
    p.dither_pattern = 5 if layer < 100 else 1
    p.width = 1
    v.insert_layer(v.end_layers(), p)
v.zoom_fit()
v.save_image(out, 1700, 1130)
