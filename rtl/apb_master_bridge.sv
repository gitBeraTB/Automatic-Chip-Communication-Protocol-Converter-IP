// =============================================================================
// File        : apb_master_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : APB master bridge. Pops generic_txn_t and drives APB master
//               bus in two phases: SETUP then ACCESS.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module apb_master_bridge (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- From Transaction Buffer -----
  input  generic_txn_t txn_i,
  input  logic         buf_empty_i,
  output logic         rd_en_o,

  // ----- APB Master Interface -----
  output logic [ADDR_W-1:0]     m_paddr,
  output logic                  m_psel,
  output logic                  m_penable,
  output logic                  m_pwrite,
  output logic [DATA_W-1:0]     m_pwdata,
  output logic [(DATA_W/8)-1:0] m_pstrb,
  input  logic [DATA_W-1:0]     m_prdata,
  input  logic                  m_pready,
  input  logic                  m_pslverr,

  // ----- Read data return -----
  output logic [DATA_W-1:0] rd_data_o,
  output logic              rd_done_o
);

  typedef enum logic [1:0] {
    APB_M_IDLE,
    APB_M_SETUP,
    APB_M_ACCESS
  } apb_m_state_e;

  apb_m_state_e state_q, state_d;
  generic_txn_t txn_q;

  // Flat registers – avoid struct member select in always_comb (Icarus 12)
  logic [ADDR_W-1:0]     txn_addr_q;
  logic [DATA_W-1:0]     txn_wdata_q;
  logic [(DATA_W/8)-1:0] txn_strb_q;
  logic                  txn_wr_en_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q     <= APB_M_IDLE;
      txn_q       <= '0;
      txn_addr_q  <= '0;
      txn_wdata_q <= '0;
      txn_strb_q  <= '1;
      txn_wr_en_q <= 1'b0;
    end else begin
      state_q <= state_d;
      if (state_q == APB_M_IDLE && !buf_empty_i && enable_i) begin
        txn_q       <= txn_i;
        txn_addr_q  <= txn_i.addr;
        txn_wdata_q <= txn_i.wdata;
        txn_strb_q  <= txn_i.strb;
        txn_wr_en_q <= txn_i.wr_en;
      end
    end
  end

  always_comb begin
    state_d   = state_q;
    rd_en_o   = 1'b0;
    m_paddr   = '0;
    m_psel    = 1'b0;
    m_penable = 1'b0;
    m_pwrite  = 1'b0;
    m_pwdata  = '0;
    m_pstrb   = '1;
    rd_data_o = m_prdata;
    rd_done_o = 1'b0;

    if (!enable_i) begin
      // deasserted
    end else begin
      case (state_q)
        APB_M_IDLE: begin
          if (!buf_empty_i) begin
            rd_en_o = 1'b1;
            state_d = APB_M_SETUP;
          end
        end

        APB_M_SETUP: begin
          m_paddr  = txn_addr_q;
          m_psel   = 1'b1;
          m_pwrite = txn_wr_en_q;
          m_pwdata = txn_wdata_q;
          m_pstrb  = txn_strb_q;
          state_d  = APB_M_ACCESS;
        end

        APB_M_ACCESS: begin
          m_paddr   = txn_addr_q;
          m_psel    = 1'b1;
          m_penable = 1'b1;
          m_pwrite  = txn_wr_en_q;
          m_pwdata  = txn_wdata_q;
          m_pstrb   = txn_strb_q;
          if (m_pready) begin
            rd_data_o = m_prdata;
            rd_done_o = 1'b1;
            state_d   = APB_M_IDLE;
          end
        end

        default: state_d = APB_M_IDLE;
      endcase
    end
  end

endmodule : apb_master_bridge
