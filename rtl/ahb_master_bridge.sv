// =============================================================================
// File        : ahb_master_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : AHB-Lite master bridge. Pops generic_txn_t from the internal
//               buffer and issues AHB-Lite transactions on the master bus.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module ahb_master_bridge (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- From Transaction Buffer -----
  input  generic_txn_t txn_i,
  input  logic         buf_empty_i,
  output logic         rd_en_o,

  // ----- AHB-Lite Master Interface -----
  output logic [ADDR_W-1:0] m_haddr,
  output logic [2:0]        m_hburst,
  output logic [3:0]        m_hprot,
  output logic [2:0]        m_hsize,
  output logic [1:0]        m_htrans,
  output logic [DATA_W-1:0] m_hwdata,
  output logic              m_hwrite,
  output logic              m_hsel,
  input  logic              m_hready,
  input  logic [DATA_W-1:0] m_hrdata,
  input  logic              m_hresp,

  // ----- Read data return to slave -----
  output logic [DATA_W-1:0] rd_data_o,
  output logic              rd_done_o
);

  typedef enum logic [2:0] {
    AHB_M_IDLE,
    AHB_M_ADDR,    // Address phase
    AHB_M_DATA,    // Data phase (write)
    AHB_M_READ     // Data phase (read)
  } ahb_m_state_e;

  ahb_m_state_e state_q, state_d;
  generic_txn_t txn_q;

  // Flat registers extracted from txn_q for always_comb compatibility
  logic [ADDR_W-1:0] txn_addr_q;
  logic [DATA_W-1:0] txn_wdata_q;
  logic              txn_wr_en_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q     <= AHB_M_IDLE;
      txn_q       <= '0;
      txn_addr_q  <= '0;
      txn_wdata_q <= '0;
      txn_wr_en_q <= 1'b0;
    end else begin
      state_q <= state_d;
      if (state_q == AHB_M_IDLE && !buf_empty_i && enable_i) begin
        txn_q       <= txn_i;
        txn_addr_q  <= txn_i.addr;
        txn_wdata_q <= txn_i.wdata;
        txn_wr_en_q <= txn_i.wr_en;
      end
    end
  end

  always_comb begin
    state_d   = state_q;
    rd_en_o   = 1'b0;
    m_haddr   = '0;
    m_hburst  = 3'b000; // SINGLE
    m_hprot   = 4'b0011;
    m_hsize   = 3'b010; // 32-bit
    m_htrans  = AHB_IDLE;
    m_hwdata  = '0;
    m_hwrite  = 1'b0;
    m_hsel    = 1'b0;
    rd_data_o = m_hrdata;
    rd_done_o = 1'b0;

    if (!enable_i) begin
      // deasserted
    end else begin
      case (state_q)
        AHB_M_IDLE: begin
          if (!buf_empty_i) begin
            rd_en_o  = 1'b1;
            state_d  = AHB_M_ADDR;
          end
        end

        AHB_M_ADDR: begin
          m_hsel   = 1'b1;
          m_htrans = AHB_NONSEQ;
          m_haddr  = txn_addr_q;
          m_hwrite = txn_wr_en_q;
          m_hsize  = 3'b010;
          if (m_hready) begin
            if (txn_wr_en_q) state_d = AHB_M_DATA;
            else              state_d = AHB_M_READ;
          end
        end

        AHB_M_DATA: begin
          m_hsel   = 1'b1;
          m_htrans = AHB_IDLE;
          m_hwdata = txn_wdata_q;
          if (m_hready) begin
            state_d   = AHB_M_IDLE;
            rd_done_o = 1'b1; // Signal completion (write)
          end
        end

        AHB_M_READ: begin
          m_hsel  = 1'b1;
          m_htrans = AHB_IDLE;
          if (m_hready) begin
            rd_data_o = m_hrdata;
            rd_done_o = 1'b1;
            state_d   = AHB_M_IDLE;
          end
        end

        default: state_d = AHB_M_IDLE;
      endcase
    end
  end

endmodule : ahb_master_bridge
