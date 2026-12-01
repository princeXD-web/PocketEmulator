# Pocket Emulator

Pocket Emulator is a native SwiftUI iPad application running a dedicated Pocket Linux ARM64 virtual machine through the QEMU system emulator.

## Included

- Native iPad SwiftUI interface.
- QEMU ARM64 TCG interpreter runtime.
- Pocket Linux graphical desktop: X.Org, Matchbox desktop/window manager/panel, XTerm, XCalc, XClock and Midnight Commander.
- QEMU virtio GPU and virtio input devices.
- Local VNC framebuffer viewer embedded in SwiftUI, with touch pointer and text keyboard input.
- Serial console for boot diagnostics and command-line access.
- GitHub Actions pipeline for building and boot-testing the guest and packaging the iPad IPA.

## Graphics path

Linux X.Org renders to the QEMU virtio GPU. QEMU exposes the display through a loopback-only VNC server. The SwiftUI app speaks RFB 3.8, requests raw framebuffer updates and renders them as an iPad image. Pointer and keyboard events are sent back to QEMU.

The guest desktop is lightweight and uses software rendering. It is not a GNOME or KDE workstation. Graphical framebuffer output is not considered verified until the guest image has built, the X session and RFB framebuffer checks pass in CI, and the app has been tested on an iPad.

## Build and release

Push to `main` or run the workflow manually. CI builds Pocket Linux, checks the virtio graphics/input kernel options, boots the guest under QEMU, builds the native iOS app, embeds the QEMU TCI runtime and publishes a rolling release after all jobs pass.

## Limitations

- QEMU TCI is interpreted and slower than JIT or hardware-assisted virtualization.
- One QEMU VM can be started per app process; restart Pocket Emulator to boot again after stopping.
- The IPA is unsigned and must be signed using a compatible installation workflow before installing on a stock iPad.
- The initial desktop is X11/Matchbox with a focused set of applications. More desktop apps and accelerated 3D can be added later.

## Repository

- `PocketEmulator/`: SwiftUI app, QEMU bridge, VNC client and desktop view.
- `linux/rootfs-overlay/`: Pocket Linux desktop startup and configuration.
- `linux/desktop.fragment`: Linux virtio display/input kernel options.
- `.github/workflows/release.yml`: guest and iOS build pipeline.
