"""
SPI output monitor and agent (slave/output side).
"""
import cocotb
from cocotb.triggers import RisingEdge, FallingEdge
from pyuvm import *
from uvm_base import BaseMonitor, ProtocolSeqItem


class SpiOutputMonitor(BaseMonitor):
    """Watches SPI master output (SCLK + MOSI) and decodes frames."""

    async def sample_bus(self):
        dut = self.dut
        # Wait for CS_N falling (start of transaction)
        while True:
            await RisingEdge(dut.clk)
            if hasattr(dut, 'spi_cs_n_o') and not dut.spi_cs_n_o.value:
                break

        # Capture 72 MOSI bits (8 CMD + 32 ADDR + 32 DATA)
        bits = []
        for _ in range(72):
            # Wait rising SCLK
            while not dut.spi_sclk_o.value:
                await RisingEdge(dut.clk)
            bits.append(int(dut.spi_mosi_o.value))
            # Wait falling SCLK
            while dut.spi_sclk_o.value:
                await RisingEdge(dut.clk)

        # Decode
        cmd  = int(''.join(str(b) for b in bits[0:8]),   2)
        addr = int(''.join(str(b) for b in bits[8:40]),  2)
        data = int(''.join(str(b) for b in bits[40:72]), 2)

        item = ProtocolSeqItem("spi_out_mon")
        item.addr  = addr
        item.wdata = data
        item.wr_en = (cmd == 0x02)
        return item


class SpiAgent(uvm_agent):
    """SPI monitoring agent (output side only – no driver needed here)."""
    def build_phase(self):
        self.monitor = SpiOutputMonitor.create("monitor", self)
