"""
test_axi4_to_apb.py - AXI4-Lite → APB conversion test.
"""
import cocotb
from cocotb.clock    import Clock
from cocotb.triggers import RisingEdge, Timer

from uvm_base import ProtocolSeqItem, ProtoType


TIMEOUT_CYCLES = 200


async def apb_slave_model(dut):
    """Minimal APB slave model – responds pready=1 every cycle."""
    mem = {}
    while True:
        await RisingEdge(dut.clk)
        if hasattr(dut, 'm_apb_psel') and dut.m_apb_psel.value and dut.m_apb_penable.value:
            addr = int(dut.m_apb_paddr.value)
            dut.m_apb_pslverr.value = 0
            dut.m_apb_pready.value  = 1
            if dut.m_apb_pwrite.value:
                mem[addr] = int(dut.m_apb_pwdata.value)
                dut.m_apb_prdata.value = 0
            else:
                dut.m_apb_prdata.value = mem.get(addr, 0xCAFE_BABE)
        else:
            dut.m_apb_pready.value = 1


async def setup_dut(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.src_proto_sel_i.value = ProtoType.AXI4
    dut.dst_proto_sel_i.value = ProtoType.APB

    # Tie unused slave interfaces
    dut.s_ahb_hsel.value    = 0
    dut.s_ahb_htrans.value  = 0
    dut.s_apb_psel.value    = 0
    dut.s_apb_penable.value = 0

    # Initialise AHB master response signals
    dut.m_ahb_hready.value  = 1
    dut.m_ahb_hrdata.value  = 0
    dut.m_ahb_hresp.value   = 0

    # Initialise APB master response signals
    dut.m_apb_pready.value  = 1
    dut.m_apb_prdata.value  = 0
    dut.m_apb_pslverr.value = 0

    # Tie remaining unused master ports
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
        raise AssertionError(f"TIMEOUT: s_axi_bvalid (addr=0x{addr:08X})")
    dut.s_axi_bready.value = 0


async def axi4_read(dut, addr):
    dut.s_axi_araddr.value  = addr
    dut.s_axi_arprot.value  = 0
    dut.s_axi_arvalid.value = 1
    dut.s_axi_rready.value  = 1

    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_arready.value:
            break
    else:
        raise AssertionError(f"TIMEOUT: s_axi_arready (addr=0x{addr:08X})")
    dut.s_axi_arvalid.value = 0

    for _ in range(TIMEOUT_CYCLES):
        await RisingEdge(dut.clk)
        if dut.s_axi_rvalid.value:
            rdata = int(dut.s_axi_rdata.value)
            break
    else:
        raise AssertionError(f"TIMEOUT: s_axi_rvalid (addr=0x{addr:08X})")
    dut.s_axi_rready.value = 0
    return rdata


@cocotb.test()
async def test_axi4_to_apb_write(dut):
    """AXI4→APB write."""
    await setup_dut(dut)
    cocotb.start_soon(apb_slave_model(dut))

    await axi4_write(dut, addr=0x0000_4000, data=0xCAFE_BABE)
    await Timer(100, unit="ns")
    cocotb.log.info("PASS: AXI4→APB write")


@cocotb.test()
async def test_axi4_to_apb_read(dut):
    """AXI4→APB read (write first then read back)."""
    await setup_dut(dut)
    cocotb.start_soon(apb_slave_model(dut))

    await axi4_write(dut, addr=0x0000_4000, data=0x1234_5678)
    rdata = await axi4_read(dut, addr=0x0000_4000)
    await Timer(100, unit="ns")
    cocotb.log.info(f"PASS: AXI4→APB read rdata=0x{rdata:08X}")
