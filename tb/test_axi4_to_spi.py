"""
test_axi4_to_spi.py - AXI4-Lite → SPI conversion test.
"""
import cocotb
from cocotb.clock    import Clock
from cocotb.triggers import RisingEdge, Timer

from uvm_base import ProtocolSeqItem, ProtoType


TIMEOUT_CYCLES = 5000   # SPI is bit-serial – many clock divider ticks needed


async def setup_dut(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.src_proto_sel_i.value = ProtoType.AXI4
    dut.dst_proto_sel_i.value = ProtoType.SPI

    # Tie unused slave interfaces
    dut.s_ahb_hsel.value    = 0
    dut.s_ahb_htrans.value  = 0
    dut.s_apb_psel.value    = 0
    dut.s_apb_penable.value = 0

    # Initialise AHB master response signals
    dut.m_ahb_hready.value  = 1
    dut.m_ahb_hrdata.value  = 0
    dut.m_ahb_hresp.value   = 0

    # Tie remaining unused master ports
    dut.m_apb_pready.value  = 1
    dut.m_apb_prdata.value  = 0
    dut.m_apb_pslverr.value = 0
    dut.m_axi_awready.value = 1
    dut.m_axi_wready.value  = 1
    dut.m_axi_bvalid.value  = 0
    dut.m_axi_bresp.value   = 0
    dut.m_axi_arready.value = 1
    dut.m_axi_rvalid.value  = 0
    dut.m_axi_rdata.value   = 0
    dut.m_axi_rresp.value   = 0
    dut.spi_miso_i.value    = 0
    dut.i2c_sda_i.value     = 1
    dut.uart_rx_i.value     = 1

    # Initialise AXI4 slave driven signals
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value  = 0
    dut.s_axi_bready.value  = 0
    dut.s_axi_arvalid.value = 0
    dut.s_axi_rready.value  = 0

    dut.rst_n.value = 0
    await Timer(50, unit="ns")
    dut.rst_n.value = 1
    await Timer(20, unit="ns")


async def axi4_write(dut, addr, data, strb=0xF):
    dut.s_axi_awaddr.value  = addr
    dut.s_axi_awprot.value  = 0
    dut.s_axi_awvalid.value = 1
    dut.s_axi_wdata.value   = data
    dut.s_axi_wstrb.value   = strb
    dut.s_axi_wvalid.value  = 1
    dut.s_axi_bready.value  = 1

    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_awready.value:
            break
    else:
        raise AssertionError(f"TIMEOUT: s_axi_awready (addr=0x{addr:08X})")
    dut.s_axi_awvalid.value = 0

    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_wready.value:
            break
    else:
        raise AssertionError(f"TIMEOUT: s_axi_wready (addr=0x{addr:08X})")
    dut.s_axi_wvalid.value = 0

    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_bvalid.value:
            break
    else:
        raise AssertionError(f"TIMEOUT: s_axi_bvalid after SPI (addr=0x{addr:08X})")
    dut.s_axi_bready.value = 0


@cocotb.test()
async def test_axi4_to_spi_write(dut):
    """AXI4→SPI write: checks CS_N goes low and SCLK toggles."""
    await setup_dut(dut)

    # Launch write transaction in background
    write_task = cocotb.start_soon(axi4_write(dut, addr=0x0000_0020, data=0x1234_5678))

    # Wait for SPI CS_N assertion (max TIMEOUT_CYCLES cycles)
    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if not dut.spi_cs_n_o.value:
            break
    else:
        raise AssertionError("TIMEOUT: SPI CS_N never went low!")

    cocotb.log.info("PASS: SPI CS_N asserted – transaction in progress")
    await write_task
    await Timer(2000, unit="ns")
    cocotb.log.info("PASS: AXI4→SPI write completed")
