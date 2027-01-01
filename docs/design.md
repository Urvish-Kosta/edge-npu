# Design notes

Each section gives the choice, the reason and what was given up.

## Output-stationary array

Each unit keeps one output sum and receives a new weight and input every cycle. Sums are
26 bits and never move while they grow; only INT8 operands travel.

*Alternative:* keeping weights in place suits large batches with few weight changes, but
the wide partial sums then move through the array every cycle.

## Broadcast instead of systolic

Rows and columns are driven directly rather than passing operands from unit to unit. At
8 x 8 the wires are short enough: the array met timing in the first layout. Broadcast
needs no skew registers and no cycles to fill and empty the array. It would not scale to,
say, 32 x 32, where a systolic design earns its extra registers.

## One memory layout for inputs and outputs

A word of X holds one input for 8 samples. A word of Y holds one output for the same
8 samples. The two are identical, so a layer's result is the next layer's input as it
stands. The price is that samples are processed in groups of 8.

## Weights carry their own scaling

Bias, multiplier and shift for each output follow the weights in the same burst and are
stored in the same SRAM. They need no separate transfer, address or registers. The SRAM
port is free when they are read, because the array has finished with that tile.

## Four requantisation lanes

A result row takes two cycles instead of one. The multipliers here are large, and the
write bus needs at least 8 cycles per tile anyway. Eight lanes would save 8 cycles per
tile for about twice the area.

## Two SRAM banks per operand

Single-port SRAM cannot be loaded and read at once, so each operand has two banks that
swap. A layer whose weights or inputs repeat keeps its bank and skips the load.

## Read bursts end at 128-byte lines

This limits bursts to 16 beats and guarantees that none crosses a 4 KiB boundary, which
AXI forbids. Only the first burst of a request can be short.

## Fences are explicit

A layer that reads the previous layer's output must wait until it has reached memory. The
compiler knows when that is the case and sets a bit. Checking addresses in hardware would
cost comparators for something known in advance.
