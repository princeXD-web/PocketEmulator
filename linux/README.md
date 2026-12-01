# Pocket Linux guest

Pocket Linux is the dedicated ARM64 guest distribution for Pocket Emulator.

CI builds Buildroot's `qemu_aarch64_virt_defconfig` with the tracked root filesystem overlay. The release artifact contains:
- `Image`: Linux AArch64 kernel image.
- `rootfs.ext2`: root filesystem disk.
- `README.txt`: boot configuration notes.

The bundle is configured for QEMU's AArch64 `virt` machine. Pocket Emulator supplies the kernel with `-kernel`, attaches the root filesystem as a virtio block device, and connects serial output to its native console.

This is a minimal console-first Linux guest, not yet a graphical desktop distribution.
