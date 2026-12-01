# QEMU engine

Pocket Emulator uses the QEMU system emulator directly. It does not embed or launch the UTM application.

## Pinned QEMU source

- Repository: https://github.com/utmapp/qemu
- Source tag: `v10.0.12-utm`
- Pinned commit: `6601422e1fff2da1376faafb1e4c2c5cdb2d8003`
- Target: `qemu-aarch64-softmmu`
- iPad execution mode: TCG threaded interpreter (TCI), with no JIT dependency

The source is tracked as a Git submodule at `Vendor/QEMU/source`.

## iOS runtime binary

iPadOS does not expose public Hypervisor.framework virtualization to ordinary third-party apps. Pocket Emulator therefore targets QEMU's iOS TCI build for the first local runtime.

The release workflow extracts only the QEMU ARM64 framework and its transitive dynamic-framework dependencies from the upstream QEMU iOS TCI distribution. It does **not** bundle the UTM app, UTM UI, VM manager, or UTM Swift application code. Pocket Emulator launches the QEMU framework's exported entry point directly through `QEMUBridge.c`.

The runtime source is QEMU; the iOS-host build configuration follows the publicly available QEMU iOS port. The QEMU source and its applicable GPL/LGPL license files are available through the pinned submodule.
