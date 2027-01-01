// AXI4 read engine: turns one (address, beats) request into INCR bursts and
// returns the data as a stream. 64-bit bus, one ID, always ready for data.
//
// Bursts never cross a 128-byte line, so they are at most 16 beats long and
// cannot cross a 4 KiB boundary. Up to MAX_OUT bursts may be outstanding, which
// hides memory latency. Everything on the bus is registered. Request addresses must be 8-byte aligned.
module axi_read #(
    parameter int MAX_OUT = 4
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        req,              // pulse while idle
    input  logic [31:0] req_addr,
    input  logic [8:0]  req_beats,        // 1..256
    output logic        idle,
    output logic        valid,
    output logic [63:0] data,
    output logic        last,             // final beat of the request
    output logic        error,            // pulse on a bad response
    output logic        arvalid,
    input  logic        arready,
    output logic [31:0] araddr,
    output logic [7:0]  arlen,
    input  logic        rvalid,
    output logic        rready,
    input  logic [63:0] rdata,
    input  logic [1:0]  rresp,
    input  logic        rlast
);
  logic [8:0]  to_ask, to_get;            // beats not yet requested / received
  logic [31:3] addr;
  logic [2:0]  out;                       // outstanding bursts
  logic [4:0]  room, len;
  logic        launch, last_q, bad_q;
  assign room   = 5'd16 - {1'b0, addr[6:3]};
  assign len    = (to_ask < {4'd0, room}) ? to_ask[4:0] : room;
  assign launch = (to_ask != 0) && (out < 3'(MAX_OUT)) && (!arvalid || arready);
  assign rready = 1'b1;
  assign last   = (to_get == 9'd1);
  assign error  = valid && bad_q;
  assign idle   = (to_get == 0);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      to_ask  <= '0;
      to_get  <= '0;
      addr    <= '0;
      out     <= '0;
      arvalid <= 1'b0;
      valid   <= 1'b0;
    end else begin
      valid <= rvalid;
      if (arready) arvalid <= 1'b0;
      if (req) begin
        addr   <= req_addr[31:3];
        to_ask <= req_beats;
        to_get <= req_beats;
      end else begin
        if (launch) begin
          arvalid <= 1'b1;
          addr    <= {addr[31:7] + 25'd1, 4'd0};    // every later burst starts a line
          to_ask  <= to_ask - {4'd0, len};
        end
        if (valid) to_get <= to_get - 9'd1;
      end
      out <= out + {2'd0, launch} - {2'd0, valid && last_q};
    end
  end
  always_ff @(posedge clk) begin
    if (launch) begin
      araddr <= {addr, 3'b000};
      arlen  <= {3'd0, len - 5'd1};
    end
    data   <= rdata;
    last_q <= rlast;
    bad_q  <= rresp[1];
  end
endmodule
