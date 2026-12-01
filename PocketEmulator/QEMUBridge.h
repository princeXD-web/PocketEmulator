#ifndef POCKET_QEMU_BRIDGE_H
#define POCKET_QEMU_BRIDGE_H

/// Starts the bundled QEMU system emulator in-process on a dedicated thread.
/// QEMU receives a serial socket and a human monitor socket automatically.
/// Returns 0 on success; otherwise returns -1 and sets errno.
int PEQEMUStart(const char *qemuExecutablePath,
                int argc,
                char *const argv[],
                int *serialFD,
                int *monitorFD);

/// Sends the QEMU monitor "quit" command and waits for its main loop to finish.
int PEQEMUStop(int monitorFD);

#endif
