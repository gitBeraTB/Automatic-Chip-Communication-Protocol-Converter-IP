"""
base_driver.py - Abstract base driver for all protocol agents.
Subclasses override `drive_item` to implement protocol-specific signalling.
"""
from pyuvm import *
from .seq_item import ProtocolSeqItem
import cocotb


class BaseDriver(uvm_driver):
    """Abstract driver. Subclasses must override `drive_item`."""

    def build_phase(self):
        super().build_phase()

    async def run_phase(self):
        self.raise_objection()
        while True:
            item: ProtocolSeqItem = await self.seq_item_port.get_next_item()
            await self.drive_item(item)
            self.seq_item_port.item_done()
        self.drop_objection()

    async def drive_item(self, item: ProtocolSeqItem):
        """Override in subclass to drive protocol-specific signals."""
        raise NotImplementedError(f"{self.__class__.__name__}.drive_item() not implemented")

    async def _wait_clk(self, n=1):
        """Wait for n rising clock edges."""
        for _ in range(n):
            await cocotb.triggers.RisingEdge(self.dut.clk)
