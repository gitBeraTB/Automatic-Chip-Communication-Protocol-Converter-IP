// =============================================================================
// File        : axi4_master_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : AXI4-Lite master bridge. Pops generic_txn_t from the buffer
//               and issues AXI4-Lite master transactions.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module axi4_master_bridge (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- From Transaction Buffer -----
  input  generic_txn_t txn_i,
  input  logic         buf_empty_i,
  output logic         rd_en_o,

  // ----- AXI4-Lite Master Interface -----
  // Write Address
  output logic [ADDR_W-1:0] m_awaddr,
  output logic [2:0]        m_awprot,
  output logic              m_awvalid,
  input  logic              m_awready,
  // Write Data
  output logic [DATA_W-1:0]     m_wdata,
  output logic [(DATA_W/8)-1:0] m_wstrb,
  output logic                  m_wvalid,
  input  logic                  m_wready,
  // Write Response
  input  logic [1:0]  m_bresp,
  input  logic        m_bvalid,
  output logic        m_bready,
  // Read Address
  output logic [ADDR_W-1:0] m_araddr,
  output logic [2:0]        m_arprot,
  output logic              m_arvalid,
  input  logic              m_arready,
  // Read Data
  input  logic [DATA_W-1:0] m_rdata,
  input  logic [1:0]        m_rresp,
  input  logic              m_rvalid,
  output logic              m_rready,

  // ----- Read data return -----
  output logic [DATA_W-1:0] rd_data_o,
  output logic              rd_done_o
);

  typedef enum logic [2:0] {
    AXI4M_IDLE,
    AXI4M_WADDR,
    AXI4M_WDATA,
    AXI4M_WRESP,
    AXI4M_RADDR,
    AXI4M_RDATA
  } axi4m_state_e;

  axi4m_state_e  state_q, state_d;
  generic_txn_t  txn_q;

  // Flat registers to avoid Icarus 12 struct-select-in-always_comb limitation
  logic [ADDR_W-1:0]     txn_addr_q;
  logic [DATA_W-1:0]     txn_wdata_q;
  logic [(DATA_W/8)-1:0] txn_strb_q;
  logic                  txn_wr_en_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q     <= AXI4M_IDLE;
      txn_q       <= '0;
      txn_addr_q  <= '0;
      txn_wdata_q <= '0;
      txn_strb_q  <= '1;
      txn_wr_en_q <= 1'b0;
    end else begin
      state_q <= state_d;
      if (state_q == AXI4M_IDLE && !buf_empty_i && enable_i) begin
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
    m_awaddr  = '0; m_awprot = '0; m_awvalid = 1'b0;
    m_wdata   = '0; m_wstrb  = '1; m_wvalid  = 1'b0;
    m_bready  = 1'b0;
    m_araddr  = '0; m_arprot = '0; m_arvalid = 1'b0;
    m_rready  = 1'b0;
    rd_data_o = m_rdata;
    rd_done_o = 1'b0;

    if (!enable_i) begin
      // deasserted
    end else begin
      case (state_q)
        AXI4M_IDLE: begin
          if (!buf_empty_i) begin
            rd_en_o = 1'b1;
            if (txn_wr_en_q) state_d = AXI4M_WADDR;
            else              state_d = AXI4M_RADDR;
          end
        end

        AXI4M_WADDR: begin
          m_awaddr  = txn_addr_q;
          m_awvalid = 1'b1;
          if (m_awready) state_d = AXI4M_WDATA;
        end

        AXI4M_WDATA: begin
          m_wdata  = txn_wdata_q;
          m_wstrb  = txn_strb_q;
          m_wvalid = 1'b1;
          if (m_wready) state_d = AXI4M_WRESP;
        end

        AXI4M_WRESP: begin
          m_bready = 1'b1;
          if (m_bvalid) begin
            rd_done_o = 1'b1;
            state_d   = AXI4M_IDLE;
          end
        end

        AXI4M_RADDR: begin
          m_araddr  = txn_addr_q;
          m_arvalid = 1'b1;
          if (m_arready) state_d = AXI4M_RDATA;
        end

        AXI4M_RDATA: begin
          m_rready = 1'b1;
          if (m_rvalid) begin
            rd_data_o = m_rdata;
            rd_done_o = 1'b1;
            state_d   = AXI4M_IDLE;
          end
        end

        default: state_d = AXI4M_IDLE;
      endcase
    end
  end

endmodule : axi4_master_bridge
