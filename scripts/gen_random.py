#!/usr/bin/env python3
"""Random jobs for the testbench: gen_random.py OUTDIR COUNT."""
import pathlib
import sys

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "model"))
from npu_model import Layer, Program  # noqa: E402

out, count = pathlib.Path(sys.argv[1]), int(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(1)


def rand_layer(m, k, kind):
    if kind == "extreme":                       # largest possible sums and products
        w = np.full((m, k), -128, np.int8)
        return Layer(w, np.full(m, 2**25 - 1), np.full(m, 32767), rng.integers(1, 40, m),
                     int(rng.choice([-128, 0, 127])), -128, 127)
    w = rng.integers(-128, 128, (m, k)).astype(np.int8)
    lo, hi = sorted(int(v) for v in rng.integers(-128, 128, 2))
    if kind == "wide":
        lo, hi = -128, 127
    # Shifts near the size of the sums, so that outputs are not all saturated
    sd = 74 * 74 * k ** 0.5
    mult = rng.integers(0, 32768, m)
    shift = np.clip(np.round(np.log2(np.maximum(mult, 1) * sd / 60) + rng.integers(-1, 2, m)), 1, 39).astype(int)
    return Layer(w, rng.integers(-2**15, 2**15, m), mult, shift, int(rng.integers(-128, 128)), lo, hi)


for n in range(count):
    p, exp = Program(), []
    ks = [1, 2, 7, 8, 17, 64, 247, 248, 249, 300, 600]
    k = ks[n] if n < len(ks) else int(rng.integers(1, 130))
    cols = int(rng.integers(1, 25))
    x = rng.integers(-128, 128, (k, cols)).astype(np.int8)
    if n % 7 == 3:
        x[:] = -128
    addr, rows = p.put_x(x), k
    for depth in range(int(rng.integers(1, 4))):    # chained layers read earlier results
        m = int(rng.integers(1, 41))
        ly = rand_layer(m, x.shape[0], "extreme" if n % 7 == 3 and depth == 0 else "wide" if n % 2 else "clip")
        y = ly.run(x)
        ya = p.layer(ly, addr, rows, cols, fence=depth > 0)
        exp.append((ya, y))
        x, addr, rows = y, ya, -(-m // 8) * 8
    p.write(out / f"r{n:03d}", exp)
