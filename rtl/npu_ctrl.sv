// Sequencer: walks a list of tile descriptors in memory.
//
// Two stages overlap. The loader fetches the next descriptor and its operands
// into the SRAM bank that is not in use, while the compute stage works on the
// current tile. Results leave through the write engine at the same time.
//
// Descriptor, 32 bytes, little endian, 32-byte aligned:
//   word 0  [0] load W   [1] load X   [2] first   [3] last   [4] fence
//           [16:8] K, 1..248   [31:24] zero point   [39:32] low clamp   [47:40] high clamp
//   word 1  [31:0] address of W   [63:32] address of X
//   word 2  [31:0] address of Y
//   word 3  reserved
//
// A tile computes Y[8][8] = requant(W[8][K] x X[K][8]). Word k of W holds the
// weights of all 8 rows for input k; word k of X holds input k of all 8 columns;
// word r of Y holds output r of all 8 columns, so Y can serve as X of the next
// layer. After its K words, W carries one word per row with bias [25:0],
// multiplier [46:32] and shift [53:48] (only if last is set).
//
// first starts new sums and last writes them out, so K can exceed 248 by chaining
// tiles. Without load W or load X the previous operand is reused. fence waits for
// all earlier results to reach memory before loading.
module npu_ctrl (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        start,
    input  logic [31:0] desc_addr,
    input  logic [15:0] desc_count,       // at least 1
    output logic        busy,
    output logic        done,             // pulse
    output logic        ev_tile,          // a tile started computing
    output logic        ev_mac,           // the array received operands
    output logic        ev_wait,          // compute idle, waiting for the loader
    // Read engine
    output logic        rd_req,
    output logic [31:0] rd_addr,
    output logic [8:0]  rd_beats,
    input  logic        rd_idle,
    input  logic        rd_valid,
    input  logic        rd_last,
    input  logic [63:0] rd_data,
    // Write engine
    output logic        wr_open,
    output logic [31:0] wr_addr,
    input  logic        wr_can_open,
    output logic        wr_push,
    output logic [63:0] wr_data,
    input  logic        wr_idle
);
  localparam int ACC = 26;

  typedef struct packed {
    logic        load_w, load_x, first, last, fence;
    logic [8:0]  k;
    logic [7:0]  zp, lo, hi;
    logic [31:0] y_addr;
  } tile_t;

  // ---- Loader --------------------------------------------------------------
  typedef enum logic [2:0] {L_IDLE, L_REQ_D, L_DESC, L_REQ_W, L_W, L_REQ_X, L_X, L_READY} lstate_t;
  lstate_t     ls;
  tile_t       nxt;                       // tile being loaded
  logic [31:0] w_addr, x_addr, d_addr;
  logic [15:0] left;                      // descriptors still to fetch
  logic [7:0]  ld_cnt;
  logic        nxt_wb, nxt_xb;            // SRAM bank holding its operands
  logic        handoff;

  // ---- Compute -------------------------------------------------------------
  typedef enum logic [1:0] {C_IDLE, C_RUN, C_WAIT, C_DRAIN} cstate_t;
  cstate_t     cs;
  tile_t       cur;
  logic        cur_wb, cur_xb;
  logic [7:0]  k;
  logic [3:0]  step;                      // drain: {row, half}
  logic [2:0]  lat;
  logic        c_last_k;
  assign c_last_k = ({1'b0, k} == cur.k - 9'd1);

  // A new tile may start as soon as the compute stage no longer reads its SRAMs.
  assign handoff = (ls == L_READY) && (cs == C_IDLE);
  assign busy    = (ls != L_IDLE) || (cs != C_IDLE) || !wr_idle || (step_q != 0);
  assign ev_tile = handoff;
  assign ev_wait = (cs == C_IDLE) && (ls != L_IDLE) && (ls != L_READY);

  logic may_load;
  assign may_load = !nxt.fence || ((cs == C_IDLE) && (step_q == 0) && wr_idle);
  always_comb begin
    rd_req   = 1'b0;
    rd_addr  = d_addr;
    rd_beats = 9'd3;
    case (ls)
      L_REQ_D: rd_req = rd_idle;
      L_REQ_W: begin
        rd_req   = rd_idle && may_load;
        rd_addr  = w_addr;
        rd_beats = nxt.k + (nxt.last ? 9'd8 : 9'd0);
      end
      L_REQ_X: begin
        rd_req   = rd_idle && may_load;
        rd_addr  = x_addr;
        rd_beats = nxt.k;
      end
      default: ;
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ls     <= L_IDLE;
      left   <= '0;
      d_addr <= '0;
      ld_cnt <= '0;
      nxt    <= '0;
      w_addr <= '0;
      x_addr <= '0;
      nxt_wb <= 1'b0;
      nxt_xb <= 1'b0;
    end else begin
      case (ls)
        L_IDLE: if (start) begin
          left   <= desc_count;
          d_addr <= desc_addr;
          ls     <= L_REQ_D;
        end
        L_REQ_D: if (rd_req) begin
          ld_cnt <= '0;
          left   <= left - 16'd1;
          d_addr <= d_addr + 32'd32;
          ls     <= L_DESC;
        end
        L_DESC: if (rd_valid) begin
          ld_cnt <= ld_cnt + 8'd1;
          case (ld_cnt[1:0])
            2'd0: begin
              nxt.load_w <= rd_data[0];
              nxt.load_x <= rd_data[1];
              nxt.first  <= rd_data[2];
              nxt.last   <= rd_data[3];
              nxt.fence  <= rd_data[4];
              nxt.k      <= rd_data[16:8];
              nxt.zp     <= rd_data[31:24];
              nxt.lo     <= rd_data[39:32];
              nxt.hi     <= rd_data[47:40];
            end
            2'd1:    {x_addr, w_addr} <= rd_data;
            default: nxt.y_addr <= rd_data[31:0];
          endcase
          if (rd_last) ls <= nxt.load_w ? L_REQ_W : nxt.load_x ? L_REQ_X : L_READY;
        end
        L_REQ_W: if (rd_req) begin
          ld_cnt <= '0;
          nxt_wb <= ~nxt_wb;
          ls     <= L_W;
        end
        L_W: if (rd_valid) begin
          ld_cnt <= ld_cnt + 8'd1;
          if (rd_last) ls <= nxt.load_x ? L_REQ_X : L_READY;
        end
        L_REQ_X: if (rd_req) begin
          ld_cnt <= '0;
          nxt_xb <= ~nxt_xb;
          ls     <= L_X;
        end
        L_X: if (rd_valid) begin
          ld_cnt <= ld_cnt + 8'd1;
          if (rd_last) ls <= L_READY;
        end
        L_READY: if (handoff) ls <= (left == 0) ? L_IDLE : L_REQ_D;
      endcase
    end
  end

  // ---- Compute sequencer ---------------------------------------------------
  // SRAM read (1), operand register (2), product (3), accumulator (4)
  logic drain_go;
  assign drain_go = (cs == C_WAIT) && (lat == 0) && cur.last && wr_can_open;
  assign wr_open  = drain_go;
  assign wr_addr  = cur.y_addr;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      cs     <= C_IDLE;
      cur    <= '0;
      cur_wb <= 1'b0;
      cur_xb <= 1'b0;
      k      <= '0;
      step   <= '0;
      lat    <= '0;
    end else begin
      case (cs)
        C_IDLE: if (handoff) begin
          cur    <= nxt;
          cur_wb <= nxt_wb;
          cur_xb <= nxt_xb;
          k      <= '0;
          cs     <= C_RUN;
        end
        C_RUN: begin
          k <= k + 8'd1;
          if (c_last_k) begin
            // A tile that writes nothing can hand over at once: the next one's
            // operands follow through the same pipeline.
            cs  <= cur.last ? C_WAIT : C_IDLE;
            lat <= 3'd1;
          end
        end
        C_WAIT: begin
          if (lat != 0) lat <= lat - 3'd1;
          step <= '0;
          if (drain_go) cs <= C_DRAIN;
        end
        C_DRAIN: begin
          step <= step + 4'd1;
          if (step == 4'd15) cs <= C_IDLE;
        end
      endcase
    end
  end

  // ---- Operand SRAMs: two banks each ---------------------------------------
  logic        w_we, x_we, c_run, q_rd;
  logic [7:0]  q_addr;
  logic [63:0] w_q [0:1];
  logic [63:0] x_q [0:1];
  assign w_we   = (ls == L_W) && rd_valid;
  assign x_we   = (ls == L_X) && rd_valid;
  assign c_run  = (cs == C_RUN);
  assign q_rd   = drain_go || (cs == C_DRAIN && step[0] && step != 4'd15);
  assign q_addr = cur.k[7:0] + (drain_go ? 8'd0 : {5'd0, step[3:1]} + 8'd1);
  for (genvar b = 0; b < 2; b++) begin : g_bank
    logic lw, lx, cw, cx;
    assign lw = w_we && (nxt_wb == b[0]);
    assign lx = x_we && (nxt_xb == b[0]);
    assign cw = (c_run || q_rd) && (cur_wb == b[0]);
    assign cx = c_run && (cur_xb == b[0]);
    sram_1p u_w (.clk, .en(lw || cw), .we(lw),
                 .addr(lw ? ld_cnt : q_rd ? q_addr : k), .wdata(rd_data), .rdata(w_q[b]));
    sram_1p u_x (.clk, .en(lx || cx), .we(lx),
                 .addr(lx ? ld_cnt : k), .wdata(rd_data), .rdata(x_q[b]));
`ifndef SYNTHESIS
    always_ff @(posedge clk)
      if (((lw && cw) || (lx && cx))) $fatal(1, "npu_ctrl: SRAM port conflict");
`endif
  end

  // ---- Array ---------------------------------------------------------------
  logic        s1_run, s1_first, s2_run, s2_first, s1_wb, s1_xb;
  logic [63:0] w_r, x_r;
  logic [7:0][ACC-1:0] row0;
  logic        shift;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      s1_run <= 1'b0;
      s2_run <= 1'b0;
    end else begin
      s1_run <= c_run;
      s2_run <= s1_run;
    end
  end
  always_ff @(posedge clk) begin
    s1_first <= cur.first && (k == 0);
    s1_wb    <= cur_wb;
    s1_xb    <= cur_xb;
    s2_first <= s1_first;
    if (s1_run) begin
      w_r <= w_q[s1_wb];
      x_r <= x_q[s1_xb];
    end
  end
  assign ev_mac = s2_run;
  pe_array #(.ACC(ACC)) u_array (.clk, .en(s2_run), .first(s2_first), .w(w_r), .x(x_r), .shift, .row0);

  // ---- Result path ---------------------------------------------------------
  // Each row takes two cycles, four columns at a time. Row parameters are read
  // from the W bank one row ahead and registered on the row's first cycle.
  logic [63:0] q_word;
  logic        q_vld, half1, dr1;
  logic [3:0][ACC-1:0] sel;
  logic [31:0] y;
  logic [10:0] v_sr, h_sr;                // valid and half, along the requant pipe
  logic [31:0] y_lo;
  logic [3:0]  step_q;                    // rows still in flight, for busy
  always_ff @(posedge clk) begin
    q_vld <= q_rd;
    if (q_vld) q_word <= w_q[cur_wb];
    half1 <= step[0];
    for (int i = 0; i < 4; i++) sel[i] <= row0[{half1, 2'(i)}];
  end
  assign shift = dr1 && half1;
  requant #(.ACC(ACC)) u_rq (.clk, .acc(sel), .bias(q_sel[25:0]), .mult(q_sel[46:32]),
                             .shift(q_sel[53:48]), .zp(cur_q.zp), .lo(cur_q.lo), .hi(cur_q.hi), .y);
  logic [63:0] q_sel;
  tile_t       cur_q;
  always_ff @(posedge clk) begin
    q_sel <= q_word;
    if (cs == C_DRAIN) cur_q <= cur;      // outlives the tile while results leave
  end
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      dr1    <= 1'b0;
      v_sr   <= '0;
      step_q <= '0;
    end else begin
      dr1    <= (cs == C_DRAIN);
      v_sr   <= {v_sr[9:0], dr1};
      step_q <= step_q + {3'd0, wr_open} * 4'd8 - {3'd0, wr_push};
    end
  end
  always_ff @(posedge clk) begin
    h_sr <= {h_sr[9:0], half1};
    if (v_sr[10] && !h_sr[10]) y_lo <= y;
  end
  assign wr_push = v_sr[10] && h_sr[10];
  assign wr_data = {y, y_lo};

  logic was_busy;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) was_busy <= 1'b0;
    else        was_busy <= busy;
  assign done = was_busy && !busy;
endmodule
