# Pocket Emulator

Pocket Emulator is a native SwiftUI iPad application that runs the dedicated Pocket Linux ARM64 guest using the QEMU system emulator directly.

## What is included

- Native SwiftUI iPad interface (no web app).
- QEMU ARM64 system-emulation engine using the TCG interpreter (TCI) for iPadOS.
- In-process QEMU execution on a dedicated pthread; iOS does not permit launching arbitrary child processes for this workload.
- Bundled Pocket Linux kernel and ext2 root filesystem.
- Interactive serial console and QEMU monitor shutdown.
- GitHub Actions builds an unsigned IPA and the guest bundle, then updates the rolling `pocket-latest` release.

## Important runtime constraints

- The first guest target is ARM64 on QEMU's `virt` machine.
- The first UI is a serial terminal, not a graphical Linux desktop.
- TCI is an interpreter and will be slower than JIT or hardware-assisted virtualization.
- iOS QEMU is single-instance per app process; after stopping a VM, restart Pocket Emulator before booting another.
- An unsigned IPA must be signed through a compatible sideloading workflow before normal installation on a stock iPad.

## Build and release

Push to `main` or run the workflow manually. CI builds and boot-tests Pocket Linux, builds the native iOS app, embeds the QEMU TCI runtime and its required frameworks, packages `PocketEmulator.ipa`, and replaces the IPA and guest archive in the rolling GitHub release.

## Repository layout

- `PocketEmulator/`: SwiftUI app, QEMU C bridge and runtime controller.
- `linux/`: Pocket Linux guest identity and root filesystem overlay.
- `Vendor/QEMU/source`: pinned QEMU source submodule.
- `Scripts/`: QEMU framework packaging.
- `.github/workflows/release.yml`: reproducible build and release pipeline.

The QEMU framework is the only runtime component taken from the upstream iOS TCI distribution; no UTM app interface or VM manager is embedded.
