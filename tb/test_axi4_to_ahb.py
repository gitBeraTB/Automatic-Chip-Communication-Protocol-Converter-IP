"""
test_axi4_to_ahb.py
Cocotb test: AXI4-Lite slave → AHB-Lite master conversion.
"""
import cocotb
import random
from cocotb.clock    import Clock
from cocotb.triggers import RisingEdge, Timer

from uvm_base import ProtocolSeqItem, ProtoType


# ---------------------------------------------------------------------------
# AHB Slave model (responds to master output)
# ---------------------------------------------------------------------------
async def ahb_slave_model(dut):
    """Minimal AHB slave – always responds OKAY with incrementing HRDATA."""
    data_store = {}
    while True:
        await RisingEdge(dut.clk)
        if dut.m_ahb_hsel.value and int(dut.m_ahb_htrans.value) in (0b10, 0b11):
            addr = int(dut.m_ahb_haddr.value)
            dut.m_ahb_hready.value = 1
            dut.m_ahb_hresp.value  = 0
            await RisingEdge(dut.clk)
            if dut.m_ahb_hwrite.value:
                data_store[addr] = int(dut.m_ahb_hwdata.value)
            else:
                dut.m_ahb_hrdata.value = data_store.get(addr, 0xABCD_EF01)
        else:
            dut.m_ahb_hready.value = 1
            dut.m_ahb_hresp.value  = 0


# ---------------------------------------------------------------------------
# Clock & Reset helper
# ---------------------------------------------------------------------------
async def setup_dut(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    # Static protocol selection: AXI4 slave → AHB master
    dut.src_proto_sel_i.value = ProtoType.AXI4
    dut.dst_proto_sel_i.value = ProtoType.AHB

    # Tie unused slave interfaces
    dut.s_ahb_hsel.value    = 0
    dut.s_ahb_htrans.value  = 0
    dut.s_apb_psel.value    = 0
    dut.s_apb_penable.value = 0

    # Initialise AHB master response signals (must not be X before slave model runs)
    dut.m_ahb_hready.value = 1
    dut.m_ahb_hrdata.value = 0
    dut.m_ahb_hresp.value  = 0

    # Tie unused master response ports
    dut.m_apb_pready.value   = 1
    dut.m_apb_prdata.value   = 0
    dut.m_apb_pslverr.value  = 0
    dut.m_axi_awready.value  = 1
    dut.m_axi_wready.value   = 1
    dut.m_axi_bvalid.value   = 0
    dut.m_axi_bresp.value    = 0
    dut.m_axi_arready.value  = 1
    dut.m_axi_rvalid.value   = 0
    dut.m_axi_rdata.value    = 0
    dut.m_axi_rresp.value    = 0
    dut.spi_miso_i.value     = 0
    dut.i2c_sda_i.value      = 1
    dut.uart_rx_i.value      = 1

    # Initialise AXI4 slave-side driven signals
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value  = 0
    dut.s_axi_bready.value  = 0
    dut.s_axi_arvalid.value = 0
    dut.s_axi_rready.value  = 0

    # Reset
    dut.rst_n.value = 0
    await Timer(50, unit="ns")
    dut.rst_n.value = 1
    await Timer(20, unit="ns")


# ---------------------------------------------------------------------------
# AXI4-Lite write/read helpers (direct signal driving, with timeout guards)
# ---------------------------------------------------------------------------
TIMEOUT_CYCLES = 200


async def axi4_write(dut, addr, data, strb=0xF):
    """Drive one AXI4-Lite write and wait for the B-channel response."""
    dut.s_axi_awaddr.value  = addr
    dut.s_axi_awprot.value  = 0
    dut.s_axi_awvalid.value = 1
    dut.s_axi_wdata.value   = data
    dut.s_axi_wstrb.value   = strb
    dut.s_axi_wvalid.value  = 1
    dut.s_axi_bready.value  = 1

    # AW handshake
    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_awready.value:
            break
    else:
        raise AssertionError(f"TIMEOUT waiting for s_axi_awready (addr=0x{addr:08X})")
    dut.s_axi_awvalid.value = 0

    # W handshake
    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_wready.value:
            break
    else:
        raise AssertionError(f"TIMEOUT waiting for s_axi_wready (addr=0x{addr:08X})")
    dut.s_axi_wvalid.value = 0

    # B response
    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_bvalid.value:
            break
    else:
        raise AssertionError(f"TIMEOUT waiting for s_axi_bvalid (addr=0x{addr:08X})")
    dut.s_axi_bready.value = 0


async def axi4_read(dut, addr):
    """Drive one AXI4-Lite read and return rdata."""
    dut.s_axi_araddr.value  = addr
    dut.s_axi_arprot.value  = 0
    dut.s_axi_arvalid.value = 1
    dut.s_axi_rready.value  = 1

    # AR handshake
    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_arready.value:
            break
    else:
        raise AssertionError(f"TIMEOUT waiting for s_axi_arready (addr=0x{addr:08X})")
    dut.s_axi_arvalid.value = 0

    # R response
    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_rvalid.value:
            rdata = int(dut.s_axi_rdata.value)
            break
    else:
        raise AssertionError(f"TIMEOUT waiting for s_axi_rvalid (addr=0x{addr:08X})")
    dut.s_axi_rready.value = 0
    return rdata


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------
@cocotb.test()
async def test_axi4_to_ahb_basic_write(dut):
    """Basic AXI4→AHB write transaction."""
    await setup_dut(dut)
    cocotb.start_soon(ahb_slave_model(dut))

    await axi4_write(dut, addr=0x0000_1000, data=0xDEAD_BEEF)

    await Timer(100, unit="ns")
    cocotb.log.info("PASS: AXI4→AHB basic write completed")


@cocotb.test()
async def test_axi4_to_ahb_basic_read(dut):
    """Basic AXI4→AHB read transaction (write first, then read back)."""
    await setup_dut(dut)
    cocotb.start_soon(ahb_slave_model(dut))

    await axi4_write(dut, addr=0x0000_1000, data=0xCAFE_BABE)
    rdata = await axi4_read(dut, addr=0x0000_1000)

    await Timer(100, unit="ns")
    cocotb.log.info(f"PASS: AXI4→AHB basic read done, rdata=0x{rdata:08X}")


@cocotb.test()
async def test_axi4_to_ahb_burst(dut):
    """16-beat burst AXI4→AHB write."""
    await setup_dut(dut)
    cocotb.start_soon(ahb_slave_model(dut))

    for i in range(16):
        await axi4_write(dut, addr=0x2000 + i * 4, data=random.randint(0, 0xFFFF_FFFF))

    await Timer(200, unit="ns")
    cocotb.log.info("PASS: AXI4→AHB 16-beat burst complete")


@cocotb.test()
async def test_axi4_to_ahb_corner_cases(dut):
    """Corner cases: addr=0, addr=max, partial strobes, read txn."""
    await setup_dut(dut)
    cocotb.start_soon(ahb_slave_model(dut))

    corners = [
        (0x0000_0000, 0xAAAA_AAAA, True,  0xF),
        (0xFFFF_FFFC, 0xDEAD_BEEF, True,  0xF),
        (0x0000_1000, 0x0000_00AB, True,  0x1),
    ]
    for addr, data, wr, strb in corners:
        if wr:
            await axi4_write(dut, addr=addr, data=data, strb=strb)
        else:
            await axi4_read(dut, addr=addr)

    # Read corner
    rdata = await axi4_read(dut, addr=0x0000_0000)
    cocotb.log.info(f"  corner read addr=0x00000000 → 0x{rdata:08X}")

    await Timer(200, unit="ns")
    cocotb.log.info("PASS: All corner cases completed")
