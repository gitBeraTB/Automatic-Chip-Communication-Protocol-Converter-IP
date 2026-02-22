"""
APB driver, monitor, and agent.
"""
import cocotb
from cocotb.triggers import RisingEdge
from pyuvm import *
from uvm_base import BaseDriver, BaseMonitor, ProtocolSeqItem


class ApbDriver(BaseDriver):

    def start_of_simulation_phase(self):
        dut = self.dut
        dut.s_apb_psel.value    = 0
        dut.s_apb_penable.value = 0

    async def drive_item(self, item: ProtocolSeqItem):
        dut = self.dut
        # SETUP phase
        dut.s_apb_paddr.value   = item.addr
        dut.s_apb_pwrite.value  = int(item.wr_en)
        dut.s_apb_pwdata.value  = item.wdata if item.wr_en else 0
        dut.s_apb_pstrb.value   = item.strb  if item.wr_en else 0xF
        dut.s_apb_psel.value    = 1
        dut.s_apb_penable.value = 0
        await RisingEdge(dut.clk)

        # ACCESS phase
        dut.s_apb_penable.value = 1
        await RisingEdge(dut.clk)
        while not dut.s_apb_pready.value:
            await RisingEdge(dut.clk)

        if not item.wr_en:
            item.rdata = int(dut.s_apb_prdata.value)

        dut.s_apb_psel.value    = 0
        dut.s_apb_penable.value = 0
        await RisingEdge(dut.clk)


class ApbInputMonitor(BaseMonitor):
    async def sample_bus(self):
        dut = self.dut
        await RisingEdge(dut.clk)
        if dut.s_apb_psel.value and dut.s_apb_penable.value:
            item = ProtocolSeqItem("apb_in_mon")
            item.addr  = int(dut.s_apb_paddr.value)
            item.wr_en = bool(dut.s_apb_pwrite.value)
            item.wdata = int(dut.s_apb_pwdata.value)
            return item
        return None


class ApbOutputMonitor(BaseMonitor):
    """Monitors the APB master output bus."""
    async def sample_bus(self):
        dut = self.dut
        await RisingEdge(dut.clk)
        if hasattr(dut, 'm_apb_psel') and dut.m_apb_psel.value and dut.m_apb_penable.value:
            item = ProtocolSeqItem("apb_out_mon")
            item.addr  = int(dut.m_apb_paddr.value)
            item.wr_en = bool(dut.m_apb_pwrite.value)
            item.wdata = int(dut.m_apb_pwdata.value)
            return item
        return None


class ApbAgent(uvm_agent):
    def build_phase(self):
        self.driver  = ApbDriver.create("driver", self)
        self.monitor = ApbInputMonitor.create("monitor", self)
        self.seqr    = uvm_sequencer.create("seqr", self)

    def connect_phase(self):
        self.driver.seq_item_port.connect(self.seqr.seq_item_export)
