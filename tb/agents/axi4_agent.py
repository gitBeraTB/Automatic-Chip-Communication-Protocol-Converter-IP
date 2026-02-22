"""
AXI4-Lite Driver
Drives AXI4-Lite write and read transactions on the DUT slave interface.
"""
import cocotb
from cocotb.triggers import RisingEdge, Timer
from pyuvm import *
from uvm_base import BaseDriver, BaseMonitor, ProtocolSeqItem


class Axi4Driver(BaseDriver):

    def start_of_simulation_phase(self):
        dut = self.dut
        # Initialise all signals to 0
        dut.s_axi_awvalid.value = 0
        dut.s_axi_wvalid.value  = 0
        dut.s_axi_bready.value  = 0
        dut.s_axi_arvalid.value = 0
        dut.s_axi_rready.value  = 0

    async def drive_item(self, item: ProtocolSeqItem):
        dut = self.dut
        if item.wr_en:
            await self._write(dut, item)
        else:
            await self._read(dut, item)

    async def _write(self, dut, item: ProtocolSeqItem):
        # --- Write address channel ---
        dut.s_axi_awaddr.value  = item.addr
        dut.s_axi_awprot.value  = 0
        dut.s_axi_awvalid.value = 1
        dut.s_axi_wdata.value   = item.wdata
        dut.s_axi_wstrb.value   = item.strb
        dut.s_axi_wvalid.value  = 1

        # Wait for AW handshake
        while not dut.s_axi_awready.value:
            await RisingEdge(dut.clk)
        await RisingEdge(dut.clk)
        dut.s_axi_awvalid.value = 0

        # Wait for W handshake
        while not dut.s_axi_wready.value:
            await RisingEdge(dut.clk)
        await RisingEdge(dut.clk)
        dut.s_axi_wvalid.value = 0

        # Wait for B response
        dut.s_axi_bready.value = 1
        while not dut.s_axi_bvalid.value:
            await RisingEdge(dut.clk)
        await RisingEdge(dut.clk)
        dut.s_axi_bready.value = 0

    async def _read(self, dut, item: ProtocolSeqItem):
        dut.s_axi_araddr.value  = item.addr
        dut.s_axi_arprot.value  = 0
        dut.s_axi_arvalid.value = 1
        dut.s_axi_rready.value  = 1

        while not dut.s_axi_arready.value:
            await RisingEdge(dut.clk)
        await RisingEdge(dut.clk)
        dut.s_axi_arvalid.value = 0

        while not dut.s_axi_rvalid.value:
            await RisingEdge(dut.clk)
        item.rdata = int(dut.s_axi_rdata.value)
        await RisingEdge(dut.clk)
        dut.s_axi_rready.value = 0


class Axi4InputMonitor(BaseMonitor):
    """Monitors the AXI4 slave input and broadcasts observed transactions."""

    async def sample_bus(self):
        dut = self.dut
        await RisingEdge(dut.clk)

        if dut.s_axi_awvalid.value and dut.s_axi_awready.value:
            item = ProtocolSeqItem("axi4_in_mon")
            item.addr  = int(dut.s_axi_awaddr.value)
            item.wr_en = True
            return item

        if dut.s_axi_arvalid.value and dut.s_axi_arready.value:
            item = ProtocolSeqItem("axi4_in_mon")
            item.addr  = int(dut.s_axi_araddr.value)
            item.wr_en = False
            return item

        return None


class Axi4Agent(uvm_agent):
    def build_phase(self):
        self.driver  = Axi4Driver.create("driver", self)
        self.monitor = Axi4InputMonitor.create("monitor", self)
        self.seqr    = uvm_sequencer.create("seqr", self)

    def connect_phase(self):
        self.driver.seq_item_port.connect(self.seqr.seq_item_export)
