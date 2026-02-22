// =============================================================================
// File        : apb_slave_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : APB slave bridge – captures 2-phase APB transactions and
//               pushes them as generic_txn_t to the internal buffer.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module apb_slave_bridge (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- APB Slave Interface -----
  input  logic [ADDR_W-1:0]     s_paddr,
  input  logic                  s_psel,
  input  logic                  s_penable,
  input  logic                  s_pwrite,
  input  logic [DATA_W-1:0]     s_pwdata,
  input  logic [(DATA_W/8)-1:0] s_pstrb,
  output logic [DATA_W-1:0]     s_prdata,
  output logic                  s_pready,
  output logic                  s_pslverr,

  // ----- To Transaction Buffer -----
  output generic_txn_t txn_o,
  output logic         txn_valid_o,
  input  logic         buf_full_i,

  // ----- Read data return -----
  input  logic [DATA_W-1:0] rd_data_i,
  input  logic              rd_done_i
);

  typedef enum logic [1:0] {
    APB_S_IDLE,
    APB_S_SETUP,  // PSEL=1, PENABLE=0
    APB_S_ACCESS, // PSEL=1, PENABLE=1
    APB_S_WAIT_RD
  } apb_s_state_e;

  apb_s_state_e state_q, state_d;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) state_q <= APB_S_IDLE;
    else        state_q <= state_d;
  end

  always_comb begin
    state_d     = state_q;
    s_prdata    = rd_data_i;
    s_pready    = 1'b0;
    s_pslverr   = 1'b0;
    txn_valid_o = 1'b0;
    txn_o       = '0;

    if (!enable_i) begin
      s_pready = 1'b1; // don't stall if not selected
    end else begin
      case (state_q)
        APB_S_IDLE: begin
          if (s_psel && !s_penable) state_d = APB_S_SETUP;
        end

        APB_S_SETUP: begin
          if (s_psel && s_penable) state_d = APB_S_ACCESS;
        end

        APB_S_ACCESS: begin
          if (s_pwrite) begin
            // Write: pack and push
            txn_o.addr      = s_paddr;
            txn_o.wdata     = s_pwdata;
            txn_o.wr_en     = 1'b1;
            txn_o.strb      = s_pstrb;
            txn_o.src_proto = PROTO_APB;
            txn_o.valid     = 1'b1;
            txn_valid_o     = !buf_full_i;
            s_pready        = !buf_full_i;
            if (!buf_full_i) state_d = APB_S_IDLE;
          end else begin
            // Read: push read request
            txn_o.addr      = s_paddr;
            txn_o.wr_en     = 1'b0;
            txn_o.strb      = '1;
            txn_o.src_proto = PROTO_APB;
            txn_o.valid     = 1'b1;
            txn_valid_o     = !buf_full_i;
            if (!buf_full_i) state_d = APB_S_WAIT_RD;
          end
        end

        APB_S_WAIT_RD: begin
          if (rd_done_i) begin
            s_prdata  = rd_data_i;
            s_pready  = 1'b1;
            state_d   = APB_S_IDLE;
          end
        end

        default: state_d = APB_S_IDLE;
      endcase
    end
  end

endmodule : apb_slave_bridge
