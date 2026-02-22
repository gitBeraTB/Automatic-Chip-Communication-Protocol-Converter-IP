// =============================================================================
// File        : transaction_buffer.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : Parameterised synchronous FIFO used as internal transaction
//               buffer between slave bridges and master bridges.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module transaction_buffer #(
  parameter int DEPTH = FIFO_DEPTH
)(
  input  logic         clk,
  input  logic         rst_n,

  // Write port (from slave bridge)
  input  generic_txn_t wr_data_i,
  input  logic         wr_en_i,
  output logic         full_o,
  output logic         almost_full_o,  // DEPTH-2 entries used

  // Read port (to master bridge)
  output generic_txn_t rd_data_o,
  input  logic         rd_en_i,
  output logic         empty_o,
  output logic         almost_empty_o, // 1 entry left

  // Status
  output logic [$clog2(DEPTH):0] count_o
);

  // ---------------------------------------------------------------------------
  // Storage
  // ---------------------------------------------------------------------------
  generic_txn_t mem [DEPTH];
  logic [$clog2(DEPTH)-1:0] wr_ptr_q, rd_ptr_q;
  logic [$clog2(DEPTH):0]   count_q;

  // ---------------------------------------------------------------------------
  // Status flags
  // ---------------------------------------------------------------------------
  assign full_o         = (count_q == DEPTH[$clog2(DEPTH):0]);
  assign almost_full_o  = (count_q >= DEPTH[$clog2(DEPTH):0] - 2);
  assign empty_o        = (count_q == '0);
  assign almost_empty_o = (count_q == 1);
  assign count_o        = count_q;

  // ---------------------------------------------------------------------------
  // Read data
  // ---------------------------------------------------------------------------
  assign rd_data_o = mem[rd_ptr_q];

  // ---------------------------------------------------------------------------
  // Sequential logic
  // ---------------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      wr_ptr_q <= '0;
      rd_ptr_q <= '0;
      count_q  <= '0;
    end else begin
      // Write
      if (wr_en_i && !full_o) begin
        mem[wr_ptr_q] <= wr_data_i;
        wr_ptr_q      <= wr_ptr_q + 1'b1;
      end

      // Read
      if (rd_en_i && !empty_o) begin
        rd_ptr_q <= rd_ptr_q + 1'b1;
      end

      // Count update
      case ({wr_en_i && !full_o, rd_en_i && !empty_o})
        2'b10:   count_q <= count_q + 1;
        2'b01:   count_q <= count_q - 1;
        default: count_q <= count_q;
      endcase
    end
  end

endmodule : transaction_buffer
