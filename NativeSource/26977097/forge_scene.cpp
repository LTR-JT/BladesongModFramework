// Bleeding Edge 26977097. Relocated call sites and reflected layouts audited against exact executable.
#include <windows.h>
#include <cstdint>

using Address = std::uint64_t;
struct Vector { double x, y, z; };

template<class T> static T& at(Address p) { return *reinterpret_cast<T*>(p); }
static bool pointer(Address p) { return p >= 0x10000 && p < 0x800000000000ull; }
static constexpr Address weak_assign = 0x14995b0;
static constexpr Address object_array = 0x86698d0;

static bool bytes(Address p, const unsigned char* expected, unsigned length) {
    for (unsigned i = 0; i < length; ++i) if (at<unsigned char>(p + i) != expected[i]) return false;
    return true;
}

static Address image() {
    const auto base = reinterpret_cast<Address>(GetModuleHandleW(nullptr));
    if (!pointer(base) || at<unsigned short>(base) != 0x5A4D) return 0;
    const auto pe = base + at<unsigned>(base + 0x3C);
    if (at<unsigned>(pe) != 0x4550 || at<unsigned>(pe + 80) != 0x90bd000) return 0;
    // New ABladeMesh tang ABI: (blade, WeaponDesignDefinition*, bool).
    // Both pending-update dispatchers pass piece+0x30 and clear flag +0x311.
    static constexpr unsigned char tang[] = {0x48,0x8B,0xC4,0x44,0x88,0x40,0x18,0x48,0x89,0x48,0x08,0x55,0x53,0x56,0x57,0x41,0x54,0x41,0x55};
    static constexpr unsigned char caller[] = {0x48,0x8B,0x93,0x08,0x03,0x00,0x00,0x3C,0x01,0x48,0x8B,0xCB,0x41,0x0F,0x94,0xC0,0x48,0x83,0xC2,0x30,0xE8,0xCE,0xE5,0xFF,0xFF};
    static constexpr unsigned char weak[] = {0x40,0x53,0x48,0x83,0xEC,0x20,0x48,0x8B,0x12,0x48,0x8B,0xD9};
    return bytes(base + 0x458f5c0, tang, sizeof tang) && bytes(base + 0x4590fd9, caller, sizeof caller)
        && bytes(base + weak_assign, weak, sizeof weak) ? base : 0;
}

static bool live(Address base, Address object) {
    if (!pointer(object)) return false;
    struct Weak { unsigned index, serial; } weak{};
    reinterpret_cast<void(*)(Weak*,Address*)>(base + weak_assign)(&weak, &object);
    const Address array = base + object_array;
    const Address chunks = at<Address>(array + 0x10);
    if (!weak.serial || weak.index >= at<unsigned>(array + 0x24) || !pointer(chunks)) return false;
    const Address chunk = at<Address>(chunks + 8ull * (weak.index >> 16));
    if (!pointer(chunk)) return false;
    const Address item = chunk + 24ull * (weak.index & 0xFFFF);
    return at<Address>(item + 8) == object && !(at<unsigned>(item + 4) & 0x10200000u) && at<unsigned>(item + 0x10) == weak.serial;
}

static bool arg(void* lua, int n, Address& value) {
    if (!lua) return false;
    const auto call = at<Address>(reinterpret_cast<Address>(lua) + 0x20);
    if (!pointer(call)) return false;
    const auto function = at<Address>(call);
    if (!pointer(function)) return false;
    const auto slot = function + 16ull * n;
    if (at<unsigned char>(slot + 8) != 3) return false;
    value = at<Address>(slot);
    return true;
}
static int result(void* lua, std::int64_t value) {
    if (!lua) return 0;
    auto& top = at<Address>(reinterpret_cast<Address>(lua) + 0x10);
    if (!pointer(top)) return 0;
    at<std::int64_t>(top) = value;
    at<unsigned char>(top + 8) = 3;
    top += 16;
    return 1;
}

extern "C" __declspec(dllexport) int multiblade_probe(void* lua) {
    const auto base = image();
    static constexpr unsigned char refresh[] = {0x48,0x89,0x5C,0x24,0x08,0x48,0x89,0x6C,0x24,0x10,0x48,0x89,0x74,0x24,0x18,0x57,0x41,0x56,0x41,0x57};
    static constexpr unsigned char target[] = {0x0F,0x11,0x81,0x40,0x02,0x00,0x00,0xF2,0x0F,0x10,0x4A,0x10,0xF2,0x0F,0x11,0x89,0x50,0x02,0x00,0x00};
    return result(lua, base && bytes(base + 0x464f850, refresh, sizeof refresh)
        && bytes(base + 0x4644153, target, sizeof target) ? 1 : -2);
}

extern "C" __declspec(dllexport) int multiblade_build_tang(void* lua) {
    Address forge = 0, piece = 0;
    if (!arg(lua, 1, forge) || !arg(lua, 2, piece)) return result(lua, -1);
    const auto base = image();
    if (!base) return result(lua, -2);
    __try {
        if (!live(base, forge) || !live(base, piece) || at<Address>(forge + 0x428) != piece) return result(lua, -3);
        const auto blade = at<Address>(forge + 0x308);
        if (!live(base, blade) || at<Address>(blade + 0x308) != piece || !live(base, at<Address>(blade + 0x300)))
            return result(lua, -4);
        reinterpret_cast<void(*)(Address,Address,bool)>(base + 0x458f5c0)(blade,piece+0x30,false);
        at<unsigned char>(blade+0x311)=0xFF;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return result(lua, -6);
    }
    return result(lua, 1);
}

extern "C" __declspec(dllexport) int multiblade_refresh_abilities(void* lua) {
    Address forge = 0, ui = 0, piece = 0;
    if (!arg(lua, 1, forge) || !arg(lua, 2, ui) || !arg(lua, 3, piece)) return result(lua, -1);
    const auto base = image();
    static constexpr unsigned char refresh[] = {0x48,0x89,0x5C,0x24,0x08,0x48,0x89,0x6C,0x24,0x10,0x48,0x89,0x74,0x24,0x18,0x57,0x41,0x56,0x41,0x57};
    if (!base || !bytes(base + 0x464f850, refresh, sizeof refresh)) return result(lua, -2);
    __try {
        if (!live(base, forge) || !live(base, ui) || !live(base, piece) ||
            at<Address>(forge + 0x428) != piece || at<Address>(ui + 0x328) != forge ||
            !live(base, at<Address>(ui + 0x388))) return result(lua, -3);
        reinterpret_cast<void(*)(Address)>(base + 0x464f850)(ui);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return result(lua, -6);
    }
    return result(lua, 1);
}

extern "C" __declspec(dllexport) int multiblade_focus(void* lua) {
    Address frontend = 0, camera = 0, x = 0, y = 0, z = 0;
    if (!arg(lua, 1, frontend) || !arg(lua, 2, camera) || !arg(lua, 3, x) || !arg(lua, 4, y) || !arg(lua, 5, z))
        return result(lua, -1);
    const auto base = image();
    static constexpr unsigned char target_guard[] = {0x0F,0x11,0x81,0x40,0x02,0x00,0x00,0xF2,0x0F,0x10,0x4A,0x10,0xF2,0x0F,0x11,0x89,0x50,0x02,0x00,0x00};
    if (!base || !bytes(base + 0x4644153, target_guard, sizeof target_guard)) return result(lua, -2);
    const auto dx = static_cast<std::int64_t>(x);
    const auto dy = static_cast<std::int64_t>(y);
    const auto dz = static_cast<std::int64_t>(z);
    if (dx < -20000 || dx > 20000 || dy < -20000 || dy > 20000 || dz < -20000 || dz > 20000)
        return result(lua, -3);
    __try {
        if (!live(base, frontend) || !live(base, camera) || at<Address>(frontend + 0x2B8) != camera ||
            at<Address>(camera + 0xC8) != frontend) return result(lua, -4);
        auto& target = at<Vector>(camera + 0x240);
        if (!(target.x > -1e9 && target.x < 1e9 && target.y > -1e9 && target.y < 1e9 && target.z > -1e9 && target.z < 1e9))
            return result(lua, -5);
        target = {target.x + dx, target.y + dy, target.z + dz};
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return result(lua, -6);
    }
    return result(lua, 1);
}
