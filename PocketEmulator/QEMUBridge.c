#include "QEMUBridge.h"

#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

typedef int (*QEMUMainFunction)(int, const char *const []);
typedef int (*QEMUInitFunction)(int, const char *const [], const char *const []);
typedef void (*QEMUMainLoopFunction)(void);
typedef void (*QEMUCleanupFunction)(void);

static void closeIfValid(int fd) {
    if (fd >= 0) {
        close(fd);
    }
}

pid_t PEQEMUStart(const char *qemuExecutablePath,
                  int argc,
                  char *const argv[],
                  int *parentInputFD,
                  int *parentOutputFD) {
    if (!qemuExecutablePath || !argv || argc < 1 || !parentInputFD || !parentOutputFD) {
        errno = EINVAL;
        return -1;
    }

    int inputPipe[2] = {-1, -1};
    int outputPipe[2] = {-1, -1};

    if (pipe(inputPipe) != 0 || pipe(outputPipe) != 0) {
        int savedError = errno;
        closeIfValid(inputPipe[0]);
        closeIfValid(inputPipe[1]);
        closeIfValid(outputPipe[0]);
        closeIfValid(outputPipe[1]);
        errno = savedError;
        return -1;
    }

    pid_t childPID = fork();
    if (childPID < 0) {
        int savedError = errno;
        closeIfValid(inputPipe[0]);
        closeIfValid(inputPipe[1]);
        closeIfValid(outputPipe[0]);
        closeIfValid(outputPipe[1]);
        errno = savedError;
        return -1;
    }

    if (childPID == 0) {
        // The child owns the guest's stdin/stdout console.
        closeIfValid(inputPipe[1]);
        closeIfValid(outputPipe[0]);

        if (dup2(inputPipe[0], STDIN_FILENO) < 0 ||
            dup2(outputPipe[1], STDOUT_FILENO) < 0 ||
            dup2(outputPipe[1], STDERR_FILENO) < 0) {
            dprintf(STDERR_FILENO, "Pocket Emulator: failed to connect console pipes: %s\n", strerror(errno));
            _exit(126);
        }

        closeIfValid(inputPipe[0]);
        closeIfValid(outputPipe[1]);

        // QEMU is loaded from its own embedded framework. No UTM UI or VM manager is used.
        void *handle = dlopen(qemuExecutablePath, RTLD_NOW | RTLD_LOCAL);
        if (!handle) {
            dprintf(STDERR_FILENO, "Pocket Emulator: could not load QEMU: %s\n", dlerror());
            _exit(127);
        }

        QEMUMainFunction qemuMain = (QEMUMainFunction)dlsym(handle, "main");
        if (qemuMain) {
            int result = qemuMain(argc, (const char *const *)argv);
            _exit(result);
        }

        // Also support QEMU builds that export the split initialization/main-loop API.
        QEMUInitFunction qemuInit = (QEMUInitFunction)dlsym(handle, "qemu_init");
        QEMUMainLoopFunction qemuMainLoop = (QEMUMainLoopFunction)dlsym(handle, "qemu_main_loop");
        QEMUCleanupFunction qemuCleanup = (QEMUCleanupFunction)dlsym(handle, "qemu_cleanup");

        if (qemuInit && qemuMainLoop && qemuCleanup) {
            int result = qemuInit(argc, (const char *const *)argv, (const char *const *)environ);
            if (result != 0) {
                _exit(result);
            }
            qemuMainLoop();
            qemuCleanup();
            _exit(0);
        }

        dprintf(STDERR_FILENO, "Pocket Emulator: QEMU entry points were not found in the engine framework.\n");
        _exit(127);
    }

    // The parent retains only the write end of guest stdin and read end of guest output.
    closeIfValid(inputPipe[0]);
    closeIfValid(outputPipe[1]);

    int flags = fcntl(outputPipe[0], F_GETFL, 0);
    if (flags >= 0) {
        (void)fcntl(outputPipe[0], F_SETFL, flags | O_NONBLOCK);
    }

    *parentInputFD = inputPipe[1];
    *parentOutputFD = outputPipe[0];
    return childPID;
}

int PEQEMUStop(pid_t childPID) {
    if (childPID <= 0) {
        errno = EINVAL;
        return -1;
    }

    if (kill(childPID, SIGTERM) != 0 && errno != ESRCH) {
        return -1;
    }

    int status = 0;
    while (waitpid(childPID, &status, 0) < 0) {
        if (errno != EINTR) {
            if (errno == ECHILD) {
                return 0;
            }
            return -1;
        }
    }
    return 0;
}
