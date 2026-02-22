// =============================================================================
// File        : protocol_pkg.sv
// Project     : Automatic Chip Communication Protocol Converter IP
// Description : Shared types, enumerations, structs and parameters used across
//               all protocol bridge modules.
// =============================================================================

package protocol_pkg;

  // ---------------------------------------------------------------------------
  // Protocol Enumeration
  // ---------------------------------------------------------------------------
  typedef enum logic [2:0] {
    PROTO_AXI4 = 3'b000,
    PROTO_AHB  = 3'b001,
    PROTO_APB  = 3'b010,
    PROTO_SPI  = 3'b011,
    PROTO_I2C  = 3'b100,
    PROTO_UART = 3'b101,
    PROTO_NONE = 3'b110,
    PROTO_AUTO = 3'b111  // Auto-detect mode
  } proto_e;

  // ---------------------------------------------------------------------------
  // Design Parameters
  // ---------------------------------------------------------------------------
  parameter int DATA_W     = 32;   // Data bus width (bits)
  parameter int ADDR_W     = 32;   // Address bus width (bits)
  parameter int FIFO_DEPTH = 16;   // Transaction buffer depth
  parameter int SPI_CLK_DIV = 4;   // SPI SCK = clk / (2 * SPI_CLK_DIV)
  parameter int I2C_CLK_DIV = 50;  // I2C SCL = clk / (4 * I2C_CLK_DIV)
  parameter int UART_DIV    = 868; // UART bit period = clk / UART_DIV (115200bps @ 100MHz)

  // ---------------------------------------------------------------------------
  // Generic Internal Transaction Struct
  // ---------------------------------------------------------------------------
  typedef struct packed {
    logic [ADDR_W-1:0] addr;    // Target address
    logic [DATA_W-1:0] wdata;   // Write data
    logic [DATA_W-1:0] rdata;   // Read data (filled by master bridge)
    logic              wr_en;   // 1 = write, 0 = read
    logic [(DATA_W/8)-1:0] strb; // Byte enable strobe
    proto_e            src_proto; // Originating protocol
    proto_e            dst_proto; // Destination protocol
    logic              valid;    // Transaction valid
    logic              error;    // Error flag
  } generic_txn_t;

  // ---------------------------------------------------------------------------
  // AXI4-Lite Structs
  // ---------------------------------------------------------------------------
  typedef struct packed {
    logic [ADDR_W-1:0] awaddr;
    logic [2:0]        awprot;
    logic              awvalid;
    logic [DATA_W-1:0] wdata;
    logic [(DATA_W/8)-1:0] wstrb;
    logic              wvalid;
    logic              bready;
    logic [ADDR_W-1:0] araddr;
    logic [2:0]        arprot;
    logic              arvalid;
    logic              rready;
  } axi4_req_t;

  typedef struct packed {
    logic              awready;
    logic              wready;
    logic [1:0]        bresp;
    logic              bvalid;
    logic [DATA_W-1:0] rdata;
    logic [1:0]        rresp;
    logic              rvalid;
    logic              arready;
  } axi4_resp_t;

  // ---------------------------------------------------------------------------
  // AHB-Lite Structs
  // ---------------------------------------------------------------------------
  typedef struct packed {
    logic [ADDR_W-1:0] haddr;
    logic [2:0]        hburst;
    logic              hmastlock;
    logic [3:0]        hprot;
    logic [2:0]        hsize;
    logic [1:0]        htrans;   // 00=IDLE, 10=NONSEQ, 11=SEQ
    logic [DATA_W-1:0] hwdata;
    logic              hwrite;
    logic              hsel;
  } ahb_req_t;

  typedef struct packed {
    logic [DATA_W-1:0] hrdata;
    logic              hready;
    logic              hresp;   // 0=OKAY, 1=ERROR
  } ahb_resp_t;

  // ---------------------------------------------------------------------------
  // APB Structs
  // ---------------------------------------------------------------------------
  typedef struct packed {
    logic [ADDR_W-1:0] paddr;
    logic              psel;
    logic              penable;
    logic              pwrite;
    logic [DATA_W-1:0] pwdata;
    logic [(DATA_W/8)-1:0] pstrb;
  } apb_req_t;

  typedef struct packed {
    logic [DATA_W-1:0] prdata;
    logic              pready;
    logic              pslverr;
  } apb_resp_t;

  // ---------------------------------------------------------------------------
  // Response Codes
  // ---------------------------------------------------------------------------
  parameter logic [1:0] AXI_RESP_OKAY   = 2'b00;
  parameter logic [1:0] AXI_RESP_EXOKAY = 2'b01;
  parameter logic [1:0] AXI_RESP_SLVERR = 2'b10;
  parameter logic [1:0] AXI_RESP_DECERR = 2'b11;

  // ---------------------------------------------------------------------------
  // HTRANS encoding
  // ---------------------------------------------------------------------------
  parameter logic [1:0] AHB_IDLE   = 2'b00;
  parameter logic [1:0] AHB_BUSY   = 2'b01;
  parameter logic [1:0] AHB_NONSEQ = 2'b10;
  parameter logic [1:0] AHB_SEQ    = 2'b11;

endpackage : protocol_pkg
