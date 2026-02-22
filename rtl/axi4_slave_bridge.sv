// =============================================================================
// File        : axi4_slave_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : AXI4-Lite slave interface.
//               Captures AXI4-Lite write and read transactions, converts them
//               to generic_txn_t, and pushes them into the transaction buffer.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module axi4_slave_bridge (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,    // Asserted when detector selects AXI4

  // ----- AXI4-Lite Slave Interface -----
  // Write Address Channel
  input  logic [ADDR_W-1:0] s_awaddr,
  input  logic [2:0]        s_awprot,
  input  logic              s_awvalid,
  output logic              s_awready,

  // Write Data Channel
  input  logic [DATA_W-1:0]     s_wdata,
  input  logic [(DATA_W/8)-1:0] s_wstrb,
  input  logic                  s_wvalid,
  output logic                  s_wready,

  // Write Response Channel
  output logic [1:0]  s_bresp,
  output logic        s_bvalid,
  input  logic        s_bready,

  // Read Address Channel
  input  logic [ADDR_W-1:0] s_araddr,
  input  logic [2:0]        s_arprot,
  input  logic              s_arvalid,
  output logic              s_arready,

  // Read Data Channel
  output logic [DATA_W-1:0] s_rdata,
  output logic [1:0]        s_rresp,
  output logic              s_rvalid,
  input  logic              s_rready,

  // ----- To Transaction Buffer -----
  output generic_txn_t txn_o,
  output logic         txn_valid_o,
  input  logic         buf_full_i,

  // ----- From Master Bridge (read return data) -----
  input  logic [DATA_W-1:0] rd_data_i,
  input  logic              rd_done_i
);

  // ---------------------------------------------------------------------------
  // FSM
  // ---------------------------------------------------------------------------
  typedef enum logic [2:0] {
    IDLE,
    WRITE_ADDR,
    WRITE_DATA,
    WRITE_RESP,
    READ_ADDR,
    READ_WAIT,
    READ_DATA
  } axi4s_state_e;

  axi4s_state_e state_q, state_d;

  logic [ADDR_W-1:0]     captured_addr_q;
  logic [DATA_W-1:0]     captured_wdata_q;
  logic [(DATA_W/8)-1:0] captured_strb_q;
  logic                  is_write_q;

  // ---------------------------------------------------------------------------
  // Sequential
  // ---------------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q          <= IDLE;
      captured_addr_q  <= '0;
      captured_wdata_q <= '0;
      captured_strb_q  <= '0;
      is_write_q       <= 1'b0;
    end else begin
      state_q <= state_d;
      if (state_q == IDLE || state_q == WRITE_ADDR) begin
        if (s_awvalid && !buf_full_i) begin
          captured_addr_q <= s_awaddr;
          is_write_q      <= 1'b1;
        end else if (s_arvalid && !buf_full_i) begin
          captured_addr_q <= s_araddr;
          is_write_q      <= 1'b0;
        end
      end
      if (state_q == WRITE_ADDR || state_q == WRITE_DATA) begin
        if (s_wvalid) begin
          captured_wdata_q <= s_wdata;
          captured_strb_q  <= s_wstrb;
        end
      end
    end
  end

  // ---------------------------------------------------------------------------
  // Combinational
  // ---------------------------------------------------------------------------
  always_comb begin
    state_d     = state_q;
    s_awready   = 1'b0;
    s_wready    = 1'b0;
    s_bresp     = AXI_RESP_OKAY;
    s_bvalid    = 1'b0;
    s_arready   = 1'b0;
    s_rdata     = rd_data_i;
    s_rresp     = AXI_RESP_OKAY;
    s_rvalid    = 1'b0;
    txn_valid_o = 1'b0;
    txn_o       = '0;

    if (!enable_i) begin
      // Deassert everything when not selected
    end else begin
      case (state_q)
        IDLE: begin
          if (s_awvalid && !buf_full_i) begin
            s_awready = 1'b1;
            state_d   = WRITE_DATA;
          end else if (s_arvalid && !buf_full_i) begin
            s_arready = 1'b1;
            state_d   = READ_WAIT;
          end
        end

        WRITE_ADDR: begin
          if (!buf_full_i) begin
            s_awready = 1'b1;
            state_d   = WRITE_DATA;
          end
        end

        WRITE_DATA: begin
          s_wready = 1'b1;
          if (s_wvalid) begin
            txn_o.addr      = captured_addr_q;
            txn_o.wdata     = s_wdata;
            txn_o.wr_en     = 1'b1;
            txn_o.strb      = s_wstrb;
            txn_o.src_proto = PROTO_AXI4;
            txn_o.dst_proto = PROTO_NONE;
            txn_o.valid     = 1'b1;
            txn_o.error     = 1'b0;
            txn_valid_o     = 1'b1;
            state_d         = WRITE_RESP;
          end
        end

        WRITE_RESP: begin
          s_bvalid = 1'b1;
          s_bresp  = AXI_RESP_OKAY;
          if (s_bready) state_d = IDLE;
        end

        READ_WAIT: begin
          // Wait for master bridge to complete the read
          if (rd_done_i) begin
            state_d = READ_DATA;
          end
        end

        READ_DATA: begin
          s_rvalid = 1'b1;
          s_rdata  = rd_data_i;
          s_rresp  = AXI_RESP_OKAY;
          if (s_rready) state_d = IDLE;
        end

        default: state_d = IDLE;
      endcase
    end
  end

  // For read transactions: push to buffer when arvalid accepted
  // (handled separately via combinational txn_o override below)
  always_comb begin
    if (enable_i && state_q == IDLE && s_arvalid && !buf_full_i) begin
      txn_o.addr      = s_araddr;
      txn_o.wdata     = '0;
      txn_o.wr_en     = 1'b0;
      txn_o.strb      = '1;
      txn_o.src_proto = PROTO_AXI4;
      txn_o.dst_proto = PROTO_NONE;
      txn_o.valid     = 1'b1;
      txn_o.error     = 1'b0;
      txn_valid_o     = 1'b1;
    end
  end

endmodule : axi4_slave_bridge
