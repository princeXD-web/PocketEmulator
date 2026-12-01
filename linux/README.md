# Pocket Linux graphical guest

Pocket Linux is the dedicated ARM64 guest distribution for Pocket Emulator.

## Desktop stack

- X.Org modular server with the built-in modesetting driver.
- Matchbox window manager, desktop launcher and panel.
- XTerm terminal, XCalc calculator, XClock and Midnight Commander file manager.
- eudev plus evdev input for QEMU virtio keyboard and mouse devices.
- Virtio-GPU DRM framebuffer output.

## QEMU display contract

- Machine: `virt`
- Display adapter: `virtio-gpu-pci`
- Input: `virtio-keyboard-pci` and `virtio-mouse-pci`
- QEMU VNC server: loopback TCP port 5900 only
- Guest kernel: `Image`
- Root disk: `rootfs.ext4`
- Serial console: `ttyAMA0`

The iPad app connects to QEMU's local VNC server and displays the guest framebuffer in SwiftUI. Touch gestures are translated to RFB pointer events; typed text is sent as RFB key events. CI also starts QEMU with virtio GPU/input devices and checks that the loopback VNC endpoint becomes available.

The desktop is intentionally lightweight. It is an X11 desktop session, not a full GNOME/KDE distribution, and it uses software rendering unless a compatible virtual GPU acceleration path is added later.
