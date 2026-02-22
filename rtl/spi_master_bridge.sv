// =============================================================================
// File        : spi_master_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : SPI master bridge (Mode 0: CPOL=0, CPHA=0).
//               Pops generic_txn_t from the buffer and serialises the address
//               + data over SPI (8-bit command, 32-bit addr, 32-bit data).
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module spi_master_bridge #(
  parameter int CLK_DIV = SPI_CLK_DIV  // SCK = clk / (2 * CLK_DIV)
)(
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- From Transaction Buffer -----
  input  generic_txn_t txn_i,
  input  logic         buf_empty_i,
  output logic         rd_en_o,

  // ----- SPI Master Interface -----
  output logic spi_sclk_o,
  output logic spi_mosi_o,
  input  logic spi_miso_i,
  output logic spi_cs_n_o,

  // ----- Read data return -----
  output logic [DATA_W-1:0] rd_data_o,
  output logic              rd_done_o
);

  // ---------------------------------------------------------------------------
  // Frame format: [7:0] CMD (0x02=WR, 0x03=RD) | [39:8] ADDR | [71:40] DATA
  // Total = 72 bits = 9 bytes
  // ---------------------------------------------------------------------------
  localparam int FRAME_BITS = 8 + ADDR_W + DATA_W; // 72

  typedef enum logic [2:0] {
    SPI_IDLE,
    SPI_START,
    SPI_SHIFT,
    SPI_DONE
  } spi_state_e;

  spi_state_e          state_q, state_d;
  logic [FRAME_BITS-1:0] shift_reg_q;
  logic [DATA_W-1:0]     rx_data_q;
  int unsigned           bit_cnt_q;
  int unsigned           clk_cnt_q;
  logic                  sclk_q;
  generic_txn_t          txn_q;

  // Flat registers – avoid struct member concat in always_ff (Icarus 12)
  logic [ADDR_W-1:0] txn_addr_q;
  logic [DATA_W-1:0] txn_wdata_q;
  logic              txn_wr_en_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q     <= SPI_IDLE;
      shift_reg_q <= '0;
      rx_data_q   <= '0;
      bit_cnt_q   <= 0;
      clk_cnt_q   <= 0;
      sclk_q      <= 1'b0;
      txn_q       <= '0;
      txn_addr_q  <= '0;
      txn_wdata_q <= '0;
      txn_wr_en_q <= 1'b0;
    end else begin
      case (state_q)
        SPI_IDLE: begin
          sclk_q      <= 1'b0;
          shift_reg_q <= '0;
          rx_data_q   <= '0;
          bit_cnt_q   <= 0;
          clk_cnt_q   <= 0;
          if (!buf_empty_i && enable_i) begin
            txn_q       <= txn_i;
            txn_addr_q  <= txn_i.addr;
            txn_wdata_q <= txn_i.wdata;
            txn_wr_en_q <= txn_i.wr_en;
            state_q     <= SPI_START;
          end
        end

        SPI_START: begin
          // Build frame using flat registers (no struct member select)
          shift_reg_q <= {(txn_wr_en_q ? 8'h02 : 8'h03), txn_addr_q, txn_wdata_q};
          bit_cnt_q   <= FRAME_BITS;
          state_q     <= SPI_SHIFT;
        end

        SPI_SHIFT: begin
          clk_cnt_q <= clk_cnt_q + 1;
          if (clk_cnt_q == CLK_DIV - 1) begin
            clk_cnt_q <= 0;
            sclk_q    <= ~sclk_q;
            if (sclk_q == 1'b0) begin
              // Falling edge: shift out MSB
              shift_reg_q <= {shift_reg_q[FRAME_BITS-2:0], 1'b0};
            end else begin
              // Rising edge: sample MISO
              rx_data_q <= {rx_data_q[DATA_W-2:0], spi_miso_i};
              if (bit_cnt_q > 0) bit_cnt_q <= bit_cnt_q - 1;
              if (bit_cnt_q == 1) state_q <= SPI_DONE;
            end
          end
        end

        SPI_DONE: begin
          state_q <= SPI_IDLE;
        end

        default: state_q <= SPI_IDLE;
      endcase
    end
  end

  // Output assignments
  always_comb begin
    state_d       = state_q; // unused (sequential only)
    spi_cs_n_o    = 1'b1;
    spi_sclk_o    = 1'b0;
    spi_mosi_o    = 1'b0;
    rd_en_o       = 1'b0;
    rd_data_o     = rx_data_q;
    rd_done_o     = 1'b0;

    if (enable_i) begin
      case (state_q)
        SPI_IDLE: begin
          if (!buf_empty_i) rd_en_o = 1'b1;
        end
        SPI_SHIFT: begin
          spi_cs_n_o = 1'b0;
          spi_sclk_o = sclk_q;
          spi_mosi_o = shift_reg_q[FRAME_BITS-1];
        end
        SPI_DONE: begin
          spi_cs_n_o = 1'b1;
          rd_done_o  = 1'b1;
          rd_data_o  = rx_data_q;
        end
        default: ;
      endcase
    end
  end

endmodule : spi_master_bridge
