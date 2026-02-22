"""
corner_case_seq.py - Corner case sequence: addr=0, addr=max, partial strobe.
"""
from pyuvm import *
from uvm_base import ProtocolSeqItem, ProtoType


class CornerCaseSeq(uvm_sequence):
    """Tests address boundaries and partial byte strobes."""

    def __init__(self, name="CornerCaseSeq",
                 src=ProtoType.AXI4, dst=ProtoType.AHB):
        super().__init__(name)
        self.src_proto = src
        self.dst_proto = dst

    async def body(self):
        corners = [
            dict(addr=0x0000_0000, wdata=0xAAAA_AAAA, wr_en=True,  strb=0xF, label="zero_addr_wr"),
            dict(addr=0x0000_0000, wdata=0,            wr_en=False, strb=0xF, label="zero_addr_rd"),
            dict(addr=0xFFFF_FFFC, wdata=0xDEAD_BEEF,  wr_en=True,  strb=0xF, label="max_addr_wr"),
            dict(addr=0xFFFF_FFFC, wdata=0,            wr_en=False, strb=0xF, label="max_addr_rd"),
            dict(addr=0x0000_1000, wdata=0x0000_00AB,  wr_en=True,  strb=0x1, label="byte0_only"),
            dict(addr=0x0000_1000, wdata=0x0000_CD00,  wr_en=True,  strb=0x2, label="byte1_only"),
            dict(addr=0x0000_1000, wdata=0xEF00_0000,  wr_en=True,  strb=0x8, label="byte3_only"),
        ]
        for c in corners:
            item = ProtocolSeqItem(c["label"])
            item.addr      = c["addr"]
            item.wdata     = c["wdata"]
            item.wr_en     = c["wr_en"]
            item.strb      = c["strb"]
            item.src_proto = self.src_proto
            item.dst_proto = self.dst_proto
            await self.start_item(item)
            await self.finish_item(item)
