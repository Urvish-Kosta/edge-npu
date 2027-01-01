// Behavioural stand-in for the SRAM macro in gate-level simulation. Reading and
// writing follow the IHP model; the self-test port must stay off.
module RM_IHPSG13_1P_256x64_c2_bm_bist (
    input  wire        A_CLK, A_MEN, A_WEN, A_REN, A_DLY,
    input  wire [7:0]  A_ADDR,
    input  wire [63:0] A_DIN, A_BM,
    output reg  [63:0] A_DOUT,
    input  wire        A_BIST_CLK, A_BIST_EN, A_BIST_MEN, A_BIST_WEN, A_BIST_REN,
    input  wire [7:0]  A_BIST_ADDR,
    input  wire [63:0] A_BIST_DIN, A_BIST_BM
);
  reg [63:0] mem [0:255];
  always @(posedge A_CLK) begin
    if (A_MEN && A_WEN) mem[A_ADDR] <= (mem[A_ADDR] & ~A_BM) | (A_DIN & A_BM);
    if (A_MEN && A_REN) A_DOUT <= mem[A_ADDR];
    if (A_BIST_EN || !A_DLY) $fatal(1, "SRAM macro tied off wrongly");
  end
endmodule
