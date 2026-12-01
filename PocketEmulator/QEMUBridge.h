#ifndef POCKET_QEMU_BRIDGE_H
#define POCKET_QEMU_BRIDGE_H

#include <sys/types.h>

/// Starts a QEMU shared-library executable in an isolated child process.
/// Returns the child PID, or -1 on failure. The parent owns both returned file descriptors.
pid_t PEQEMUStart(const char *qemuExecutablePath,
                  int argc,
                  char *const argv[],
                  int *parentInputFD,
                  int *parentOutputFD);

/// Terminates and reaps a QEMU child process.
int PEQEMUStop(pid_t childPID);

#endif
