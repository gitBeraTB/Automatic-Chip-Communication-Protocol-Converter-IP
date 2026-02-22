"""
seq_item.py - UVM Sequence Item for Protocol Converter Testbench
Defines the base transaction object shared across all protocol agents.
"""
import random
from pyuvm import *
from enum import IntEnum, auto


class ProtoType(IntEnum):
    AXI4 = 0
    AHB  = 1
    APB  = 2
    SPI  = 3
    I2C  = 4
    UART = 5
    NONE = 6
    AUTO = 7


class ProtocolSeqItem(uvm_sequence_item):
    """Generic protocol transaction – used by all agents."""

    def __init__(self, name="ProtocolSeqItem"):
        super().__init__(name)
        self.addr      : int = 0x0000_0000
        self.wdata     : int = 0x0000_0000
        self.rdata     : int = 0x0000_0000
        self.wr_en     : bool = True
        self.strb      : int = 0xF         # 4-bit byte enables
        self.src_proto : ProtoType = ProtoType.AXI4
        self.dst_proto : ProtoType = ProtoType.AHB
        self.error     : bool = False

    def randomize(self,
                  addr_range=(0, 0xFFFF_FFFF),
                  data_range=(0, 0xFFFF_FFFF),
                  wr_weight=70):
        """Randomise all fields within given constraints."""
        self.addr  = random.randint(*addr_range)
        self.wdata = random.randint(*data_range)
        self.wr_en = random.randint(0, 99) < wr_weight
        self.strb  = random.choice([0xF, 0x3, 0xC, 0x1, 0x8])
        return self

    def clone(self):
        item           = ProtocolSeqItem(self.get_name())
        item.addr      = self.addr
        item.wdata     = self.wdata
        item.rdata     = self.rdata
        item.wr_en     = self.wr_en
        item.strb      = self.strb
        item.src_proto = self.src_proto
        item.dst_proto = self.dst_proto
        item.error     = self.error
        return item

    def __str__(self):
        direction = "WRITE" if self.wr_en else "READ"
        return (f"[{self.src_proto.name}→{self.dst_proto.name}] "
                f"{direction} addr=0x{self.addr:08X} "
                f"wdata=0x{self.wdata:08X} rdata=0x{self.rdata:08X} "
                f"strb=0x{self.strb:X} err={self.error}")
