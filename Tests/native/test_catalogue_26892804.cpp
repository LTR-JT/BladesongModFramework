#include "../../NativeSource/26892804/pcl_anchor_catalogue_patch_15170.cpp"
static u8 dst[0x230], cube[0x230], hollow[0x230], dstslots[0x90], cubeslots[0x90];
static u8 lua[0x60], ci[0x20], func[0x60], output[0x20];
extern "C" int main() {
    wr<u64>((u64)lua+0x20,(u64)ci);wr<u64>((u64)lua+0x10,(u64)output);wr<u64>((u64)ci,(u64)func);
    const u64 args[]={(u64)dst,(u64)hollow,(u64)cube};
    for(u32 i=0;i<3;++i){wr<u64>((u64)func+16*(i+1),args[i]);wr<u8>((u64)func+16*(i+1)+8,3);}
    wr<u64>((u64)dst+0x10,12345); // New RowName must remain destination-owned.
    wr<u8>((u64)hollow+0x28,2);wr<u8>((u64)hollow+0x29,2);
    wr<u64>((u64)dst+0x160,(u64)dstslots);wr<u32>((u64)dst+0x168,3);wr<u32>((u64)dst+0x16C,3);
    wr<u64>((u64)cube+0x160,(u64)cubeslots);wr<u32>((u64)cube+0x168,3);wr<u32>((u64)cube+0x16C,3);
    wr<u64>((u64)cube+0x58,0x12345678); // Book is now here; flags start at 0x60.
    wr<u64>((u64)cube+0x88,0x23456789); // Blueprint moved by 16 bytes.
    for(u32 i=0x110;i<0x160;++i)wr<u8>((u64)dst+i,0xA5);
    wr<u64>((u64)dst+0x170,0x34567890); // SlotsHistory container must survive.
    wr<u64>((u64)cubeslots+0x30,11);wr<u64>((u64)cubeslots+0x60,22);
    pcl_anchor_patch_row(lua);
    if(rd<i64>((u64)output)!=1)return 1;
    if(rd<u64>((u64)dst+0x10)!=12345 || rd<u64>((u64)dst+0x58)!=0x12345678)return 2;
    if(rd<u64>((u64)dst+0x88)!=0x23456789 || rd<u8>((u64)dst+0x60)!=0)return 3;
    if(rd<u8>((u64)dst+0x28)!=2 || rd<u8>((u64)dst+0x29)!=2 || rd<u8>((u64)dst+0x109)!=1)return 4;
    if(rd<u32>((u64)dst+0x168)!=2 || rd<u64>((u64)dstslots)!=11 || rd<u64>((u64)dstslots+0x30)!=22)return 5;
    for(u32 i=0x110;i<0x160;++i)if(rd<u8>((u64)dst+i)!=0xA5)return 6;
    if(rd<u64>((u64)dst+0x170)!=0x34567890)return 7;
    return 0;
}
