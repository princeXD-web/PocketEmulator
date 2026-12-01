import Foundation
import SwiftUI
import Darwin

@MainActor
final class QEMURuntime: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var hasStarted = false
    @Published private(set) var consoleOutput = "Pocket Emulator · QEMU ARM64 TCI\nPocket Linux guest console\n\n"
    @Published private(set) var lastError: String?

    private var serialFD: Int32 = -1
    private var monitorFD: Int32 = -1
    private var outputSource: DispatchSourceRead?

    func bootPocketLinux() {
        guard !hasStarted else { return }

        do {
            guard let kernelURL = Bundle.main.url(
                forResource: "Image",
                withExtension: nil,
                subdirectory: "PocketLinux"
            ) else {
                throw RuntimeError.missingResource("Pocket Linux kernel (Image)")
            }

            guard let diskURL = Bundle.main.url(
                forResource: "rootfs",
                withExtension: "ext4",
                subdirectory: "PocketLinux"
            ) else {
                throw RuntimeError.missingResource("Pocket Linux root filesystem (rootfs.ext4)")
            }

            let qemuURL = Bundle.main.bundleURL
                .appendingPathComponent("Frameworks", isDirectory: true)
                .appendingPathComponent("qemu-aarch64-softmmu.framework", isDirectory: true)
                .appendingPathComponent("qemu-aarch64-softmmu", isDirectory: false)

            guard FileManager.default.fileExists(atPath: qemuURL.path) else {
                throw RuntimeError.missingResource("QEMU ARM64 TCI framework")
            }

            let arguments = [
                "qemu-system-aarch64",
                "-machine", "virt",
                "-cpu", "cortex-a57",
                "-accel", "tcg,thread=multi",
                "-smp", "2",
                "-m", "768M",
                "-kernel", kernelURL.path,
                "-drive", "if=none,file=\(diskURL.path),format=raw,id=pocketdisk",
                "-device", "virtio-blk-device,drive=pocketdisk",
                "-device", "virtio-gpu-pci",
                "-device", "virtio-keyboard-pci",
                "-device", "virtio-mouse-pci",
                "-vnc", "127.0.0.1:0,share=force-shared",
                "-append", "console=ttyAMA0 root=/dev/vda rw rootwait",
                "-display", "none",
                "-no-reboot"
            ]

            let cArguments = arguments.map { strdup($0) }
            defer {
                for argument in cArguments { free(argument) }
            }

            let argv = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: cArguments.count)
            defer { argv.deallocate() }
            for index in cArguments.indices {
                argv[index] = cArguments[index]
            }

            var newSerialFD: Int32 = -1
            var newMonitorFD: Int32 = -1
            // QEMU's iOS TCI runtime is single-instance per app process. Mark the
            // attempt before entering QEMU so a partial initialization is never retried unsafely.
            hasStarted = true
            let result = qemuURL.path.withCString { qemuPath in
                PEQEMUStart(qemuPath, Int32(cArguments.count), argv, &newSerialFD, &newMonitorFD)
            }

            guard result == 0, newSerialFD >= 0, newMonitorFD >= 0 else {
                throw RuntimeError.launchFailed(String(cString: strerror(errno)))
            }

            serialFD = newSerialFD
            monitorFD = newMonitorFD
            isRunning = true
            lastError = nil
            appendConsole("[Pocket Emulator] QEMU started in-process using the TCI interpreter.\n")

            let fd = serialFD
            let source = DispatchSource.makeReadSource(
                fileDescriptor: fd,
                queue: DispatchQueue.global(qos: .userInitiated)
            )
            source.setEventHandler { [weak self] in
                var buffer = [UInt8](repeating: 0, count: 4096)
                while true {
                    let count = buffer.withUnsafeMutableBytes { bytes in
                        read(fd, bytes.baseAddress, bytes.count)
                    }
                    if count > 0 {
                        let text = String(decoding: buffer[0..<count], as: UTF8.self)
                        Task { @MainActor [weak self] in self?.appendConsole(text) }
                        continue
                    }
                    if count == 0 {
                        Task { @MainActor [weak self] in self?.handleGuestExit() }
                        return
                    }
                    if errno == EINTR { continue }
                    if errno == EAGAIN || errno == EWOULDBLOCK { return }
                    let message = String(cString: strerror(errno))
                    Task { @MainActor [weak self] in
                        self?.lastError = "Serial console error: \(message)"
                        self?.handleGuestExit()
                    }
                    return
                }
            }
            source.setCancelHandler { close(fd) }
            outputSource = source
            source.resume()
        } catch {
            lastError = error.localizedDescription
            appendConsole("[ERROR] \(error.localizedDescription)\n")
        }
    }

    func sendCommand(_ command: String) {
        guard isRunning, serialFD >= 0 else { return }
        let data = Data((command + "\n").utf8)
        data.withUnsafeBytes { bytes in
            guard let baseAddress = bytes.baseAddress else { return }
            _ = write(serialFD, baseAddress, data.count)
        }
    }

    func stop() {
        guard hasStarted else { return }
        isRunning = false
        outputSource?.cancel()
        outputSource = nil

        if monitorFD >= 0 {
            _ = PEQEMUStop(monitorFD)
            close(monitorFD)
            monitorFD = -1
        }
        serialFD = -1
        appendConsole("\n[Pocket Emulator] QEMU stopped. Restart the app to boot another VM.\n")
    }

    private func handleGuestExit() {
        guard isRunning else { return }
        isRunning = false
        outputSource?.cancel()
        outputSource = nil
        if monitorFD >= 0 {
            _ = PEQEMUStop(monitorFD)
            close(monitorFD)
            monitorFD = -1
        }
        serialFD = -1
        appendConsole("\n[Pocket Emulator] Guest stopped. Restart the app to boot another VM.\n")
    }

    private func appendConsole(_ text: String) {
        consoleOutput += text
        if consoleOutput.count > 60_000 {
            consoleOutput = String(consoleOutput.suffix(45_000))
        }
    }

    private enum RuntimeError: LocalizedError {
        case missingResource(String)
        case launchFailed(String)

        var errorDescription: String? {
            switch self {
            case .missingResource(let name):
                return "Missing bundled resource: \(name)."
            case .launchFailed(let message):
                return "QEMU could not initialize: \(message)."
            }
        }
    }
}
