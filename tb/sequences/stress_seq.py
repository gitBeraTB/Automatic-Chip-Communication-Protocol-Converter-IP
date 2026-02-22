"""
stress_seq.py - 500 randomised back-to-back transactions.
"""
import random
from pyuvm import *
from uvm_base import ProtocolSeqItem, ProtoType


class StressSeq(uvm_sequence):
    def __init__(self, name="StressSeq", count=500,
                 src=ProtoType.AXI4, dst=ProtoType.AHB):
        super().__init__(name)
        self.count     = count
        self.src_proto = src
        self.dst_proto = dst

    async def body(self):
        for i in range(self.count):
            item = ProtocolSeqItem(f"stress_{i}")
            item.randomize()
            item.src_proto = self.src_proto
            item.dst_proto = self.dst_proto
            await self.start_item(item)
            await self.finish_item(item)
