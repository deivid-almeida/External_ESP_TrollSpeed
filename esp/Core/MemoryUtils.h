#ifndef MemoryUtils_h
#define MemoryUtils_h

#include <mach/mach.h>
#include <mach/vm_map.h>
#include <sys/sysctl.h>
#include <cstdint>
#include <cstring>
#include <string>
#include <type_traits>

extern mach_port_t g_gameTask;

extern "C" kern_return_t mach_vm_region_recurse(vm_map_t                 map,
                                                mach_vm_address_t        *address,
                                                mach_vm_size_t           *size,
                                                uint32_t                 *depth,
                                                vm_region_recurse_info_t info,
                                                mach_msg_type_number_t   *infoCnt);

inline bool isValidPtr(uint64_t addr) {
    // Faixa típica de endereços de usuário em arquiteturas ARM64/x86_64 no Darwin
    return addr >= 0x100000000ULL && addr < 0x2000000000ULL;
}

// Mantido como alias caso algum código externo ainda chame isVaildPtr
inline bool isVaildPtr(uint64_t addr) {
    return isValidPtr(addr);
}

pid_t GetGameProcesspid(const char *gameProcessName);
mach_vm_address_t GetGameModule_Base(const char *gameProcessName);
bool _read(uint64_t addr, void *buffer, size_t len);

template <typename T>
inline bool TryReadAddr(uint64_t address, T &outValue) {
    static_assert(std::is_trivially_copyable<T>::value, "T deve ser trivially copyable");
    outValue = T{};
    return _read(address, &outValue, sizeof(T));
}

template <typename T>
inline T ReadAddr(uint64_t address) {
    T value{};
    _read(address, &value, sizeof(T));
    return value;
}

#endif
