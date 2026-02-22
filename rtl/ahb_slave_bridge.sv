// =============================================================================
// File        : ahb_slave_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : AHB-Lite slave bridge. Captures AHB-Lite bus transactions and
//               converts them to generic_txn_t for the internal buffer.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module ahb_slave_bridge (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- AHB-Lite Slave Interface -----
  input  logic [ADDR_W-1:0] s_haddr,
  input  logic [2:0]        s_hburst,
  input  logic [2:0]        s_hsize,
  input  logic [1:0]        s_htrans,
  input  logic [DATA_W-1:0] s_hwdata,
  input  logic              s_hwrite,
  input  logic              s_hsel,
  output logic              s_hready,
  output logic [DATA_W-1:0] s_hrdata,
  output logic              s_hresp,

  // ----- To Transaction Buffer -----
  output generic_txn_t txn_o,
  output logic         txn_valid_o,
  input  logic         buf_full_i,

  // ----- Read data return -----
  input  logic [DATA_W-1:0] rd_data_i,
  input  logic              rd_done_i
);

  typedef enum logic [1:0] {
    AHB_S_IDLE,
    AHB_S_DATA,
    AHB_S_WAIT_RD
  } ahb_s_state_e;

  ahb_s_state_e  state_q, state_d;
  logic [ADDR_W-1:0] addr_q;
  logic              write_q;
  logic [2:0]        size_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q <= AHB_S_IDLE;
      addr_q  <= '0;
      write_q <= 1'b0;
      size_q  <= 3'b010; // 32-bit default
    end else begin
      state_q <= state_d;
      if (s_hsel && (s_htrans == AHB_NONSEQ || s_htrans == AHB_SEQ) && s_hready) begin
        addr_q  <= s_haddr;
        write_q <= s_hwrite;
        size_q  <= s_hsize;
      end
    end
  end

  always_comb begin
    state_d     = state_q;
    s_hready    = 1'b1;
    s_hrdata    = rd_data_i;
    s_hresp     = 1'b0; // OKAY
    txn_valid_o = 1'b0;
    txn_o       = '0;

    if (!enable_i) begin
      // deasserted
    end else begin
      case (state_q)
        AHB_S_IDLE: begin
          if (s_hsel && (s_htrans == AHB_NONSEQ || s_htrans == AHB_SEQ)) begin
            if (s_hwrite) begin
              state_d  = AHB_S_DATA;
              s_hready = !buf_full_i;
            end else begin
              // Read: push immediately with addr
              txn_o.addr      = s_haddr;
              txn_o.wdata     = '0;
              txn_o.wr_en     = 1'b0;
              txn_o.strb      = '1;
              txn_o.src_proto = PROTO_AHB;
              txn_o.valid     = 1'b1;
              txn_valid_o     = !buf_full_i;
              state_d         = AHB_S_WAIT_RD;
              s_hready        = 1'b0;
            end
          end
        end

        AHB_S_DATA: begin
          // Data phase of write
          txn_o.addr      = addr_q;
          txn_o.wdata     = s_hwdata;
          txn_o.wr_en     = 1'b1;
          txn_o.strb      = '1;
          txn_o.src_proto = PROTO_AHB;
          txn_o.valid     = 1'b1;
          txn_valid_o     = !buf_full_i;
          s_hready        = !buf_full_i;
          state_d         = AHB_S_IDLE;
        end

        AHB_S_WAIT_RD: begin
          s_hready = 1'b0;
          if (rd_done_i) begin
            s_hready = 1'b1;
            s_hrdata = rd_data_i;
            state_d  = AHB_S_IDLE;
          end
        end

        default: state_d = AHB_S_IDLE;
      endcase
    end
  end

endmodule : ahb_slave_bridge
