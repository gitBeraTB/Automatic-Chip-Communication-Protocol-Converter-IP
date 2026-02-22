// =============================================================================
// File        : protocol_detector.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : FSM-based automatic protocol detector.
//               Samples input bus for DETECT_CYCLES clock cycles and identifies
//               the active protocol by recognising pin-level signatures.
//               Override: when proto_sel_i != PROTO_AUTO the selected protocol
//               is passed through directly without detection.
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module protocol_detector #(
  parameter int DETECT_CYCLES = 8  // How many cycles to sample before deciding
)(
  input  logic        clk,
  input  logic        rst_n,

  // ----- Manual override -----
  input  proto_e      proto_sel_i,  // PROTO_AUTO → run FSM

  // ----- Observable bus pins -----
  // AXI4-Lite signature pins
  input  logic        awvalid_i,
  input  logic        arvalid_i,
  input  logic        wvalid_i,

  // AHB-Lite signature pins
  input  logic [1:0]  htrans_i,
  input  logic        hsel_i,

  // APB signature pins
  input  logic        psel_i,
  input  logic        penable_i,

  // SPI signature pins
  input  logic        sclk_i,
  input  logic        cs_n_i,

  // I2C signature pins
  input  logic        scl_i,
  input  logic        sda_i,

  // UART signature pin
  input  logic        rx_i,       // Idle = 1, START bit = 0

  // ----- Outputs -----
  output proto_e      proto_id_o,
  output logic        detect_done_o
);

  // ---------------------------------------------------------------------------
  // Internal signals
  // ---------------------------------------------------------------------------
  typedef enum logic [2:0] {
    DET_IDLE    = 3'd0,
    DET_SAMPLE  = 3'd1,
    DET_DECIDE  = 3'd2,
    DET_DONE    = 3'd3
  } det_state_e;

  det_state_e state_q, state_d;
  int unsigned cnt_q, cnt_d;

  // Signature score counters (saturating at 255)
  logic [7:0] score_axi4_q, score_ahb_q, score_apb_q;
  logic [7:0] score_spi_q,  score_i2c_q, score_uart_q;

  logic [7:0] score_axi4_d, score_ahb_d, score_apb_d;
  logic [7:0] score_spi_d,  score_i2c_d, score_uart_d;

  proto_e      proto_id_q;
  logic        detect_done_q;

  // I2C START condition detector (SDA falling while SCL high)
  logic sda_prev_q;
  logic i2c_start_detected;

  // ---------------------------------------------------------------------------
  // I2C start condition
  // ---------------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) sda_prev_q <= 1'b1;
    else        sda_prev_q <= sda_i;
  end

  assign i2c_start_detected = scl_i & sda_prev_q & ~sda_i; // SDA↓ while SCL=1

  // ---------------------------------------------------------------------------
  // FSM – sequential
  // ---------------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q        <= DET_IDLE;
      cnt_q          <= '0;
      score_axi4_q   <= '0;
      score_ahb_q    <= '0;
      score_apb_q    <= '0;
      score_spi_q    <= '0;
      score_i2c_q    <= '0;
      score_uart_q   <= '0;
      proto_id_q     <= PROTO_NONE;
      detect_done_q  <= 1'b0;
    end else begin
      state_q        <= state_d;
      cnt_q          <= cnt_d;
      score_axi4_q   <= score_axi4_d;
      score_ahb_q    <= score_ahb_d;
      score_apb_q    <= score_apb_d;
      score_spi_q    <= score_spi_d;
      score_i2c_q    <= score_i2c_d;
      score_uart_q   <= score_uart_d;
      proto_id_q     <= proto_id_o;
      detect_done_q  <= detect_done_o;
    end
  end

  // ---------------------------------------------------------------------------
  // FSM – combinational
  // ---------------------------------------------------------------------------
  always_comb begin
    // Defaults
    state_d       = state_q;
    cnt_d         = cnt_q;
    score_axi4_d  = score_axi4_q;
    score_ahb_d   = score_ahb_q;
    score_apb_d   = score_apb_q;
    score_spi_d   = score_spi_q;
    score_i2c_d   = score_i2c_q;
    score_uart_d  = score_uart_q;
    proto_id_o    = proto_id_q;
    detect_done_o = detect_done_q;

    // Manual override – bypass FSM
    if (proto_sel_i != PROTO_AUTO) begin
      proto_id_o    = proto_sel_i;
      detect_done_o = 1'b1;
    end else begin
      case (state_q)
        // ---- IDLE: wait until any bus activity ----
        DET_IDLE: begin
          detect_done_o = 1'b0;
          proto_id_o    = PROTO_NONE;
          if (awvalid_i | arvalid_i | wvalid_i |
              (htrans_i != AHB_IDLE) | hsel_i   |
              psel_i | ~cs_n_i | i2c_start_detected | ~rx_i) begin
            state_d = DET_SAMPLE;
            cnt_d   = 0;
            // Reset scores
            score_axi4_d = '0; score_ahb_d = '0; score_apb_d  = '0;
            score_spi_d  = '0; score_i2c_d = '0; score_uart_d = '0;
          end
        end

        // ---- SAMPLE: accumulate signatures ----
        DET_SAMPLE: begin
          // AXI4: AWVALID or ARVALID or WVALID asserted
          if (awvalid_i | arvalid_i | wvalid_i)
            score_axi4_d = (score_axi4_q == 8'hFF) ? 8'hFF : score_axi4_q + 8'd3;

          // AHB: HTRANS != IDLE and HSEL
          if ((htrans_i != AHB_IDLE) && hsel_i)
            score_ahb_d = (score_ahb_q == 8'hFF) ? 8'hFF : score_ahb_q + 8'd3;

          // APB: PSEL asserted (PENABLE lags one cycle)
          if (psel_i)
            score_apb_d = (score_apb_q == 8'hFF) ? 8'hFF : score_apb_q + 8'd3;

          // SPI: CS_N low and SCLK toggling
          if (~cs_n_i)
            score_spi_d = (score_spi_q == 8'hFF) ? 8'hFF : score_spi_q + 8'd2;

          // I2C: START condition detected
          if (i2c_start_detected)
            score_i2c_d = (score_i2c_q == 8'hFF) ? 8'hFF : score_i2c_q + 8'd4;

          // UART: START bit (low after idle high)
          if (~rx_i)
            score_uart_d = (score_uart_q == 8'hFF) ? 8'hFF : score_uart_q + 8'd2;

          cnt_d = cnt_q + 1;
          if (cnt_q >= DETECT_CYCLES - 1)
            state_d = DET_DECIDE;
        end

        // ---- DECIDE: pick highest score (static local max variable) ----
        DET_DECIDE: begin
          // Compute max inline using nested ternaries (no automatic keyword)
          proto_id_o = PROTO_NONE;
          begin : decide_blk
            logic [7:0] m0, m1, m2, m3, m4, m5;
            m0 = 8'd0;
            m1 = (score_axi4_q  > m0) ? score_axi4_q  : m0;
            m2 = (score_ahb_q   > m1) ? score_ahb_q   : m1;
            m3 = (score_apb_q   > m2) ? score_apb_q   : m2;
            m4 = (score_spi_q   > m3) ? score_spi_q   : m3;
            m5 = (score_i2c_q   > m4) ? score_i2c_q   : m4;
            // Assign winner
            if      (score_axi4_q == m1 && score_axi4_q > 0) proto_id_o = PROTO_AXI4;
            else if (score_ahb_q  == m2 && score_ahb_q  > 0) proto_id_o = PROTO_AHB;
            else if (score_apb_q  == m3 && score_apb_q  > 0) proto_id_o = PROTO_APB;
            else if (score_spi_q  == m4 && score_spi_q  > 0) proto_id_o = PROTO_SPI;
            else if (score_i2c_q  == m5 && score_i2c_q  > 0) proto_id_o = PROTO_I2C;
            else if (score_uart_q  > 0)                        proto_id_o = PROTO_UART;
          end
          state_d = DET_DONE;
        end

        // ---- DONE: hold outputs ----
        DET_DONE: begin
          detect_done_o = 1'b1;
        end

        default: state_d = DET_IDLE;
      endcase
    end
  end

endmodule : protocol_detector
