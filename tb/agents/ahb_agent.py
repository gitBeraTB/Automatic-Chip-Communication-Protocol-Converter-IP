"""
AHB-Lite driver, monitor, and agent.
"""
import cocotb
from cocotb.triggers import RisingEdge
from pyuvm import *
from uvm_base import BaseDriver, BaseMonitor, ProtocolSeqItem


class AhbDriver(BaseDriver):

    def start_of_simulation_phase(self):
        dut = self.dut
        dut.s_ahb_hsel.value   = 0
        dut.s_ahb_htrans.value = 0  # IDLE

    async def drive_item(self, item: ProtocolSeqItem):
        dut = self.dut
        # Address phase
        dut.s_ahb_haddr.value  = item.addr
        dut.s_ahb_hwrite.value = int(item.wr_en)
        dut.s_ahb_htrans.value = 0b10  # NONSEQ
        dut.s_ahb_hsel.value   = 1
        dut.s_ahb_hsize.value  = 0b010  # 32-bit
        dut.s_ahb_hburst.value = 0b000  # SINGLE

        await RisingEdge(dut.clk)
        while not dut.s_ahb_hready.value:
            await RisingEdge(dut.clk)

        # Data phase
        if item.wr_en:
            dut.s_ahb_hwdata.value = item.wdata
        dut.s_ahb_htrans.value = 0b00  # IDLE

        await RisingEdge(dut.clk)
        while not dut.s_ahb_hready.value:
            await RisingEdge(dut.clk)

        if not item.wr_en:
            item.rdata = int(dut.s_ahb_hrdata.value)

        dut.s_ahb_hsel.value = 0
        await RisingEdge(dut.clk)


class AhbInputMonitor(BaseMonitor):
    async def sample_bus(self):
        dut = self.dut
        await RisingEdge(dut.clk)
        if dut.s_ahb_hsel.value and int(dut.s_ahb_htrans.value) == 0b10:
            item = ProtocolSeqItem("ahb_in_mon")
            item.addr  = int(dut.s_ahb_haddr.value)
            item.wr_en = bool(dut.s_ahb_hwrite.value)
            return item
        return None


class AhbOutputMonitor(BaseMonitor):
    """Monitors the AHB-Lite master output bus."""
    async def sample_bus(self):
        dut = self.dut
        await RisingEdge(dut.clk)
        if dut.m_ahb_hsel.value and int(dut.m_ahb_htrans.value) == 0b10:
            item = ProtocolSeqItem("ahb_out_mon")
            item.addr  = int(dut.m_ahb_haddr.value)
            item.wr_en = bool(dut.m_ahb_hwrite.value)
            return item
        return None


class AhbAgent(uvm_agent):
    def build_phase(self):
        self.driver  = AhbDriver.create("driver", self)
        self.monitor = AhbInputMonitor.create("monitor", self)
        self.seqr    = uvm_sequencer.create("seqr", self)

    def connect_phase(self):
        self.driver.seq_item_port.connect(self.seqr.seq_item_export)
