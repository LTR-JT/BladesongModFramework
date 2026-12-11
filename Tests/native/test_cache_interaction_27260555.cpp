#include "../../NativeSource/27260555/pcl_local_cache_151733.cpp"
static u8 interaction[0x4E0], host[0x500], frontend[0x500];
static bool objects_live=true;
static bool fixture_live(u64 p) {
    return objects_live&&(p==(u64)interaction||p==(u64)host||p==(u64)frontend||p==0x10000||p==0x30000||p==0x40000);
}
extern "C" int main() {
    const u64 i=(u64)interaction,h=(u64)host,f=(u64)frontend;
    wr<u64>(i+0x2B8,h);wr<u64>(i+0x2C0,f);wr<u64>(h+0x2F8,f);
    // Old UObject offsets contain unrelated actor data and must be ignored.
    wr<u64>(i+0x30,0xdead);wr<u64>(i+0x38,0xbeef);wr<u64>(i+0xC0,0xbad);
    wr<u64>(i+0x348,0x10000);wr<u64>(i+0x350,0x20000);wr<u64>(i+0x358,0x30000);wr<u64>(i+0x360,0x40000);
    wr<u64>(i+0x368,0x50000); // DragLineRenderer is outside this fixed array.
    u64 lines[5]={0,0,0,0,0x1234};
    if(interaction_lines(i,h,f,lines,&fixture_live)!=1)return 1;
    if(lines[0]!=0x10000||lines[1]!=0||lines[2]!=0x30000||lines[3]!=0x40000||lines[4]!=0x1234)return 2;
    wr<u64>(i+0x2C0,0xdead);if(interaction_lines(i,h,f,lines,&fixture_live)!=-38)return 3;
    wr<u64>(i+0x2C0,f);wr<u64>(h+0x2F8,0xdead);if(interaction_lines(i,h,f,lines,&fixture_live)!=-38)return 4;
    wr<u64>(h+0x2F8,f);objects_live=false;if(interaction_lines(i,h,f,lines,&fixture_live)!=-38)return 5;
    return 0;
}
