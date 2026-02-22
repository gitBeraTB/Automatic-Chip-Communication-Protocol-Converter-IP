"""
burst_seq.py - 16-beat burst sequence.
"""
import random
from pyuvm import *
from uvm_base import ProtocolSeqItem, ProtoType


class BurstSeq(uvm_sequence):
    """Drives 16 consecutive write transactions starting at base_addr."""

    def __init__(self, name="BurstSeq", base_addr=0x0000_2000,
                 src=ProtoType.AXI4, dst=ProtoType.AHB, beats=16):
        super().__init__(name)
        self.base_addr = base_addr
        self.src_proto = src
        self.dst_proto = dst
        self.beats     = beats

    async def body(self):
        for i in range(self.beats):
            item = ProtocolSeqItem(f"burst_{i}")
            item.addr      = self.base_addr + (i * 4)
            item.wdata     = random.randint(0, 0xFFFF_FFFF)
            item.wr_en     = True
            item.strb      = 0xF
            item.src_proto = self.src_proto
            item.dst_proto = self.dst_proto
            await self.start_item(item)
            await self.finish_item(item)
