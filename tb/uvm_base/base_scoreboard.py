"""
base_scoreboard.py - UVM Scoreboard for Protocol Converter IP.
Collects predicted (from driver side) and observed (from monitor side)
transactions, compares them and reports pass/fail.
"""
from pyuvm import *
from .seq_item import ProtocolSeqItem
import logging

log = logging.getLogger("Scoreboard")
log.setLevel(logging.DEBUG)


class ProtocolScoreboard(uvm_component):
    """Protocol-agnostic scoreboard with expected/observed queues."""

    def build_phase(self):
        super().build_phase()
        self.expected_q : list[ProtocolSeqItem] = []
        self.observed_q : list[ProtocolSeqItem] = []
        self.pass_count = 0
        self.fail_count = 0

        # Analysis FIFOs connected to driver monitors and output monitors
        self.input_export  = uvm_analysis_export("input_export",  self)
        self.output_export = uvm_analysis_export("output_export", self)
        self.input_fifo    = uvm_tlm_analysis_fifo("input_fifo",  self)
        self.output_fifo   = uvm_tlm_analysis_fifo("output_fifo", self)

    def connect_phase(self):
        self.input_export.connect(self.input_fifo.analysis_export)
        self.output_export.connect(self.output_fifo.analysis_export)

    async def run_phase(self):
        self.raise_objection()
        while True:
            # Pull from both FIFOs
            if not self.input_fifo.empty():
                item = await self.input_fifo.get()
                self.expected_q.append(item)
                log.debug(f"[EXPECTED] {item}")

            if not self.output_fifo.empty():
                item = await self.output_fifo.get()
                self.observed_q.append(item)
                log.debug(f"[OBSERVED] {item}")

            self._check_transactions()

            import cocotb
            await cocotb.triggers.Timer(1, units="ns")
        self.drop_objection()

    def _check_transactions(self):
        """Compare head of expected and observed queues."""
        while self.expected_q and self.observed_q:
            exp = self.expected_q.pop(0)
            obs = self.observed_q.pop(0)
            self._compare(exp, obs)

    def _compare(self, exp: ProtocolSeqItem, obs: ProtocolSeqItem):
        ok = True
        if exp.addr != obs.addr:
            log.error(f"ADDR MISMATCH: expected 0x{exp.addr:08X}, got 0x{obs.addr:08X}")
            ok = False
        if exp.wr_en and (exp.wdata & (sum(0xFF << (8*i) for i in range(4) if (exp.strb>>i)&1))) != \
                          (obs.wdata & (sum(0xFF << (8*i) for i in range(4) if (exp.strb>>i)&1))):
            log.error(f"WDATA MISMATCH: expected 0x{exp.wdata:08X}, got 0x{obs.wdata:08X} (strb=0x{exp.strb:X})")
            ok = False
        if ok:
            self.pass_count += 1
            log.info(f"PASS -> {exp}")
        else:
            self.fail_count += 1
            log.error(f"FAIL -> exp:{exp}  obs:{obs}")

    def report_phase(self):
        total = self.pass_count + self.fail_count
        log.info("=" * 60)
        log.info(f"SCOREBOARD REPORT: {self.pass_count}/{total} PASSED")
        if self.fail_count:
            log.error(f"*** {self.fail_count} FAILURES DETECTED ***")
            raise AssertionError(f"Scoreboard: {self.fail_count} failures!")
        log.info("=" * 60)
