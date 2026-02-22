"""
basic_seq.py - Single write and single read sequences.
"""
from pyuvm import *
from uvm_base import ProtocolSeqItem, ProtoType


class BasicWriteSeq(uvm_sequence):
    """Drives a single write transaction."""

    def __init__(self, name="BasicWriteSeq",
                 addr=0x0000_1000, data=0xDEAD_BEEF,
                 src=ProtoType.AXI4, dst=ProtoType.AHB):
        super().__init__(name)
        self.addr      = addr
        self.data      = data
        self.src_proto = src
        self.dst_proto = dst

    async def body(self):
        item = ProtocolSeqItem("wr_item")
        item.addr      = self.addr
        item.wdata     = self.data
        item.wr_en     = True
        item.strb      = 0xF
        item.src_proto = self.src_proto
        item.dst_proto = self.dst_proto
        await self.start_item(item)
        await self.finish_item(item)


class BasicReadSeq(uvm_sequence):
    """Drives a single read transaction."""

    def __init__(self, name="BasicReadSeq",
                 addr=0x0000_1000,
                 src=ProtoType.AXI4, dst=ProtoType.AHB):
        super().__init__(name)
        self.addr      = addr
        self.src_proto = src
        self.dst_proto = dst

    async def body(self):
        item = ProtocolSeqItem("rd_item")
        item.addr      = self.addr
        item.wr_en     = False
        item.strb      = 0xF
        item.src_proto = self.src_proto
        item.dst_proto = self.dst_proto
        await self.start_item(item)
        await self.finish_item(item)
