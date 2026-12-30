#import "MemoryUtils.h"
#include <cerrno>
#include <vector>

mach_port_t g_gameTask = MACH_PORT_NULL;

pid_t GetGameProcesspid(const char *gameProcessName) {
    if (!gameProcessName || gameProcessName[0] == '\0') {
        return -1;
    }

    size_t length = 0;
    int mib[] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    constexpr u_int mibLen = sizeof(mib) / sizeof(mib[0]);

    if (sysctl(mib, mibLen, nullptr, &length, nullptr, 0) != 0 || length == 0) {
        return -1;
    }

    std::vector<uint8_t> buffer(length);
    if (sysctl(mib, mibLen, buffer.data(), &length, nullptr, 0) != 0) {
        return -1;
    }

    const size_t count = length / sizeof(struct kinfo_proc);
    const auto *procs = reinterpret_cast<const struct kinfo_proc *>(buffer.data());

    for (size_t i = 0; i < count; ++i) {
        const char *procName = procs[i].kp_proc.p_comm;
        if (procName[0] != '\0' && std::strstr(procName, gameProcessName) != nullptr) {
            return procs[i].kp_proc.p_pid;
        }
    }

    return -1;
}

mach_vm_address_t GetGameModule_Base(const char *gameProcessName) {
    const pid_t pid = GetGameProcesspid(gameProcessName);
    if (pid <= 0) {
        return 0;
    }

    if (g_gameTask != MACH_PORT_NULL) {
        mach_port_deallocate(mach_task_self(), g_gameTask);
        g_gameTask = MACH_PORT_NULL;
    }

    const kern_return_t kret = task_for_pid(mach_task_self(), pid, &g_gameTask);
    if (kret != KERN_SUCCESS || g_gameTask == MACH_PORT_NULL) {
        g_gameTask = MACH_PORT_NULL;
        return 0;
    }

    mach_vm_address_t vmOffset = 0;
    mach_vm_size_t vmSize = 0;
    uint32_t nestingDepth = 0;
    struct vm_region_submap_info_64 submapInfo{};
    mach_msg_type_number_t infoCount = VM_REGION_SUBMAP_INFO_COUNT_64;

    const kern_return_t kr = mach_vm_region_recurse(
        g_gameTask,
        &vmOffset,
        &vmSize,
        &nestingDepth,
        reinterpret_cast<vm_region_recurse_info_t>(&submapInfo),
        &infoCount);

    if (kr == KERN_SUCCESS) {
        return vmOffset;
    }

    return 0;
}

bool _read(uint64_t addr, void *buffer, size_t len) {
    if (!buffer || len == 0 || !isValidPtr(addr) || g_gameTask == MACH_PORT_NULL) {
        return false;
    }

    vm_size_t bytesRead = 0;
    const kern_return_t kr = vm_read_overwrite(
        g_gameTask,
        static_cast<vm_address_t>(addr),
        len,
        reinterpret_cast<vm_address_t>(buffer),
        &bytesRead);

    return (kr == KERN_SUCCESS && bytesRead == len);
}
