// Requantisation: four lanes, latency 10.
//
//   y = clamp( ((acc + bias) * mult + 2^(shift-1)) >> shift + zp, lo, hi )
//
// The shift is arithmetic, so ties round towards plus infinity. shift must be
// 1..39. bias, mult and shift are per output row; zp, lo and hi per tile.
module requant #(
    parameter int ACC = 26
) (
    input  logic                clk,
    input  logic [3:0][ACC-1:0] acc,
    input  logic [ACC-1:0]      bias,
    input  logic [14:0]         mult,
    input  logic [5:0]          shift,
    input  logic [7:0]          zp,
    input  logic [7:0]          lo,
    input  logic [7:0]          hi,
    output logic [31:0]         y
);
  for (genvar i = 0; i < 4; i++) begin : g_lane
    requant_lane #(.ACC(ACC)) u_lane (.clk, .acc(acc[i]), .bias, .mult, .shift, .zp, .lo, .hi,
                                      .y(y[8*i +: 8]));
  end
endmodule
