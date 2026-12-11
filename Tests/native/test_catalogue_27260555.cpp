#include "../../NativeSource/27260555/pcl_anchor_catalogue_patch_15170.cpp"
static u8 dst[0x350], cube[0x350], hollow[0x350], dstslots[0x90], cubeslots[0x90];
static u8 lua[0x58], ci[0x20], func[0x58], output[0x20];
extern "C" int main() {
    wr<u64>((u64)lua+0x20,(u64)ci);wr<u64>((u64)lua+0x10,(u64)output);wr<u64>((u64)ci,(u64)func);
    const u64 args[]={(u64)dst,(u64)hollow,(u64)cube};
    for(u32 i=0;i<3;++i){wr<u64>((u64)func+16*(i+1),args[i]);wr<u8>((u64)func+16*(i+1)+8,3);}
    wr<u64>((u64)dst+0x10,12345); // DisplayName FText must remain destination-owned.
    wr<u8>((u64)hollow+0x20,2);wr<u8>((u64)hollow+0x21,2);
    wr<u64>((u64)dst+0x1b8,(u64)dstslots);wr<u32>((u64)dst+0x1c0,3);wr<u32>((u64)dst+0x1c4,3);
    wr<u64>((u64)cube+0x1b8,(u64)cubeslots);wr<u32>((u64)cube+0x1c0,3);wr<u32>((u64)cube+0x1c4,3);
    wr<u64>((u64)cube+0x50,0x12345678); // Book is now here; flags start at 0x58.
    wr<u64>((u64)cube+0xe0,0x23456789); // Blueprint moved by 16 bytes.
    for(u32 i=0x168;i<0x1b8;++i)wr<u8>((u64)dst+i,0xa5);
    wr<u64>((u64)dst+0x1c8,0x34567890); // SlotsHistory container must survive.
    wr<u64>((u64)cubeslots+0x30,11);wr<u64>((u64)cubeslots+0x60,22);
    wr<u64>((u64)cube+0x80,0x56789012); // New bending socket transform scalar bytes.
    pcl_anchor_patch_row(lua);
    if(rd<i64>((u64)output)!=1)return 1;
    if(rd<u64>((u64)dst+0x10)!=12345 || rd<u64>((u64)dst+0x50)!=0x12345678)return 2;
    if(rd<u64>((u64)dst+0xe0)!=0x23456789 || rd<u8>((u64)dst+0x58)!=0)return 3;
    if(rd<u8>((u64)dst+0x20)!=2 || rd<u8>((u64)dst+0x21)!=2 || rd<u8>((u64)dst+0x161)!=1)return 4;
    if(rd<u32>((u64)dst+0x1c0)!=2 || rd<u64>((u64)dstslots)!=11 || rd<u64>((u64)dstslots+0x30)!=22)return 5;
    for(u32 i=0x168;i<0x1b8;++i)if(rd<u8>((u64)dst+i)!=0xa5)return 6;
    if(rd<u64>((u64)dst+0x1c8)!=0x34567890)return 7;
    if(rd<u64>((u64)dst+0x80)!=0x56789012)return 8;
    return 0;
}
