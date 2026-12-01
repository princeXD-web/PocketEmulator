#include "QEMUBridge.h"

#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#if defined(__APPLE__)
#include <pthread/qos.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

extern char **environ;

typedef int (*QEMUInitFunction)(int, const char *const [], const char *const []);
typedef void (*QEMUMainLoopFunction)(void);
typedef void (*QEMUCleanupFunction)(void);

typedef struct {
    void *handle;
    QEMUInitFunction qemuInit;
    QEMUMainLoopFunction qemuMainLoop;
    QEMUCleanupFunction qemuCleanup;
    pthread_t thread;
    pthread_mutex_t mutex;
    pthread_cond_t condition;
    int initFinished;
    int initResult;
    int argc;
    char **argv;
} PocketQEMUState;

static PocketQEMUState *gState = NULL;
static pthread_mutex_t gStateMutex = PTHREAD_MUTEX_INITIALIZER;
static int gHasStarted = 0;

static char *copyString(const char *value) {
    size_t length = strlen(value) + 1;
    char *copy = malloc(length);
    if (copy) memcpy(copy, value, length);
    return copy;
}

static void freeArguments(char **argv, int argc) {
    if (!argv) return;
    for (int i = 0; i < argc; i++) free(argv[i]);
    free(argv);
}

static void *runQEMU(void *opaque) {
    PocketQEMUState *state = (PocketQEMUState *)opaque;
#if defined(__APPLE__)
    (void)pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0);
#endif
    int result = state->qemuInit(
        state->argc,
        (const char *const *)state->argv,
        (const char *const *)environ
    );

    pthread_mutex_lock(&state->mutex);
    state->initResult = result;
    state->initFinished = 1;
    pthread_cond_broadcast(&state->condition);
    pthread_mutex_unlock(&state->mutex);

    if (result == 0) {
        state->qemuMainLoop();
        state->qemuCleanup();
    }
    return NULL;
}

int PEQEMUStart(const char *qemuExecutablePath,
                int argc,
                char *const argv[],
                int *serialFD,
                int *monitorFD) {
    if (!qemuExecutablePath || !argv || argc < 1 || !serialFD || !monitorFD) {
        errno = EINVAL;
        return -1;
    }

    pthread_mutex_lock(&gStateMutex);
    if (gHasStarted) {
        pthread_mutex_unlock(&gStateMutex);
        errno = EALREADY;
        return -1;
    }
    gHasStarted = 1;
    pthread_mutex_unlock(&gStateMutex);

    PocketQEMUState *state = calloc(1, sizeof(*state));
    if (!state) {
        errno = ENOMEM;
        return -1;
    }

    state->handle = dlopen(qemuExecutablePath, RTLD_NOW | RTLD_LOCAL | RTLD_FIRST);
    if (!state->handle) {
        errno = ENOEXEC;
        free(state);
        return -1;
    }

    state->qemuInit = (QEMUInitFunction)dlsym(state->handle, "qemu_init");
    state->qemuMainLoop = (QEMUMainLoopFunction)dlsym(state->handle, "qemu_main_loop");
    state->qemuCleanup = (QEMUCleanupFunction)dlsym(state->handle, "qemu_cleanup");
    if (!state->qemuInit || !state->qemuMainLoop || !state->qemuCleanup) {
        errno = ENOSYS;
        dlclose(state->handle);
        free(state);
        return -1;
    }

    int serialSockets[2] = {-1, -1};
    int monitorSockets[2] = {-1, -1};
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, serialSockets) != 0 ||
        socketpair(AF_UNIX, SOCK_STREAM, 0, monitorSockets) != 0) {
        int savedError = errno;
        if (serialSockets[0] >= 0) close(serialSockets[0]);
        if (serialSockets[1] >= 0) close(serialSockets[1]);
        if (monitorSockets[0] >= 0) close(monitorSockets[0]);
        if (monitorSockets[1] >= 0) close(monitorSockets[1]);
        dlclose(state->handle);
        free(state);
        errno = savedError;
        return -1;
    }

    const int extraCount = 8;
    state->argc = argc + extraCount;
    state->argv = calloc((size_t)state->argc + 1, sizeof(char *));
    if (!state->argv) {
        close(serialSockets[0]); close(serialSockets[1]);
        close(monitorSockets[0]); close(monitorSockets[1]);
        dlclose(state->handle); free(state);
        errno = ENOMEM;
        return -1;
    }

    for (int i = 0; i < argc; i++) {
        state->argv[i] = copyString(argv[i]);
        if (!state->argv[i]) {
            freeArguments(state->argv, state->argc);
            close(serialSockets[0]); close(serialSockets[1]);
            close(monitorSockets[0]); close(monitorSockets[1]);
            dlclose(state->handle); free(state);
            errno = ENOMEM;
            return -1;
        }
    }

    char serialBackend[96];
    char monitorBackend[96];
    snprintf(serialBackend, sizeof(serialBackend), "socket,id=pocketserial,fd=%d", serialSockets[1]);
    snprintf(monitorBackend, sizeof(monitorBackend), "socket,id=pocketmonitor,fd=%d", monitorSockets[1]);

    const char *extraArgs[8] = {
        "-chardev", serialBackend,
        "-serial", "chardev:pocketserial",
        "-chardev", monitorBackend,
        "-monitor", "chardev:pocketmonitor"
    };
    for (int i = 0; i < extraCount; i++) {
        state->argv[argc + i] = copyString(extraArgs[i]);
        if (!state->argv[argc + i]) {
            freeArguments(state->argv, state->argc);
            close(serialSockets[0]); close(serialSockets[1]);
            close(monitorSockets[0]); close(monitorSockets[1]);
            dlclose(state->handle); free(state);
            errno = ENOMEM;
            return -1;
        }
    }

    pthread_mutex_init(&state->mutex, NULL);
    pthread_cond_init(&state->condition, NULL);

    int threadResult = pthread_create(&state->thread, NULL, runQEMU, state);
    if (threadResult != 0) {
        int savedError = threadResult;
        pthread_cond_destroy(&state->condition);
        pthread_mutex_destroy(&state->mutex);
        freeArguments(state->argv, state->argc);
        close(serialSockets[0]); close(serialSockets[1]);
        close(monitorSockets[0]); close(monitorSockets[1]);
        dlclose(state->handle); free(state);
        errno = savedError;
        return -1;
    }

    pthread_mutex_lock(&state->mutex);
    while (!state->initFinished) {
        pthread_cond_wait(&state->condition, &state->mutex);
    }
    int initResult = state->initResult;
    pthread_mutex_unlock(&state->mutex);

    if (initResult != 0) {
        pthread_join(state->thread, NULL);
        close(serialSockets[0]); close(serialSockets[1]);
        close(monitorSockets[0]); close(monitorSockets[1]);
        pthread_cond_destroy(&state->condition);
        pthread_mutex_destroy(&state->mutex);
        freeArguments(state->argv, state->argc);
        dlclose(state->handle);
        free(state);
        errno = EIO;
        return -1;
    }

    int flags = fcntl(serialSockets[0], F_GETFL, 0);
    if (flags >= 0) (void)fcntl(serialSockets[0], F_SETFL, flags | O_NONBLOCK);

    // QEMU owns the peer descriptors for the lifetime of its chardevs.
    *serialFD = serialSockets[0];
    *monitorFD = monitorSockets[0];

    pthread_mutex_lock(&gStateMutex);
    gState = state;
    pthread_mutex_unlock(&gStateMutex);
    return 0;
}

int PEQEMUStop(int monitorFD) {
    pthread_mutex_lock(&gStateMutex);
    PocketQEMUState *state = gState;
    pthread_mutex_unlock(&gStateMutex);

    if (!state) {
        errno = ESRCH;
        return -1;
    }

    if (monitorFD >= 0) {
        static const char quitCommand[] = "quit\n";
        (void)write(monitorFD, quitCommand, sizeof(quitCommand) - 1);
    }

    int result = pthread_join(state->thread, NULL);
    if (result != 0) {
        errno = result;
        return -1;
    }

    // QEMU's iOS TCI build is intentionally single-instance per app launch.
    // Keep the framework loaded; upstream QEMU does not promise safe reinitialization.
    return 0;
}
