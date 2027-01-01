// 8 x 8 output-stationary array of INT8 multiply-accumulate units.
//
// Every cycle, row r receives weight w[r] and column c receives input x[c]; unit
// (r, c) adds w[r] * x[c] to its own accumulator. Operands are broadcast rather
// than passed from unit to unit: at this size the wires are short, and broadcast
// needs no skew registers and no extra cycles to fill and empty the array.
//
// shift moves every accumulator row up by one, so row 0 is always the one being
// read out.
module pe_array #(
    parameter int ACC = 26
) (
    input  logic                  clk,
    input  logic                  en,         // operands valid
    input  logic                  first,      // start a new sum
    input  logic [63:0]           w,
    input  logic [63:0]           x,
    input  logic                  shift,
    output logic [7:0][ACC-1:0]   row0
);
  logic en_q, first_q;
  logic signed [ACC-1:0] acc [0:8][0:7];
  always_ff @(posedge clk) begin
    en_q    <= en;
    first_q <= first;
  end
  for (genvar c = 0; c < 8; c++) begin : g_edge
    assign acc[8][c] = '0;
    assign row0[c]   = acc[0][c];
  end
  for (genvar r = 0; r < 8; r++) begin : g_row
    for (genvar c = 0; c < 8; c++) begin : g_col
      logic signed [15:0] p;
      always_ff @(posedge clk) begin
        if (en) p <= $signed(w[8*r +: 8]) * $signed(x[8*c +: 8]);
        if (en_q)       acc[r][c] <= (first_q ? '0 : acc[r][c]) + ACC'(p);
        else if (shift) acc[r][c] <= acc[r+1][c];
      end
    end
  end
endmodule
