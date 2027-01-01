"""Bit-exact model of the accelerator, and helpers that build memory images.

Matrices are numpy int8. A layer computes requant(W @ X + bias), where W is
[outputs x inputs] and X is [inputs x columns]; columns are usually samples.
"""
import struct
from dataclasses import dataclass

import numpy as np

SIZE, KMAX = 8, 248
LOAD_W, LOAD_X, FIRST, LAST, FENCE = 1, 2, 4, 8, 16


def requant(acc, bias, mult, shift, zp, lo, hi):
    """acc [rows x cols]; bias, mult and shift per row. Same rounding as the RTL."""
    a = acc.astype(np.int64) + np.asarray(bias, np.int64)[:, None]
    p = a * np.asarray(mult, np.int64)[:, None]
    s = np.asarray(shift, np.int64)[:, None]
    return np.clip(((p + (1 << (s - 1))) >> s) + zp, lo, hi).astype(np.int8)


@dataclass
class Layer:
    w: np.ndarray            # int8 [M x K]
    bias: np.ndarray         # [M], fits 26 bits signed
    mult: np.ndarray         # [M], 0..32767
    shift: np.ndarray        # [M], 1..39
    zp: int = 0
    lo: int = -128
    hi: int = 127

    def run(self, x):
        return requant(self.w.astype(np.int64) @ x.astype(np.int64), self.bias, self.mult,
                       self.shift, self.zp, self.lo, self.hi)


def pad(m, rows, cols):
    out = np.zeros((rows, cols), m.dtype)
    out[:m.shape[0], :m.shape[1]] = m
    return out


def up(n, k=SIZE):
    return -(-n // k) * k


class Program:
    """Allocates memory and emits tile descriptors."""

    def __init__(self, base=0x1000):
        self.mem = {}
        self.top = base
        self.desc = []
        self.macs = 0        # useful multiplications, padding excluded

    def alloc(self, data, align=64):
        self.top = up(self.top, align)
        addr = self.top
        self.mem[addr] = bytes(data)
        self.top += len(data)
        return addr

    def reserve(self, n):
        return self.alloc(bytes(n))

    def put_x(self, x):
        """X layout: for each group of 8 columns, one word per input."""
        x = pad(x, x.shape[0], up(x.shape[1]))
        return self.alloc(b"".join(x[:, c:c + 8].tobytes() for c in range(0, x.shape[1], 8)))

    def layer(self, ly, x_addr, k_rows, cols, fence=False):
        """Lower one layer to tiles. Returns the address of Y, in X layout."""
        m, k = ly.w.shape
        assert k <= k_rows
        mp, cp = up(m), up(cols)
        w = pad(ly.w, mp, k)
        q = [np.pad(np.asarray(v, np.int64), (0, mp - m)) for v in (ly.bias, ly.mult, ly.shift)]
        q[2][m:] = 1
        parts = [(s, min(KMAX, k - s)) for s in range(0, k, KMAX)]
        w_addr = {}
        for r in range(0, mp, 8):
            for s, n in parts:
                blob = w[r:r + 8, s:s + n].T.tobytes()
                if s + n == k:
                    for i in range(r, r + 8):
                        blob += struct.pack("<Q", (int(q[0][i]) & 0x3FFFFFF) | int(q[1][i]) << 32 | int(q[2][i]) << 48)
                w_addr[r, s] = self.alloc(blob)
        y_addr = self.reserve(mp * cp)
        self.macs += m * k * cols
        # Keep whichever operand is reused in place: X for all row tiles.
        for c in range(0, cp, 8):
            for r in range(0, mp, 8):
                for s, n in parts:
                    fl = LOAD_W | (FIRST if s == 0 else 0) | (LAST if s + n == k else 0)
                    if len(parts) > 1 or r == 0:
                        fl |= LOAD_X
                    if fence and c == 0 and r == 0 and s == 0:
                        fl |= FENCE
                    self.tile(fl, n, w_addr[r, s], x_addr + c * k_rows + s * 8, y_addr + c * mp + r * 8, ly)
        return y_addr

    def tile(self, flags, k, w, x, y, ly):
        assert 1 <= k <= KMAX and y % 64 == 0
        self.desc.append(struct.pack("<QQQQ", flags | k << 8 | (ly.zp & 255) << 24 | (ly.lo & 255) << 32
                                     | (ly.hi & 255) << 40, w | x << 32, y, 0))

    def write(self, path, expect):
        """Files for the testbench: <path>.img and <path>.exp."""
        d = self.alloc(b"".join(self.desc), 32)
        with open(f"{path}.img", "wb") as f:
            f.write(struct.pack("<IIQ", d, len(self.desc), self.macs))
            for a, b in self.mem.items():
                f.write(struct.pack("<II", a, len(b)) + b)
        with open(f"{path}.exp", "wb") as f:
            for a, y in expect:
                yy = pad(y, up(y.shape[0]), up(y.shape[1]))
                f.write(struct.pack("<III", a, *yy.shape) + struct.pack("<II", *y.shape) + yy.tobytes())
