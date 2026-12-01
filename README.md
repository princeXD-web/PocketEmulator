# Pocket Emulator

A native SwiftUI iPad application and a dedicated ARM64 Linux guest distribution.

## Current status

This repository is the native-app and guest-OS foundation. It is **not yet a working VM emulator**: the iOS app can import and retain guest images, but a QEMU execution runtime has not been integrated. The app deliberately does not pretend that an imported ISO has booted.

The CI pipeline builds:
- An unsigned iOS IPA for sideloading workflows.
- A Pocket Linux ARM64 guest bundle containing a Linux kernel and Buildroot root filesystem.

## Projects

- `PocketEmulator/`: native SwiftUI iOS app.
- `linux/`: Pocket Linux guest identity and root filesystem overlay.
- `.github/workflows/release.yml`: builds both deliverables and updates the rolling GitHub release.

## Build

The iOS app is generated with XcodeGen and built on a macOS GitHub Actions runner:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project PocketEmulator.xcodeproj -scheme PocketEmulator \
  -sdk iphoneos -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

The resulting unsigned IPA is packaged as `Payload/PocketEmulator.app`. An unsigned IPA is not directly installable on a normal iPad; it must be signed with a suitable provisioning profile or handled by a compatible sideloading workflow.

## Linux guest

CI builds Buildroot's `qemu_aarch64_virt` target and applies the Pocket Linux rootfs overlay. The release bundle contains the AArch64 kernel and root filesystem. It is a QEMU guest bundle, not a standalone bootable ISO.

## Emulator runtime roadmap

The next engineering milestone is integrating a QEMU-derived iOS runtime (TCG/TCI for devices without JIT) and wiring its lifecycle, console, display, storage and input APIs into the SwiftUI app. iPadOS does not expose Hypervisor.framework to ordinary iOS apps, and JIT-less CPU emulation is slower than hardware-assisted virtualization. See the upstream UTM engineering notes:
- https://github.com/utmapp/UTM/blob/main/Documentation/iOSDevelopment.md
- https://github.com/utmapp/UTM/blob/main/Documentation/Architecture.md

## Releases

Every successful push to `main` builds the IPA and Linux guest bundle and updates the single rolling release named **Pocket Emulator — Latest**. The IPA asset is replaced using `--clobber`; previous versions remain available in Git history, not as duplicate release assets.

## License

Project-specific source is provided under the MIT License. Buildroot and Linux retain their respective upstream licenses; see their source repositories for details.
