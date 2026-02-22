"""
coverage.py - Functional coverage model for Protocol Converter IP.
Tracks which protocol combinations, RW directions and burst lengths
have been exercised.
"""
from pyuvm import *
from .seq_item import ProtocolSeqItem, ProtoType
import logging

log = logging.getLogger("Coverage")


class ProtocolCoverage(uvm_component):
    """Coverage collector – connects to the input monitor analysis port."""

    PROTO_PAIRS = [
        (ProtoType.AXI4, ProtoType.AHB),
        (ProtoType.AXI4, ProtoType.APB),
        (ProtoType.AXI4, ProtoType.SPI),
        (ProtoType.AXI4, ProtoType.I2C),
        (ProtoType.AXI4, ProtoType.UART),
        (ProtoType.AHB,  ProtoType.AXI4),
        (ProtoType.AHB,  ProtoType.APB),
        (ProtoType.APB,  ProtoType.AXI4),
    ]

    def build_phase(self):
        super().build_phase()
        self.analysis_export = uvm_analysis_export("ae", self)
        self.fifo            = uvm_tlm_analysis_fifo("fifo", self)
        # Coverage bins
        self.cov_pairs    = {pair: {"W": 0, "R": 0} for pair in self.PROTO_PAIRS}
        self.cov_addr_corners = {"zero": 0, "max": 0, "mid": 0}

    def connect_phase(self):
        self.analysis_export.connect(self.fifo.analysis_export)

    async def run_phase(self):
        self.raise_objection()
        while True:
            import cocotb
            if not self.fifo.empty():
                item: ProtocolSeqItem = await self.fifo.get()
                self._sample(item)
            await cocotb.triggers.Timer(1, units="ns")
        self.drop_objection()

    def _sample(self, item: ProtocolSeqItem):
        pair = (item.src_proto, item.dst_proto)
        if pair in self.cov_pairs:
            key = "W" if item.wr_en else "R"
            self.cov_pairs[pair][key] += 1

        if item.addr == 0:
            self.cov_addr_corners["zero"] += 1
        elif item.addr == 0xFFFF_FFFF:
            self.cov_addr_corners["max"] += 1
        else:
            self.cov_addr_corners["mid"] += 1

    def report_phase(self):
        log.info("=" * 60)
        log.info("FUNCTIONAL COVERAGE REPORT")
        total_bins = 0
        hit_bins   = 0
        for pair, rw in self.cov_pairs.items():
            for direction, count in rw.items():
                total_bins += 1
                hit = "HIT" if count > 0 else "MISS"
                if count > 0:
                    hit_bins += 1
                log.info(f"  {pair[0].name}→{pair[1].name} {direction}: {count:>4} hits [{hit}]")
        pct = 100 * hit_bins / total_bins if total_bins else 0
        log.info(f"Coverage: {hit_bins}/{total_bins} bins = {pct:.1f}%")
        log.info(f"Address corners: {self.cov_addr_corners}")
        log.info("=" * 60)
