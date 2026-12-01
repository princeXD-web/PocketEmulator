# QEMU execution target

Pocket Emulator uses **QEMU system emulation**, targeting the ARM64 `virt` machine for Pocket Linux.

## Guest boot contract

- Emulator: `qemu-system-aarch64`
- Machine: `virt`
- CPU: `cortex-a57`
- RAM: 512 MiB baseline
- Kernel: Buildroot `output/images/Image`
- Root disk: Buildroot `output/images/rootfs.ext2`
- Console: `ttyAMA0`
- Root device: `/dev/vda` (virtio-blk)

CI installs QEMU and boots the generated guest headlessly before it can be packaged. This verifies the Linux kernel starts under the intended QEMU machine configuration.

## iPad runtime status

The current SwiftUI app is the native control surface and local image manager. It does **not yet embed QEMU's iOS runtime**. A real on-device VM requires the QEMU iOS/TCI build, its iOS-specific launcher and display/input bridge. QEMUKit alone is only the Swift QMP/control interface; it is not the QEMU CPU emulator or the QEMU binaries.

UTM's iOS build guide documents the required QEMU dependency sysroots and build process:
https://github.com/utmapp/UTM/blob/main/Documentation/iOSDevelopment.md

The project will not label a guest as running until the embedded QEMU runtime reports a successful VM start.
