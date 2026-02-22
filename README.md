# Automatic Chip Communication Protocol Converter IP

A synthesizable **SystemVerilog IP** that automatically detects and converts between industry-standard on-chip communication protocols:

| Source (Slave) | Destination (Master) |
|---|---|
| AXI4-Lite | AHB-Lite, APB, SPI, I2C, UART |
| AHB-Lite  | AXI4-Lite, APB |
| APB       | AXI4-Lite, SPI |

Verified with **Python Cocotb** using a **UVM**-structured testbench (`pyuvm`).

---

## Architecture

```
 Input Bus ──► [ Protocol Detector FSM ]
                        │ proto_id[2:0]
               [ Slave Bridge (AXI4/AHB/APB) ]
                        │ generic_txn_t
               [ Transaction FIFO Buffer ]
                        │
               [ Master Bridge (AHB/APB/AXI4/SPI/I2C/UART) ]
                        │
               Output Bus
```

### RTL Modules (`rtl/`)

| File | Description |
|---|---|
| `protocol_pkg.sv` | Shared enums, structs, parameters |
| `protocol_detector.sv` | Auto-detect FSM (8-state, score-based) |
| `transaction_buffer.sv` | Sync FIFO (depth 16, parameterisable) |
| `axi4_slave_bridge.sv` | AXI4-Lite slave → `generic_txn_t` |
| `ahb_slave_bridge.sv` | AHB-Lite slave → `generic_txn_t` |
| `apb_slave_bridge.sv` | APB slave → `generic_txn_t` |
| `axi4_master_bridge.sv` | `generic_txn_t` → AXI4-Lite master |
| `ahb_master_bridge.sv` | `generic_txn_t` → AHB-Lite master |
| `apb_master_bridge.sv` | `generic_txn_t` → APB master |
| `spi_master_bridge.sv` | `generic_txn_t` → SPI Mode-0 |
| `i2c_master_bridge.sv` | `generic_txn_t` → I2C master |
| `uart_bridge.sv` | `generic_txn_t` → UART 8N1 |
| `protocol_converter_top.sv` | Top-level integration |

---

## Quick Start

### Prerequisites

```bash
# Install simulator
brew install icarus-verilog

# Install Python deps
pip install -r requirements.txt
```

### Running Tests

```bash
# Single test suite
make sim_axi4_to_ahb    # AXI4-Lite → AHB-Lite
make sim_axi4_to_apb    # AXI4-Lite → APB
make sim_axi4_to_spi    # AXI4-Lite → SPI

# All test suites
make all

# View results
make results

# Clean
make clean
```

### Waveforms

VCD dumps are generated at `sim/<testcase>.vcd`.

```bash
# View with GTKWave
gtkwave sim/test_axi4_to_ahb.vcd &
```

---

## Testbench Structure (`tb/`)

```
tb/
├── uvm_base/            # UVM infrastructure (pyuvm)
│   ├── seq_item.py      # ProtocolSeqItem transaction
│   ├── base_driver.py   # Abstract driver
│   ├── base_monitor.py  # Abstract monitor
│   ├── base_scoreboard.py
│   └── coverage.py      # Functional coverage model
├── agents/              # Protocol-specific UVM agents
│   ├── axi4_agent.py
│   ├── ahb_agent.py
│   ├── apb_agent.py
│   └── spi_agent.py
├── sequences/           # Test sequences
│   ├── basic_seq.py     # Single R/W
│   ├── burst_seq.py     # 16-beat burst
│   ├── stress_seq.py    # 500 random transactions
│   └── corner_case_seq.py
├── test_axi4_to_ahb.py  # AXI4→AHB test suite
├── test_axi4_to_apb.py  # AXI4→APB test suite
└── test_axi4_to_spi.py  # AXI4→SPI test suite
```

### UVM Class Hierarchy

```
uvm_env
 ├── uvm_sequencer  ← sequences
 ├── BaseDriver     ← AXI4/AHB/APB driver
 ├── BaseMonitor    ← input + output monitors
 ├── ProtocolScoreboard  ← pass/fail checking
 └── ProtocolCoverage    ← functional coverage
```

---

## Parameters

| Parameter | Default | Description |
|---|---|---|
| `DATA_W` | 32 | Data bus width (bits) |
| `ADDR_W` | 32 | Address bus width (bits) |
| `FIFO_DEPTH` | 16 | Transaction buffer depth |
| `SPI_CLK_DIV` | 4 | SPI SCK = clk / (2×DIV) |
| `I2C_CLK_DIV` | 50 | I2C SCL = clk / (4×DIV) |
| `UART_DIV` | 868 | Bit period (115200 bps @ 100 MHz) |
| `DETECT_CYCLES` | 8 | Protocol detection window (cycles) |

---

## Protocol Detection

The `protocol_detector` FSM scores bus activity for 8 clock cycles:

| Protocol | Signature |
|---|---|
| AXI4-Lite | `AWVALID` or `ARVALID` assertion |
| AHB-Lite  | `HTRANS ≠ IDLE` and `HSEL` |
| APB       | `PSEL` assertion |
| SPI       | `CS_N` low |
| I2C       | `SDA` falling while `SCL` high (START) |
| UART      | `RX` START bit (high→low) |

Override auto-detection by driving `src_proto_sel_i` ≠ `PROTO_AUTO`.

---

## License

MIT License — free for academic and commercial use.
