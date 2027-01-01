#!/usr/bin/env python3
"""Train a small digit classifier, quantise it to INT8 and build an NPU job.

usage: digits.py OUTDIR
Data: the 1797 8x8 handwritten digits shipped with scikit-learn. A quarter of
them is held out; accuracy is reported on that part only. Calibration uses the
training part only."""
import json
import pathlib
import sys

import numpy as np
from sklearn.datasets import load_digits
from sklearn.model_selection import train_test_split
from sklearn.neural_network import MLPClassifier

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "model"))
from npu_model import Layer, Program  # noqa: E402

HIDDEN = (128, 64)
out = pathlib.Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
data = load_digits()
xtr, xte, ytr, yte = train_test_split(data.data, data.target, test_size=0.25, random_state=0,
                                      stratify=data.target)
net = MLPClassifier(HIDDEN, activation="relu", alpha=1e-3, max_iter=400, random_state=0).fit(xtr / 16, ytr)


def fixed(m):
    """m ~ mult / 2^shift with a 15-bit multiplier."""
    shift = np.clip(14 - np.floor(np.log2(m)).astype(int), 1, 39)
    mult = np.round(m * 2.0 ** shift).astype(int)
    over = mult > 32767
    mult[over] //= 2
    shift[over] -= 1
    return mult, shift


# Input: pixels 0..16 map to 0..128, minus 128 (zero point -128, scale 1/128).
def quant_in(x):
    return np.clip(np.round(x * 8) - 128, -128, 127).astype(np.int8)


layers, s_in, z_in, a = [], 1 / 128, -128, xtr / 16
for i, (w, b) in enumerate(zip(net.coefs_, net.intercepts_)):
    w, final = w.T, i == len(net.coefs_) - 1
    a = a @ w.T + b
    if not final:
        a = np.maximum(a, 0)
    s_w = np.abs(w).max(axis=1) / 127                  # one scale per output
    s_w = np.maximum(s_w, s_w.max() / 256)             # dead units have almost no weight
    if final:
        s_out, z_out, lo = np.abs(a).max() / 127, 0, -128
    else:
        s_out, z_out, lo = np.percentile(a, 99.95) / 255, -128, -128   # ReLU: clamp at zero
    qw = np.round(w / s_w[:, None]).astype(np.int8)
    # The input zero point is a constant per output, so it folds into the bias.
    qb = np.round(b / (s_w * s_in)).astype(int) - z_in * qw.astype(int).sum(axis=1)
    assert np.abs(qb).max() < 2**25
    layers.append(Layer(qw, qb, *fixed(s_w * s_in / s_out), z_out, lo, 127))
    s_in, z_in = s_out, z_out

x = quant_in(xte).T
p, exp = Program(), []
addr, rows, v = p.put_x(x), x.shape[0], x
for i, ly in enumerate(layers):
    y = ly.run(v)
    addr, rows = p.layer(ly, addr, rows, v.shape[1], fence=i > 0), -(-ly.w.shape[0] // 8) * 8
    exp.append((addr, y))
    v = y
p.write(out / "digits", exp)
info = {"network": "-".join(map(str, (64, *HIDDEN, 10))), "samples": len(yte), "macs_per_sample": p.macs // len(yte),
        "float_accuracy": float((net.predict(xte / 16) == yte).mean()),
        "int8_accuracy": float((v.argmax(axis=0) == yte).mean())}
(out / "digits.json").write_text(json.dumps(info))
print(info)
