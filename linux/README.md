# Pocket Linux guest

Pocket Linux is the dedicated ARM64 guest distribution for Pocket Emulator.

The CI workflow builds Buildroot's `qemu_aarch64_virt_defconfig` with the tracked root filesystem overlay. The release artifact contains:
- `Image`: Linux AArch64 kernel image.
- `rootfs.ext4`: root filesystem disk.
- `README.txt`: boot configuration notes.

This bundle is intended for QEMU's AArch64 `virt` machine. It is not a standalone ISO. A future Pocket Emulator runtime must attach the root filesystem as a virtual block device and boot the kernel with the matching QEMU machine configuration.

The guest is intentionally small for emulator testing. It is not a general-purpose desktop distribution yet.
