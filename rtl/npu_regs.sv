// AXI4-Lite register block.
//
//   0x00 CTRL        W  [0] start (ignored while busy)   RW [1] interrupt enable
//   0x04 STATUS      R  [0] busy  [1] done  [2] bus error;  write 1 to clear [2:1]
//   0x08 DESC_ADDR   RW 32-byte aligned
//   0x0C DESC_COUNT  RW
//   0x10 CYCLES      R  busy cycles of the last run
//   0x14 MAC_CYCLES  R  cycles in which the array received operands
//   0x18 WAIT_CYCLES R  cycles the compute stage waited for data
//   0x1C TILES       R
//   0x20 ID          R  0x4E505501
module npu_regs (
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
    input  logic        s_arvalid,
    output logic        s_arready,
    input  logic [7:0]  s_araddr,
    output logic        s_rvalid,
    input  logic        s_rready,
    output logic [31:0] s_rdata,
    output logic        start,
    output logic [31:0] desc_addr,
    output logic [15:0] desc_count,
    input  logic        busy,
    input  logic        done,
    input  logic        error,
    input  logic        ev_tile,
    input  logic        ev_mac,
    input  logic        ev_wait,
    output logic        irq
);
  logic        wr, irq_en, done_q, err_q, busy_q, tile_q, mac_q, wait_q;
  logic [5:0]  wa;
  logic [31:0] cycles, macs, waits, tiles;
  // Accept address and data together, one access at a time. No ready signal
  // depends on another input of the block, which keeps the port paths short.
  assign wr        = s_awvalid && s_wvalid && !s_bvalid;
  assign s_awready = wr;
  assign s_wready  = wr;
  assign s_arready = !s_rvalid;
  assign wa        = s_awaddr[7:2];
  assign irq       = irq_en && done_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      start      <= 1'b0;
      busy_q     <= 1'b0;
      {tile_q, mac_q, wait_q} <= '0;
      s_bvalid   <= 1'b0;
      s_rvalid   <= 1'b0;
      s_rdata    <= '0;
      irq_en     <= 1'b0;
      done_q     <= 1'b0;
      err_q      <= 1'b0;
      desc_addr  <= '0;
      desc_count <= '0;
      cycles     <= '0;
      macs       <= '0;
      waits      <= '0;
      tiles      <= '0;
    end else begin
      start  <= wr && wa == 6'd0 && s_wdata[0] && !busy && !start && desc_count != 0;
      busy_q <= busy;
      {tile_q, mac_q, wait_q} <= {ev_tile, ev_mac, ev_wait};
      if (s_bready) s_bvalid <= 1'b0;
      if (wr) begin
        s_bvalid <= 1'b1;
        case (wa)
          6'd0: irq_en <= s_wdata[1];
          6'd1: begin
            if (s_wdata[1]) done_q <= 1'b0;
            if (s_wdata[2]) err_q  <= 1'b0;
          end
          6'd2: desc_addr  <= {s_wdata[31:5], 5'd0};
          6'd3: desc_count <= s_wdata[15:0];
          default: ;
        endcase
      end
      if (s_rready) s_rvalid <= 1'b0;
      if (s_arvalid && s_arready) begin
        s_rvalid <= 1'b1;
        case (s_araddr[7:2])
          6'd0:    s_rdata <= {30'd0, irq_en, 1'b0};
          6'd1:    s_rdata <= {29'd0, err_q, done_q, busy | start};
          6'd2:    s_rdata <= desc_addr;
          6'd3:    s_rdata <= {16'd0, desc_count};
          6'd4:    s_rdata <= cycles;
          6'd5:    s_rdata <= macs;
          6'd6:    s_rdata <= waits;
          6'd7:    s_rdata <= tiles;
          6'd8:    s_rdata <= 32'h4E50_5501;
          default: s_rdata <= '0;
        endcase
      end
      if (done)  done_q <= 1'b1;
      if (error) err_q  <= 1'b1;
      if (start) begin
        cycles <= '0;
        macs   <= '0;
        waits  <= '0;
        tiles  <= '0;
      end else begin
        cycles <= cycles + {31'd0, busy_q};
        macs   <= macs + {31'd0, mac_q};
        waits  <= waits + {31'd0, wait_q};
        tiles  <= tiles + {31'd0, tile_q};
      end
    end
  end
endmodule
