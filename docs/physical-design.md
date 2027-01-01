# Physical design

Target: IHP SG13G2, a 130 nm process with an open design kit, at 100 MHz. Timing must
hold in three corners, the slowest being 1.08 V and 125 C.

## Floorplan

The four SRAM macros have all their pins on one long edge. Weights sit along the top,
inputs along the bottom, with pins facing inwards. The array lies between them, so
operands travel towards it from both sides and leave through the middle.

SRAM power pins are vertical Metal4 bars. Horizontal Metal5 straps tie them to the
vertical TopMetal1 grid.

## Getting to 100 MHz

The multiplier array met timing in the first layout. Everything else took several rounds:

| Problem | Fix |
|---|---|
| Requantisation did a 27 x 16 bit multiplication in one cycle | Spread over several stages |
| Bus inputs reached deep into the control logic | All bus signals registered at the boundary |
| Thousands of hold buffers, because the constraints assumed an ideal clock outside the chip | A separate I/O clock with a realistic arrival time |
| One register drove four large multipliers | A copy per lane, in a module that synthesis may not merge. Without that, the copies were optimised away again |
| Adders of 33 to 43 bits took nearly a whole cycle | Smaller partial products, and saturation before rounding |
| Timing met after placement but not with routed wires | Margin during placement, and a repair pass after global routing |

Four lessons stand out:

- **Read the paths, not the summary.** The first report claimed 7 ns of slack. It was
  wrong: a script returned the same path for every corner. The real figure was -3.9 ns.
- **Arithmetic width matters more than logic depth.** Every failing path in the end was a
  carry chain.
- **Pipelining is cheap here.** Tiles overlap, so extra stages barely show: the last
  three stages of requantisation added 9 cycles to a job of 169,000.

- **Check the checker.** The router's antenna report listed hundreds of violations. The
  rule allows an area ratio of 200, or 3200 and more once a junction is connected, and
  every reported ratio lay between the two. IHP's own rule deck counts the junction of the
  driving transistor; this OpenROAD release did not. "Repairing" those nets only damaged
  the layout, so that step was removed and IHP's deck decides.

## Checks

| Check | Tool |
|---|---|
| Timing with extracted wires, three corners | OpenROAD (OpenRCX, OpenSTA) |
| Routing rules | OpenROAD detailed router, 0 violations |
| Antenna rules, IHP's own deck | KLayout 0.30.5 |
| Manufacturing rules, IHP's minimal deck | KLayout |
| Layout versus schematic, SRAM macros as sealed blocks | KLayout |
| Function of the final gates | Verilator, same testbench as the RTL |

## Open issues

The layout matches its schematic, its gates pass the full testbench, and setup and hold
are met in every corner. It is not ready to manufacture. Counts are in the
[results](results/results.md).

- **Slow signals.** About twenty wires switch more slowly than the library allows, and
  some of them feed SRAM inputs. Most are driven by the small delay cells that hold repair
  inserted after the drivers had been sized. The fix is to size the drivers again after
  hold repair and to route again.
- **Metal2 spacing.** In a few places shapes are 0.175 um apart instead of 0.21 um, over
  a length of 5 to 40 nm. The router does not see them; IHP's deck does.
- **Antennas.** A few gates, on three wires, exceed the limit of 200 by up to 20%. A diode
  on each wire would solve it.
- **Metal density.** Simple fill was added but does not reach the required 25% and 35% on
  every layer.
- **IHP's full rule deck** was not completed: one step did not finish on the machine used.

## What is missing for a real tape-out

- I/O pads and a seal ring.
- Scan chains, and a power and IR-drop analysis with real activity.
