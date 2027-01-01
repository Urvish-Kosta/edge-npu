// AXI4 write engine: one 8-beat burst per result tile. The tile address must be
// 64-byte aligned, so a burst never crosses a 4 KiB boundary.
//
// open announces a tile; its eight words then arrive through push. can_open is
// high when the buffer is empty, so a tile that has been opened always fits.
module axi_write (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        open,
    input  logic [31:0] open_addr,
    output logic        can_open,
    input  logic        push,
    input  logic [63:0] push_data,
    output logic        idle,             // every opened tile is acknowledged
    output logic        error,
    output logic        awvalid,
    input  logic        awready,
    output logic [31:0] awaddr,
    output logic        wvalid,
    input  logic        wready,
    output logic [63:0] wdata,
    output logic        wlast,
    input  logic        bvalid,
    output logic        bready,
    input  logic [1:0]  bresp
);
  logic [63:0] buf_q [0:7];
  logic [3:0]  wptr, rptr;                // 0..8 within the current tile
  logic        open_q;                    // data phase in progress
  logic [2:0]  pend;                      // bursts without a response
  assign can_open = !open_q && !awvalid && (pend < 3'd7);
  assign wvalid   = open_q && (rptr != wptr);
  assign wdata    = buf_q[rptr[2:0]];
  assign wlast    = (rptr == 4'd7);
  assign bready   = 1'b1;
  assign idle     = !open_q && !awvalid && (pend == 0);
  assign error    = bvalid && bresp[1];

  always_ff @(posedge clk) begin
    if (push) buf_q[wptr[2:0]] <= push_data;
    if (open) awaddr <= open_addr;
  end
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      awvalid <= 1'b0;
      open_q  <= 1'b0;
      wptr    <= '0;
      rptr    <= '0;
      pend    <= '0;
    end else begin
      if (awvalid && awready) awvalid <= 1'b0;
      if (push) wptr <= wptr + 4'd1;
      if (wvalid && wready) begin
        rptr <= rptr + 4'd1;
        if (wlast) open_q <= 1'b0;
      end
      if (open) begin
        awvalid <= 1'b1;
        open_q  <= 1'b1;
        wptr    <= '0;
        rptr    <= '0;
      end
      pend <= pend + {2'd0, open} - {2'd0, bvalid};
    end
  end
endmodule
