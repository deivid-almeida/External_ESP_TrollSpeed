#import <cstdint>
#import <cstdlib>
#import <cstring>
#import <signal.h>
#import <spawn.h>
#import <notify.h>
#import <unistd.h>
#import <sys/wait.h>
#import "rootless.h"
#import <mach-o/dyld.h>

#import "HUDHelper.h"

extern "C" char **environ;

#define POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE 1
extern "C" int posix_spawnattr_set_persona_np(const posix_spawnattr_t* __restrict, uid_t, uint32_t);
extern "C" int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t* __restrict, uid_t);
extern "C" int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t* __restrict, uid_t);

namespace {

pid_t ReadStoredHUDPid(void) {
    NSString *pidPath = ROOT_PATH_NS(PID_PATH);
    NSError *err = nil;
    NSString *pidString = [NSString stringWithContentsOfFile:pidPath
                                                   encoding:NSUTF8StringEncoding
                                                      error:&err];
    if (err || pidString.length == 0) {
        return -1;
    }

    long parsed = strtol([pidString UTF8String], nullptr, 10);
    if (parsed <= 1 || parsed > INT32_MAX) {
        return -1;
    }
    return static_cast<pid_t>(parsed);
}

void RemovePidFileIfMatches(pid_t expectedPid) {
    NSString *pidPath = ROOT_PATH_NS(PID_PATH);
    pid_t current = ReadStoredHUDPid();
    if (current == -1 || current == expectedPid) {
        unlink([pidPath UTF8String]);
    }
}

void TerminateExistingHUDProcess(void) {
    pid_t pid = ReadStoredHUDPid();
    notify_post(NOTIFY_DESTROY_HUD);

    if (pid > 1) {
        // Dá uma janela curta para o processo encerrar via NOTIFY_DESTROY_HUD
        for (int i = 0; i < 10; ++i) {
            if (kill(pid, 0) != 0) {
                break;
            }
            usleep(20000); // 20 ms
        }

        // Garante o encerramento se ainda estiver vivo
        if (kill(pid, 0) == 0) {
            kill(pid, SIGKILL);
            waitpid(pid, nullptr, WNOHANG);
        }
    }

    RemovePidFileIfMatches(pid);
}

const char *GetCurrentExecutablePath(void) {
    static char *executablePath = nullptr;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        uint32_t size = 0;
        _NSGetExecutablePath(nullptr, &size);
        if (size > 0) {
            executablePath = static_cast<char *>(calloc(size, sizeof(char)));
            if (executablePath) {
                _NSGetExecutablePath(executablePath, &size);
            }
        }
    });
    return executablePath;
}

} // namespace

BOOL IsHUDEnabled(void) {
    pid_t pid = ReadStoredHUDPid();
    if (pid <= 1) {
        return NO;
    }
    // kill(pid, 0) == 0 significa que o processo existe e está ativo
    if (kill(pid, 0) == 0) {
        return YES;
    }
    // Processo já não existe: limpa arquivo de PID obsoleto
    RemovePidFileIfMatches(pid);
    return NO;
}

void SetHUDEnabled(BOOL isEnabled) {
    TerminateExistingHUDProcess();

    if (!isEnabled) {
        return;
    }

    const char *execPath = GetCurrentExecutablePath();
    if (!execPath || execPath[0] == '\0') {
        NSLog(@"[HUDHelper] Caminho do executável inválido");
        return;
    }

    posix_spawnattr_t attr;
    if (posix_spawnattr_init(&attr) != 0) {
        NSLog(@"[HUDHelper] posix_spawnattr_init falhou");
        return;
    }

    posix_spawnattr_set_persona_np(&attr, 99, POSIX_SPAWN_PERSONA_FLAGS_OVERRIDE);
    posix_spawnattr_set_persona_uid_np(&attr, 0);
    posix_spawnattr_set_persona_gid_np(&attr, 0);
    posix_spawnattr_setpgroup(&attr, 0);
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);

    pid_t task_pid = -1;
    const char *args[] = { execPath, "-hud", nullptr };
    int spawnErr = posix_spawn(&task_pid, execPath, nullptr, &attr, const_cast<char *const *>(args), environ);
    posix_spawnattr_destroy(&attr);

    if (spawnErr != 0) {
        NSLog(@"[HUDHelper] posix_spawn falhou: %d (%s)", spawnErr, strerror(spawnErr));
        return;
    }

    for (int i = 0; i < 15; ++i) {
        if (IsHUDEnabled()) {
            break;
        }
        usleep(20000); // 20 ms (até 300 ms)
    }
}
