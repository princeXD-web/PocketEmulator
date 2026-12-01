# Pocket Emulator — QEMU runtime

Pocket Emulator uses QEMU system emulation directly. UTM is not the application or VM manager in this project; the SwiftUI app loads the QEMU ARM64 system-emulator framework and calls its exported QEMU API.

## Guest boot contract

- QEMU target: `qemu-aarch64-softmmu`
- Machine: `virt`
- CPU: `cortex-a57`
- Accelerator: TCG threaded interpreter (TCI)
- RAM: 512 MiB baseline
- Kernel: Buildroot `Image`
- Root disk: Buildroot `rootfs.ext2`
- Console: `ttyAMA0`
- Root device: `/dev/vda` (virtio-blk)

## iPad execution model

iPadOS does not permit this app to spawn a normal child process for QEMU. The app therefore loads QEMU as a shared framework and runs `qemu_init`, `qemu_main_loop` and `qemu_cleanup` on a dedicated pthread, following the QEMU iOS execution model. QEMU's serial console and human monitor are connected to the app through socketpair-backed chardevs.

The TCI interpreter avoids a JIT requirement, but is slower than hardware-assisted virtualization. The initial app release exposes the serial console; graphical framebuffer integration is a subsequent milestone.

## QEMU source and runtime binary

- Source: https://github.com/utmapp/qemu
- Pinned source: `Vendor/QEMU/source`
- The iOS TCI runtime distribution supplies the prebuilt QEMU shared framework and its linked dependencies. The build script extracts only those QEMU frameworks; it does not bundle the UTM app, its Swift UI, or its VM management layer.
