// =============================================================================
// File        : i2c_master_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : I2C master bridge.
//               Implements START, 7-bit ADDRESS, R/W, DATA, ACK, STOP sequence.
//               Pops generic_txn_t from the buffer. The 7-bit device address is
//               taken from addr[6:0].
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module i2c_master_bridge #(
  parameter int CLK_DIV = I2C_CLK_DIV  // SCL = clk / (4 * CLK_DIV)
)(
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- From Transaction Buffer -----
  input  generic_txn_t txn_i,
  input  logic         buf_empty_i,
  output logic         rd_en_o,

  // ----- I2C Open-Drain Interface -----
  output logic scl_o,
  output logic sda_o,    // drive low to assert; 1 = tri-state (high via pull-up)
  input  logic sda_i,    // sampled on rising SCL

  // ----- Read data return -----
  output logic [DATA_W-1:0] rd_data_o,
  output logic              rd_done_o
);

  // ---------------------------------------------------------------------------
  // I2C state machine
  // ---------------------------------------------------------------------------
  typedef enum logic [3:0] {
    I2C_IDLE,
    I2C_START,
    I2C_ADDR,      // 7 address bits + R/W
    I2C_ADDR_ACK,
    I2C_DATA,      // 8 data bits
    I2C_DATA_ACK,
    I2C_READ_BYTE,
    I2C_READ_ACK,
    I2C_STOP,
    I2C_DONE
  } i2c_state_e;

  i2c_state_e    state_q, state_d;
  generic_txn_t  txn_q;

  // Quarter-clock counter (SCL period = 4 * CLK_DIV)
  logic [$clog2(I2C_CLK_DIV*4)-1:0] clk_cnt_q;
  logic [7:0]  shift_q;  // Data shift register (MSB first)
  logic [7:0]  rx_shift_q;
  logic [2:0]  bit_cnt_q;
  logic        scl_q, sda_q;
  logic [DATA_W-1:0] rd_data_q;

  // Quarter-clock tick
  logic q_tick;
  assign q_tick = (clk_cnt_q == CLK_DIV - 1);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q    <= I2C_IDLE;
      clk_cnt_q  <= '0;
      txn_q      <= '0;
      shift_q    <= '0;
      rx_shift_q <= '0;
      bit_cnt_q  <= 3'd7;
      scl_q      <= 1'b1;
      sda_q      <= 1'b1;
      rd_data_q  <= '0;
    end else begin
      if (clk_cnt_q == CLK_DIV - 1) clk_cnt_q <= '0;
      else                           clk_cnt_q <= clk_cnt_q + 1;

      if (enable_i) begin
        case (state_q)
          I2C_IDLE: begin
            scl_q <= 1'b1; sda_q <= 1'b1;
            if (!buf_empty_i) begin
              txn_q   <= txn_i;
              state_q <= I2C_START;
            end
          end

          // START: SDA falls while SCL high
          I2C_START: begin
            if (q_tick) begin
              sda_q   <= 1'b0;
              shift_q <= {txn_q.addr[6:0], txn_q.wr_en}; // addr[6:0] + R/nW
              bit_cnt_q <= 3'd7;
              state_q   <= I2C_ADDR;
            end
          end

          I2C_ADDR: begin
            if (q_tick) begin
              scl_q <= ~scl_q;
              if (scl_q == 1'b1) begin
                // Falling edge: output next bit
                sda_q   <= shift_q[7];
                shift_q <= {shift_q[6:0], 1'b0};
                if (bit_cnt_q == 0) begin
                  bit_cnt_q <= 3'd7;
                  state_q   <= I2C_ADDR_ACK;
                end else begin
                  bit_cnt_q <= bit_cnt_q - 1;
                end
              end
            end
          end

          I2C_ADDR_ACK: begin
            if (q_tick) begin
              scl_q <= ~scl_q;
              if (scl_q == 1'b0) begin
                // Sample ACK on rising SCL
                // (in real design check sda_i == 0 for ACK)
                sda_q <= 1'b1; // tri-state SDA for ACK
                if (txn_q.wr_en) begin
                  shift_q <= txn_q.wdata[7:0]; // Send LSByte first for simplicity
                  state_q <= I2C_DATA;
                end else begin
                  state_q <= I2C_READ_BYTE;
                end
              end
            end
          end

          I2C_DATA: begin
            if (q_tick) begin
              scl_q <= ~scl_q;
              if (scl_q == 1'b1) begin
                sda_q   <= shift_q[7];
                shift_q <= {shift_q[6:0], 1'b0};
                if (bit_cnt_q == 0) begin
                  bit_cnt_q <= 3'd7;
                  state_q   <= I2C_DATA_ACK;
                end else begin
                  bit_cnt_q <= bit_cnt_q - 1;
                end
              end
            end
          end

          I2C_DATA_ACK: begin
            if (q_tick) begin
              scl_q <= ~scl_q;
              if (scl_q == 1'b0) begin
                state_q <= I2C_STOP;
              end
            end
          end

          I2C_READ_BYTE: begin
            if (q_tick) begin
              scl_q <= ~scl_q;
              if (scl_q == 1'b0) begin
                // Sample on rising
                rx_shift_q <= {rx_shift_q[6:0], sda_i};
                if (bit_cnt_q == 0) begin
                  rd_data_q <= {{(DATA_W-8){1'b0}}, rx_shift_q};
                  bit_cnt_q <= 3'd7;
                  state_q   <= I2C_READ_ACK;
                end else begin
                  bit_cnt_q <= bit_cnt_q - 1;
                end
              end
            end
          end

          I2C_READ_ACK: begin
            if (q_tick) begin
              scl_q <= ~scl_q;
              sda_q <= 1'b0; // Master sends NACK to end
              if (scl_q == 1'b1) state_q <= I2C_STOP;
            end
          end

          // STOP: SDA rises while SCL high
          I2C_STOP: begin
            if (q_tick) begin
              scl_q <= 1'b1;
              sda_q <= 1'b1;
              state_q <= I2C_DONE;
            end
          end

          I2C_DONE: begin
            state_q <= I2C_IDLE;
          end

          default: state_q <= I2C_IDLE;
        endcase
      end
    end
  end

  assign scl_o     = scl_q;
  assign sda_o     = sda_q;
  assign rd_en_o   = (state_q == I2C_IDLE && !buf_empty_i && enable_i);
  assign rd_data_o = rd_data_q;
  assign rd_done_o = (state_q == I2C_DONE);

endmodule : i2c_master_bridge
