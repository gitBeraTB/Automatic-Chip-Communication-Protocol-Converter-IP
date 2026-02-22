// =============================================================================
// File        : protocol_converter_top.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : Top-level integration of all slave bridges, master bridges,
//               protocol detector and the shared transaction buffer.
//               proto_sel_i = PROTO_AUTO  → detector FSM decides
//               proto_sel_i = specific    → static selection
// =============================================================================

`timescale 1ns/1ps
import protocol_pkg::*;

module protocol_converter_top #(
  parameter int DETECT_CYCLES = 8,
  parameter int SPI_CLK_DIV_P = SPI_CLK_DIV,
  parameter int I2C_CLK_DIV_P = I2C_CLK_DIV,
  parameter int UART_DIV_P    = UART_DIV
)(
  input  logic clk,
  input  logic rst_n,

  // =====================================================================
  // Control
  // =====================================================================
  input  proto_e src_proto_sel_i, // Which slave bridge is active (or PROTO_AUTO)
  input  proto_e dst_proto_sel_i, // Which master bridge drives output

  // Detector done / detected protocol outputs
  output proto_e      src_proto_detected_o,
  output logic        detect_done_o,

  // =====================================================================
  // AXI4-Lite Slave Ports
  // =====================================================================
  input  logic [ADDR_W-1:0]     s_axi_awaddr,
  input  logic [2:0]            s_axi_awprot,
  input  logic                  s_axi_awvalid,
  output logic                  s_axi_awready,
  input  logic [DATA_W-1:0]     s_axi_wdata,
  input  logic [(DATA_W/8)-1:0] s_axi_wstrb,
  input  logic                  s_axi_wvalid,
  output logic                  s_axi_wready,
  output logic [1:0]            s_axi_bresp,
  output logic                  s_axi_bvalid,
  input  logic                  s_axi_bready,
  input  logic [ADDR_W-1:0]     s_axi_araddr,
  input  logic [2:0]            s_axi_arprot,
  input  logic                  s_axi_arvalid,
  output logic                  s_axi_arready,
  output logic [DATA_W-1:0]     s_axi_rdata,
  output logic [1:0]            s_axi_rresp,
  output logic                  s_axi_rvalid,
  input  logic                  s_axi_rready,

  // =====================================================================
  // AHB-Lite Slave Ports
  // =====================================================================
  input  logic [ADDR_W-1:0] s_ahb_haddr,
  input  logic [2:0]        s_ahb_hburst,
  input  logic [2:0]        s_ahb_hsize,
  input  logic [1:0]        s_ahb_htrans,
  input  logic [DATA_W-1:0] s_ahb_hwdata,
  input  logic              s_ahb_hwrite,
  input  logic              s_ahb_hsel,
  output logic              s_ahb_hready,
  output logic [DATA_W-1:0] s_ahb_hrdata,
  output logic              s_ahb_hresp,

  // =====================================================================
  // APB Slave Ports
  // =====================================================================
  input  logic [ADDR_W-1:0]     s_apb_paddr,
  input  logic                  s_apb_psel,
  input  logic                  s_apb_penable,
  input  logic                  s_apb_pwrite,
  input  logic [DATA_W-1:0]     s_apb_pwdata,
  input  logic [(DATA_W/8)-1:0] s_apb_pstrb,
  output logic [DATA_W-1:0]     s_apb_prdata,
  output logic                  s_apb_pready,
  output logic                  s_apb_pslverr,

  // =====================================================================
  // Master Output Ports (AHB-Lite)
  // =====================================================================
  output logic [ADDR_W-1:0] m_ahb_haddr,
  output logic [2:0]        m_ahb_hburst,
  output logic [3:0]        m_ahb_hprot,
  output logic [2:0]        m_ahb_hsize,
  output logic [1:0]        m_ahb_htrans,
  output logic [DATA_W-1:0] m_ahb_hwdata,
  output logic              m_ahb_hwrite,
  output logic              m_ahb_hsel,
  input  logic              m_ahb_hready,
  input  logic [DATA_W-1:0] m_ahb_hrdata,
  input  logic              m_ahb_hresp,

  // =====================================================================
  // Master Output Ports (APB)
  // =====================================================================
  output logic [ADDR_W-1:0]     m_apb_paddr,
  output logic                  m_apb_psel,
  output logic                  m_apb_penable,
  output logic                  m_apb_pwrite,
  output logic [DATA_W-1:0]     m_apb_pwdata,
  output logic [(DATA_W/8)-1:0] m_apb_pstrb,
  input  logic [DATA_W-1:0]     m_apb_prdata,
  input  logic                  m_apb_pready,
  input  logic                  m_apb_pslverr,

  // =====================================================================
  // Master Output Ports (AXI4-Lite)
  // =====================================================================
  output logic [ADDR_W-1:0]     m_axi_awaddr,
  output logic [2:0]            m_axi_awprot,
  output logic                  m_axi_awvalid,
  input  logic                  m_axi_awready,
  output logic [DATA_W-1:0]     m_axi_wdata,
  output logic [(DATA_W/8)-1:0] m_axi_wstrb,
  output logic                  m_axi_wvalid,
  input  logic                  m_axi_wready,
  input  logic [1:0]            m_axi_bresp,
  input  logic                  m_axi_bvalid,
  output logic                  m_axi_bready,
  output logic [ADDR_W-1:0]     m_axi_araddr,
  output logic [2:0]            m_axi_arprot,
  output logic                  m_axi_arvalid,
  input  logic                  m_axi_arready,
  input  logic [DATA_W-1:0]     m_axi_rdata,
  input  logic [1:0]            m_axi_rresp,
  input  logic                  m_axi_rvalid,
  output logic                  m_axi_rready,

  // =====================================================================
  // Master Output Ports (SPI)
  // =====================================================================
  output logic spi_sclk_o,
  output logic spi_mosi_o,
  input  logic spi_miso_i,
  output logic spi_cs_n_o,

  // =====================================================================
  // Master Output Ports (I2C)
  // =====================================================================
  output logic i2c_scl_o,
  output logic i2c_sda_o,
  input  logic i2c_sda_i,

  // =====================================================================
  // Master Output Ports (UART)
  // =====================================================================
  output logic uart_tx_o,
  input  logic uart_rx_i
);

  // =====================================================================
  // Internal wires
  // =====================================================================
  generic_txn_t buf_wr_data, buf_rd_data;
  logic         buf_wr_en, buf_full, buf_almost_full;
  logic         buf_rd_en, buf_empty, buf_almost_empty;
  logic [$clog2(FIFO_DEPTH):0] buf_count;

  // Master read-return bus (selected master drives these)
  logic [DATA_W-1:0] master_rd_data;
  logic              master_rd_done;

  // Active protocol
  proto_e src_proto_active;

  // Per-slave bridge TX outputs
  generic_txn_t axi4s_txn, ahbs_txn, apbs_txn;
  logic         axi4s_txn_valid, ahbs_txn_valid, apbs_txn_valid;

  // Per-master bridge rd_en outputs
  logic ahbm_rd_en, apbm_rd_en, axi4m_rd_en, spim_rd_en, i2cm_rd_en, uartm_rd_en;
  logic [DATA_W-1:0] ahbm_rd_data, apbm_rd_data, axi4m_rd_data, spim_rd_data, i2cm_rd_data, uartm_rd_data;
  logic              ahbm_rd_done, apbm_rd_done, axi4m_rd_done, spim_rd_done, i2cm_rd_done, uartm_rd_done;

  // Enable signals – explicit assignment avoids implicit-wire warnings in Icarus
  logic en_axi4s, en_ahbs, en_apbs;
  logic en_ahbm, en_apbm, en_axi4m, en_spim, en_i2cm, en_uartm;
  assign en_axi4s = (src_proto_active  == protocol_pkg::PROTO_AXI4);
  assign en_ahbs  = (src_proto_active  == protocol_pkg::PROTO_AHB);
  assign en_apbs  = (src_proto_active  == protocol_pkg::PROTO_APB);
  assign en_ahbm  = (dst_proto_sel_i   == protocol_pkg::PROTO_AHB);
  assign en_apbm  = (dst_proto_sel_i   == protocol_pkg::PROTO_APB);
  assign en_axi4m = (dst_proto_sel_i   == protocol_pkg::PROTO_AXI4);
  assign en_spim  = (dst_proto_sel_i   == protocol_pkg::PROTO_SPI);
  assign en_i2cm  = (dst_proto_sel_i   == protocol_pkg::PROTO_I2C);
  assign en_uartm = (dst_proto_sel_i   == protocol_pkg::PROTO_UART);

  // =====================================================================
  // Protocol Detector
  // =====================================================================
  protocol_detector #(.DETECT_CYCLES(DETECT_CYCLES)) u_detector (
    .clk          (clk),
    .rst_n        (rst_n),
    .proto_sel_i  (src_proto_sel_i),
    .awvalid_i    (s_axi_awvalid),
    .arvalid_i    (s_axi_arvalid),
    .wvalid_i     (s_axi_wvalid),
    .htrans_i     (s_ahb_htrans),
    .hsel_i       (s_ahb_hsel),
    .psel_i       (s_apb_psel),
    .penable_i    (s_apb_penable),
    .sclk_i       (spi_sclk_o),   // loopback to sniff
    .cs_n_i       (spi_cs_n_o),
    .scl_i        (i2c_scl_o),
    .sda_i        (i2c_sda_i),
    .rx_i         (uart_rx_i),
    .proto_id_o   (src_proto_active),
    .detect_done_o(detect_done_o)
  );

  assign src_proto_detected_o = src_proto_active;

  // =====================================================================
  // Transaction Buffer
  // =====================================================================
  // Mux slave bridge outputs based on active source protocol
  always_comb begin
    buf_wr_data  = '0;
    buf_wr_en    = 1'b0;
    case (src_proto_active)
      PROTO_AXI4: begin buf_wr_data = axi4s_txn; buf_wr_en = axi4s_txn_valid; end
      PROTO_AHB:  begin buf_wr_data = ahbs_txn;  buf_wr_en = ahbs_txn_valid;  end
      PROTO_APB:  begin buf_wr_data = apbs_txn;  buf_wr_en = apbs_txn_valid;  end
      default:    begin buf_wr_data = axi4s_txn; buf_wr_en = axi4s_txn_valid; end
    endcase
    // Tag destination protocol
    buf_wr_data.dst_proto = dst_proto_sel_i;
  end

  transaction_buffer #(.DEPTH(FIFO_DEPTH)) u_fifo (
    .clk          (clk),
    .rst_n        (rst_n),
    .wr_data_i    (buf_wr_data),
    .wr_en_i      (buf_wr_en),
    .full_o       (buf_full),
    .almost_full_o(buf_almost_full),
    .rd_data_o    (buf_rd_data),
    .rd_en_i      (buf_rd_en),
    .empty_o      (buf_empty),
    .almost_empty_o(buf_almost_empty),
    .count_o      (buf_count)
  );

  // Mux master bridge rd_en
  always_comb begin
    buf_rd_en = 1'b0;
    case (dst_proto_sel_i)
      PROTO_AHB:  buf_rd_en = ahbm_rd_en;
      PROTO_APB:  buf_rd_en = apbm_rd_en;
      PROTO_AXI4: buf_rd_en = axi4m_rd_en;
      PROTO_SPI:  buf_rd_en = spim_rd_en;
      PROTO_I2C:  buf_rd_en = i2cm_rd_en;
      PROTO_UART: buf_rd_en = uartm_rd_en;
      default:    buf_rd_en = ahbm_rd_en;
    endcase
  end

  // Mux master read-return (back to slave)
  always_comb begin
    master_rd_data = '0;
    master_rd_done = 1'b0;
    case (dst_proto_sel_i)
      PROTO_AHB:  begin master_rd_data = ahbm_rd_data;  master_rd_done = ahbm_rd_done;  end
      PROTO_APB:  begin master_rd_data = apbm_rd_data;  master_rd_done = apbm_rd_done;  end
      PROTO_AXI4: begin master_rd_data = axi4m_rd_data; master_rd_done = axi4m_rd_done; end
      PROTO_SPI:  begin master_rd_data = spim_rd_data;  master_rd_done = spim_rd_done;  end
      PROTO_I2C:  begin master_rd_data = i2cm_rd_data;  master_rd_done = i2cm_rd_done;  end
      PROTO_UART: begin master_rd_data = uartm_rd_data; master_rd_done = uartm_rd_done; end
      default:    begin master_rd_data = ahbm_rd_data;  master_rd_done = ahbm_rd_done;  end
    endcase
  end

  // =====================================================================
  // Slave Bridges
  // =====================================================================
  axi4_slave_bridge u_axi4_slave (
    .clk        (clk),   .rst_n     (rst_n),
    .enable_i   (en_axi4s),
    .s_awaddr   (s_axi_awaddr),  .s_awprot  (s_axi_awprot),
    .s_awvalid  (s_axi_awvalid), .s_awready (s_axi_awready),
    .s_wdata    (s_axi_wdata),   .s_wstrb   (s_axi_wstrb),
    .s_wvalid   (s_axi_wvalid),  .s_wready  (s_axi_wready),
    .s_bresp    (s_axi_bresp),   .s_bvalid  (s_axi_bvalid), .s_bready (s_axi_bready),
    .s_araddr   (s_axi_araddr),  .s_arprot  (s_axi_arprot),
    .s_arvalid  (s_axi_arvalid), .s_arready (s_axi_arready),
    .s_rdata    (s_axi_rdata),   .s_rresp   (s_axi_rresp),
    .s_rvalid   (s_axi_rvalid),  .s_rready  (s_axi_rready),
    .txn_o      (axi4s_txn),     .txn_valid_o(axi4s_txn_valid),
    .buf_full_i (buf_full),
    .rd_data_i  (master_rd_data), .rd_done_i (master_rd_done)
  );

  ahb_slave_bridge u_ahb_slave (
    .clk       (clk),   .rst_n    (rst_n),
    .enable_i  (en_ahbs),
    .s_haddr   (s_ahb_haddr),  .s_hburst (s_ahb_hburst),
    .s_hsize   (s_ahb_hsize),  .s_htrans (s_ahb_htrans),
    .s_hwdata  (s_ahb_hwdata), .s_hwrite (s_ahb_hwrite),
    .s_hsel    (s_ahb_hsel),
    .s_hready  (s_ahb_hready), .s_hrdata (s_ahb_hrdata), .s_hresp (s_ahb_hresp),
    .txn_o     (ahbs_txn),     .txn_valid_o(ahbs_txn_valid),
    .buf_full_i(buf_full),
    .rd_data_i (master_rd_data), .rd_done_i(master_rd_done)
  );

  apb_slave_bridge u_apb_slave (
    .clk       (clk),  .rst_n    (rst_n),
    .enable_i  (en_apbs),
    .s_paddr   (s_apb_paddr),  .s_psel    (s_apb_psel),
    .s_penable (s_apb_penable),.s_pwrite  (s_apb_pwrite),
    .s_pwdata  (s_apb_pwdata), .s_pstrb   (s_apb_pstrb),
    .s_prdata  (s_apb_prdata), .s_pready  (s_apb_pready), .s_pslverr(s_apb_pslverr),
    .txn_o     (apbs_txn),     .txn_valid_o(apbs_txn_valid),
    .buf_full_i(buf_full),
    .rd_data_i (master_rd_data), .rd_done_i(master_rd_done)
  );

  // =====================================================================
  // Master Bridges
  // =====================================================================
  ahb_master_bridge u_ahb_master (
    .clk       (clk),  .rst_n     (rst_n),
    .enable_i  (en_ahbm),
    .txn_i     (buf_rd_data), .buf_empty_i(buf_empty), .rd_en_o(ahbm_rd_en),
    .m_haddr   (m_ahb_haddr),  .m_hburst  (m_ahb_hburst),
    .m_hprot   (m_ahb_hprot),  .m_hsize   (m_ahb_hsize),
    .m_htrans  (m_ahb_htrans), .m_hwdata  (m_ahb_hwdata),
    .m_hwrite  (m_ahb_hwrite), .m_hsel    (m_ahb_hsel),
    .m_hready  (m_ahb_hready), .m_hrdata  (m_ahb_hrdata), .m_hresp(m_ahb_hresp),
    .rd_data_o (ahbm_rd_data), .rd_done_o (ahbm_rd_done)
  );

  apb_master_bridge u_apb_master (
    .clk       (clk),  .rst_n     (rst_n),
    .enable_i  (en_apbm),
    .txn_i     (buf_rd_data), .buf_empty_i(buf_empty), .rd_en_o(apbm_rd_en),
    .m_paddr   (m_apb_paddr),   .m_psel    (m_apb_psel),
    .m_penable (m_apb_penable), .m_pwrite  (m_apb_pwrite),
    .m_pwdata  (m_apb_pwdata),  .m_pstrb   (m_apb_pstrb),
    .m_prdata  (m_apb_prdata),  .m_pready  (m_apb_pready), .m_pslverr(m_apb_pslverr),
    .rd_data_o (apbm_rd_data),  .rd_done_o (apbm_rd_done)
  );

  axi4_master_bridge u_axi4_master (
    .clk       (clk),  .rst_n     (rst_n),
    .enable_i  (en_axi4m),
    .txn_i     (buf_rd_data), .buf_empty_i(buf_empty), .rd_en_o(axi4m_rd_en),
    .m_awaddr  (m_axi_awaddr),  .m_awprot  (m_axi_awprot),  .m_awvalid(m_axi_awvalid), .m_awready(m_axi_awready),
    .m_wdata   (m_axi_wdata),   .m_wstrb   (m_axi_wstrb),   .m_wvalid (m_axi_wvalid),  .m_wready (m_axi_wready),
    .m_bresp   (m_axi_bresp),   .m_bvalid  (m_axi_bvalid),  .m_bready (m_axi_bready),
    .m_araddr  (m_axi_araddr),  .m_arprot  (m_axi_arprot),  .m_arvalid(m_axi_arvalid), .m_arready(m_axi_arready),
    .m_rdata   (m_axi_rdata),   .m_rresp   (m_axi_rresp),   .m_rvalid (m_axi_rvalid),  .m_rready (m_axi_rready),
    .rd_data_o (axi4m_rd_data), .rd_done_o (axi4m_rd_done)
  );

  spi_master_bridge #(.CLK_DIV(SPI_CLK_DIV_P)) u_spi_master (
    .clk        (clk),  .rst_n      (rst_n),
    .enable_i   (en_spim),
    .txn_i      (buf_rd_data), .buf_empty_i(buf_empty), .rd_en_o(spim_rd_en),
    .spi_sclk_o (spi_sclk_o), .spi_mosi_o(spi_mosi_o),
    .spi_miso_i (spi_miso_i), .spi_cs_n_o(spi_cs_n_o),
    .rd_data_o  (spim_rd_data), .rd_done_o(spim_rd_done)
  );

  i2c_master_bridge #(.CLK_DIV(I2C_CLK_DIV_P)) u_i2c_master (
    .clk        (clk),  .rst_n     (rst_n),
    .enable_i   (en_i2cm),
    .txn_i      (buf_rd_data), .buf_empty_i(buf_empty), .rd_en_o(i2cm_rd_en),
    .scl_o      (i2c_scl_o),   .sda_o     (i2c_sda_o), .sda_i  (i2c_sda_i),
    .rd_data_o  (i2cm_rd_data), .rd_done_o (i2cm_rd_done)
  );

  uart_bridge #(.BIT_DIV(UART_DIV_P)) u_uart_master (
    .clk        (clk),  .rst_n     (rst_n),
    .enable_i   (en_uartm),
    .txn_i      (buf_rd_data), .buf_empty_i(buf_empty), .rd_en_o(uartm_rd_en),
    .uart_tx_o  (uart_tx_o),   .uart_rx_i  (uart_rx_i),
    .rd_data_o  (uartm_rd_data), .rd_done_o(uartm_rd_done)
  );

endmodule : protocol_converter_top
