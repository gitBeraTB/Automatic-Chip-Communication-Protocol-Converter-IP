"""
base_monitor.py - Abstract monitor for all protocol agents.
Samples the bus and broadcasts observed transactions to the scoreboard.
"""
from pyuvm import *
from .seq_item import ProtocolSeqItem
import cocotb


class BaseMonitor(uvm_component):
    """Abstract monitor. Subclasses must override `sample_bus`."""

    def build_phase(self):
        super().build_phase()
        self.ap = uvm_analysis_port("ap", self)

    async def run_phase(self):
        self.raise_objection()
        while True:
            item = await self.sample_bus()
            if item is not None:
                self.ap.write(item)
        self.drop_objection()

    async def sample_bus(self) -> ProtocolSeqItem | None:
        raise NotImplementedError

    async def _wait_clk(self, n=1):
        for _ in range(n):
            await cocotb.triggers.RisingEdge(self.dut.clk)
