# QEMU engine

Pocket Emulator uses the QEMU system emulator directly; no UTM frontend or VM manager is included.

- QEMU fork: https://github.com/utmapp/qemu
- Source tag: `v10.0.12-utm`
- Pinned commit: `6601422e1fff2da1376faafb1e4c2c5cdb2d8003`
- Target: `qemu-aarch64-softmmu`
- iPad mode: TCG interpreter (TCI), without JIT.

The release workflow obtains the prebuilt iOS TCI QEMU shared framework and its transitive framework dependencies, then embeds only those QEMU runtime frameworks in Pocket Emulator. The app loads QEMU's exported `qemu_init`, `qemu_main_loop` and `qemu_cleanup` symbols directly.

The QEMU source is tracked as a Git submodule at `Vendor/QEMU/source`. Consult the source tree for the applicable QEMU licenses.
