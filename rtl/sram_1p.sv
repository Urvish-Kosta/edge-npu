// 256 x 64-bit single-port SRAM, read data one cycle after the address.
// With IHP_SRAM defined it instantiates the IHP SG13G2 macro; otherwise it is a
// behavioural model with the same timing.
module sram_1p (
    input  logic        clk,
    input  logic        en,
    input  logic        we,
    input  logic [7:0]  addr,
    input  logic [63:0] wdata,
    output logic [63:0] rdata
);
`ifdef IHP_SRAM
  RM_IHPSG13_1P_256x64_c2_bm_bist u_mem (
      .A_CLK(clk), .A_MEN(en), .A_WEN(we), .A_REN(~we), .A_ADDR(addr), .A_DIN(wdata),
      .A_DLY(1'b1), .A_DOUT(rdata), .A_BM({64{1'b1}}),
      .A_BIST_CLK(1'b0), .A_BIST_EN(1'b0), .A_BIST_MEN(1'b0), .A_BIST_WEN(1'b0),
      .A_BIST_REN(1'b0), .A_BIST_ADDR(8'd0), .A_BIST_DIN(64'd0), .A_BIST_BM(64'd0));
`else
  logic [63:0] mem [0:255];
  always_ff @(posedge clk)
    if (en) begin
      if (we) mem[addr] <= wdata;
      else    rdata <= mem[addr];
    end
`endif
endmodule
