# Pocket Emulator

Pocket Emulator is a native SwiftUI iPad application that launches the QEMU ARM64 system emulator directly and boots its bundled Pocket Linux guest.

## Current implementation

- Native SwiftUI iPad interface (no web app).
- Direct QEMU shared-library launch through a small C bridge.
- ARM64 `virt` machine with TCG threaded-interpreter (TCI) execution.
- Bundled Pocket Linux kernel and Buildroot ext2 root filesystem.
- Serial console with keyboard input.
- GitHub Actions builds an unsigned IPA and Pocket Linux guest bundle.
- Successful builds update one rolling GitHub release, replacing the previous IPA asset.

Pocket Emulator does **not** use the UTM application or UTM frontend. The iOS-compatible QEMU engine is compiled from the pinned QEMU iOS port; the workflow uses an upstream TCI framework package as the prebuilt iOS runtime input and extracts only the QEMU framework dependency closure.

## Repository layout

- `PocketEmulator/`: SwiftUI application and C/QEMU bridge.
- `Vendor/QEMU/source`: pinned QEMU source submodule.
- `Vendor/QEMU/README.md`: engine version and iOS build details.
- `linux/`: Pocket Linux Buildroot overlay.
- `Scripts/`: packaging and QEMU dependency collection.
- `.github/workflows/release.yml`: Linux guest, iOS IPA and rolling release pipeline.

## Build constraints

An unsigned IPA is a build artifact, not an installable app by itself. It must be signed with a valid provisioning profile or a compatible sideloading workflow before iPadOS will install it.

The first runtime milestone is serial-console boot. A GUI framebuffer, persistent writable disk copy, snapshots and advanced input/display support remain follow-on work. TCI avoids requiring JIT but is slower than hardware-assisted virtualization.

## Build on macOS

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project PocketEmulator.xcodeproj -scheme PocketEmulator \
  -sdk iphoneos -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

The GitHub Actions workflow also downloads the Pocket Linux image and collects the QEMU iOS TCI framework dependencies before packaging the IPA.

## Releases

Each successful push to `main` updates the rolling release `pocket-latest`. The assets are `PocketEmulator.ipa` and `PocketLinux-ARM64.tar.gz`. The IPA is replaced using `gh release upload --clobber`.

## Third-party licensing

QEMU and Buildroot are separate upstream projects with their own licenses. See the pinned QEMU source submodule and the Buildroot upstream repository for complete notices and source code.
