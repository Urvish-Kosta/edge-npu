// Top level: AXI4-Lite control port, 64-bit AXI4 master for all data.
module npu (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        s_awvalid,
    output logic        s_awready,
    input  logic [7:0]  s_awaddr,
    input  logic        s_wvalid,
    output logic        s_wready,
    input  logic [31:0] s_wdata,
    output logic        s_bvalid,
    input  logic        s_bready,
    output logic [1:0]  s_bresp,
    input  logic        s_arvalid,
    output logic        s_arready,
    input  logic [7:0]  s_araddr,
    output logic        s_rvalid,
    input  logic        s_rready,
    output logic [31:0] s_rdata,
    output logic [1:0]  s_rresp,
    output logic        m_arvalid,
    input  logic        m_arready,
    output logic [31:0] m_araddr,
    output logic [7:0]  m_arlen,
    output logic [2:0]  m_arsize,
    output logic [1:0]  m_arburst,
    input  logic        m_rvalid,
    output logic        m_rready,
    input  logic [63:0] m_rdata,
    input  logic [1:0]  m_rresp,
    input  logic        m_rlast,
    output logic        m_awvalid,
    input  logic        m_awready,
    output logic [31:0] m_awaddr,
    output logic [7:0]  m_awlen,
    output logic [2:0]  m_awsize,
    output logic [1:0]  m_awburst,
    output logic        m_wvalid,
    input  logic        m_wready,
    output logic [63:0] m_wdata,
    output logic [7:0]  m_wstrb,
    output logic        m_wlast,
    input  logic        m_bvalid,
    output logic        m_bready,
    input  logic [1:0]  m_bresp,
    output logic        irq
);
  // Reset asserts at once and releases in step with the clock.
  logic [1:0] rst_sr;
  logic       rst_i;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) rst_sr <= '0;
    else        rst_sr <= {rst_sr[0], 1'b1};
  assign rst_i = rst_sr[1];

  logic        start, busy, done, ev_tile, ev_mac, ev_wait, rd_err, wr_err;
  logic [31:0] desc_addr, rd_addr, wr_addr;
  logic [15:0] desc_count;
  logic        rd_req, rd_idle, rd_valid, rd_last, wr_open, wr_can_open, wr_push, wr_idle;
  logic [8:0]  rd_beats;
  logic [63:0] rd_data, wr_data;

  assign s_bresp   = 2'b00;
  assign s_rresp   = 2'b00;
  assign m_arsize  = 3'd3;
  assign m_arburst = 2'b01;
  assign m_awlen   = 8'd7;
  assign m_awsize  = 3'd3;
  assign m_awburst = 2'b01;
  assign m_wstrb   = 8'hFF;

  npu_regs u_regs (.clk, .rst_n(rst_i), .s_awvalid, .s_awready, .s_awaddr, .s_wvalid, .s_wready,
                   .s_wdata, .s_bvalid, .s_bready, .s_arvalid, .s_arready, .s_araddr, .s_rvalid,
                   .s_rready, .s_rdata, .start, .desc_addr, .desc_count, .busy, .done,
                   .error(rd_err | wr_err), .ev_tile, .ev_mac, .ev_wait, .irq);
  npu_ctrl u_ctrl (.clk, .rst_n(rst_i), .start, .desc_addr, .desc_count, .busy, .done, .ev_tile,
                   .ev_mac, .ev_wait, .rd_req, .rd_addr, .rd_beats, .rd_idle, .rd_valid, .rd_last,
                   .rd_data, .wr_open, .wr_addr, .wr_can_open, .wr_push, .wr_data, .wr_idle);
  axi_read u_rd (.clk, .rst_n(rst_i), .req(rd_req), .req_addr(rd_addr), .req_beats(rd_beats),
                 .idle(rd_idle), .valid(rd_valid), .data(rd_data), .last(rd_last), .error(rd_err),
                 .arvalid(m_arvalid), .arready(m_arready), .araddr(m_araddr), .arlen(m_arlen),
                 .rvalid(m_rvalid), .rready(m_rready), .rdata(m_rdata), .rresp(m_rresp), .rlast(m_rlast));
  axi_write u_wr (.clk, .rst_n(rst_i), .open(wr_open), .open_addr(wr_addr), .can_open(wr_can_open),
                  .push(wr_push), .push_data(wr_data), .idle(wr_idle), .error(wr_err),
                  .awvalid(m_awvalid), .awready(m_awready), .awaddr(m_awaddr), .wvalid(m_wvalid),
                  .wready(m_wready), .wdata(m_wdata), .wlast(m_wlast), .bvalid(m_bvalid),
                  .bready(m_bready), .bresp(m_bresp));
endmodule
