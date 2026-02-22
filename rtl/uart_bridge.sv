// =============================================================================
// File        : uart_bridge.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : UART bridge. Pops generic_txn_t from the buffer and
//               serialises one 8N1 UART frame per data byte.
//               Format: CMD(0xAA=WR/0x55=RD) | ADDR[31:0] | DATA[31:0]
//               = 6 bytes total.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module uart_bridge #(
  parameter int BIT_DIV = UART_DIV  // Bit period in clock cycles
)(
  input  logic        clk,
  input  logic        rst_n,
  input  logic        enable_i,

  // ----- From Transaction Buffer -----
  input  generic_txn_t txn_i,
  input  logic         buf_empty_i,
  output logic         rd_en_o,

  // ----- UART Interface -----
  output logic uart_tx_o,
  input  logic uart_rx_i,

  // ----- Read data return -----
  output logic [DATA_W-1:0] rd_data_o,
  output logic              rd_done_o
);

  // ---------------------------------------------------------------------------
  // UART serial frame: 1 start + 8 data + 1 stop = 10 bits
  // ---------------------------------------------------------------------------
  localparam int BYTES_PER_FRAME = 6; // CMD + 4xADDR + DATA (simplified: 1 byte data)

  typedef enum logic [2:0] {
    UART_IDLE,
    UART_LOAD,
    UART_TX_START,
    UART_TX_DATA,
    UART_TX_STOP,
    UART_DONE
  } uart_state_e;

  uart_state_e state_q;
  generic_txn_t txn_q;

  // TX shift register
  logic [9:0]  tx_frame_q;   // start + 8 bits + stop
  logic [3:0]  bit_cnt_q;
  int unsigned baud_cnt_q;

  // Byte stream to transmit
  logic [7:0]  byte_buf [BYTES_PER_FRAME];
  int unsigned byte_idx_q;

  // RX for read responses (simplified: 1 byte return)
  logic [7:0]  rx_data_q;
  logic [DATA_W-1:0] rd_data_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q    <= UART_IDLE;
      txn_q      <= '0;
      tx_frame_q <= 10'h3FF; // idle (all 1s)
      bit_cnt_q  <= '0;
      baud_cnt_q <= 0;
      byte_idx_q <= 0;
      rx_data_q  <= '0;
      rd_data_q  <= '0;
    end else if (enable_i) begin
      case (state_q)
        UART_IDLE: begin
          if (!buf_empty_i) begin
            txn_q   <= txn_i;
            state_q <= UART_LOAD;
          end
        end

        UART_LOAD: begin
          // Build byte stream: CMD | ADDR[31:24] | ADDR[23:16] | ADDR[15:8] | ADDR[7:0] | DATA[7:0]
          byte_buf[0] <= txn_q.wr_en ? 8'hAA : 8'h55;
          byte_buf[1] <= txn_q.addr[31:24];
          byte_buf[2] <= txn_q.addr[23:16];
          byte_buf[3] <= txn_q.addr[15:8];
          byte_buf[4] <= txn_q.addr[7:0];
          byte_buf[5] <= txn_q.wdata[7:0];
          byte_idx_q  <= 0;
          state_q     <= UART_TX_START;
        end

        UART_TX_START: begin
          // Load frame: 0 (start) + data + 1 (stop)
          tx_frame_q <= {1'b1, byte_buf[byte_idx_q], 1'b0};
          bit_cnt_q  <= 4'd9; // 10 bits total (index 9..0)
          baud_cnt_q <= 0;
          state_q    <= UART_TX_DATA;
        end

        UART_TX_DATA: begin
          baud_cnt_q <= baud_cnt_q + 1;
          if (baud_cnt_q == BIT_DIV - 1) begin
            baud_cnt_q <= 0;
            tx_frame_q <= {1'b1, tx_frame_q[9:1]};
            if (bit_cnt_q == 0) begin
              state_q <= UART_TX_STOP;
            end else begin
              bit_cnt_q <= bit_cnt_q - 1;
            end
          end
        end

        UART_TX_STOP: begin
          baud_cnt_q <= baud_cnt_q + 1;
          if (baud_cnt_q == BIT_DIV - 1) begin
            baud_cnt_q <= 0;
            byte_idx_q <= byte_idx_q + 1;
            if (byte_idx_q == BYTES_PER_FRAME - 1) begin
              state_q <= UART_DONE;
            end else begin
              state_q <= UART_TX_START;
            end
          end
        end

        UART_DONE: begin
          rd_data_q <= {{(DATA_W-8){1'b0}}, rx_data_q};
          state_q   <= UART_IDLE;
        end

        default: state_q <= UART_IDLE;
      endcase
    end
  end

  assign uart_tx_o = (state_q == UART_TX_DATA || state_q == UART_TX_STOP) ?
                      tx_frame_q[0] : 1'b1;
  assign rd_en_o   = (state_q == UART_IDLE && !buf_empty_i && enable_i);
  assign rd_data_o = rd_data_q;
  assign rd_done_o = (state_q == UART_DONE) && enable_i;

endmodule : uart_bridge
