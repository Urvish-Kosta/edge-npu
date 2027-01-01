// One requantisation lane; see requant.sv for the arithmetic.
//
//   1 bias   2 six small products   3-5 add them up   6 shift by 8s
//   7 shift by 0..7   8 saturate to 11 bits   9 round   10 zero point and clamp
//
// The stages are short because a carry chain of about 30 bits already takes most
// of a 10 ns cycle in this process at 1.08 V and 125 C.
//
// The hierarchy is kept through synthesis on purpose. All lanes receive the same
// multiplier and shift; if the tool merges their registers, one flip-flop drives
// four multipliers and becomes the slowest path of the chip.
(* keep_hierarchy *)
module requant_lane #(
    parameter int ACC = 26
) (
    input  logic           clk,
    input  logic [ACC-1:0] acc,
    input  logic [ACC-1:0] bias,
    input  logic [14:0]    mult,
    input  logic [5:0]     shift,
    input  logic [7:0]     zp,
    input  logic [7:0]     lo,
    input  logic [7:0]     hi,
    output logic [7:0]     y
);
  localparam int PW = ACC + 1 + 16;       // product width
  localparam int HB = ACC + 1 - 14;       // upper part of the biased sum
  logic [14:0]           mult1;
  logic [5:0]            sh [1:6];
  logic signed [ACC:0]   s1;
  logic        [18:0]    lo2 [0:2];       // lower 14 bits times a 5-bit digit
  logic signed [HB+5:0]  hi2 [0:2];       // upper bits times a 5-bit digit
  logic signed [ACC+6:0] t3 [0:2];
  logic signed [ACC+6:0] t4;
  logic signed [PW-1:0]  u4, p5, c6, f7;
  logic signed [10:0]    q8;
  logic signed [11:0]    r9;
  logic signed [11:0]    z;
  assign z = r9 + 12'($signed(zp));
  always_ff @(posedge clk) begin
    mult1 <= mult;
    sh[1] <= shift - 6'd1;                // the last position is the rounding step
    for (int i = 2; i <= 6; i++) sh[i] <= sh[i-1];
    s1 <= (ACC+1)'($signed(acc)) + (ACC+1)'($signed(bias));
    for (int d = 0; d < 3; d++) begin
      lo2[d] <= 19'(s1[13:0]) * 19'(mult1[5*d +: 5]);
      hi2[d] <= (HB+6)'($signed(s1[ACC:14])) * (HB+6)'($signed({1'b0, mult1[5*d +: 5]}));
      t3[d]  <= ((ACC+7)'(hi2[d]) <<< 14) + (ACC+7)'({1'b0, lo2[d]});
    end
    u4 <= PW'(t3[0]) + (PW'(t3[1]) <<< 5);
    t4 <= t3[2];
    p5 <= u4 + (PW'(t4) <<< 10);
    c6 <= p5 >>> {sh[5][5:3], 3'd0};
    f7 <= c6 >>> sh[6][2:0];
    // Beyond 11 bits the clamp below gives the same answer for every zero point, so
    // saturating here keeps the rounding adder short.
    if (f7 > PW'(1023))       q8 <= 11'sd1023;
    else if (f7 < -PW'(1024)) q8 <= -11'sd1024;
    else                      q8 <= f7[10:0];
    r9 <= (12'(q8) + 12'sd1) >>> 1;
    if (z < 12'($signed(lo)))      y <= lo;
    else if (z > 12'($signed(hi))) y <= hi;
    else                           y <= z[7:0];
  end
endmodule
