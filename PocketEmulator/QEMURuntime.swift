import Foundation
import SwiftUI
import Darwin

@MainActor
final class QEMURuntime: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var consoleOutput = "Pocket Emulator console\nQEMU ARM64 TCI runtime · Pocket Linux\n\n"
    @Published private(set) var lastError: String?

    private var childPID: pid_t = 0
    private var guestInputFD: Int32 = -1
    private var outputSource: DispatchSourceRead?

    func bootPocketLinux() {
        guard !isRunning else { return }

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
                withExtension: "ext2",
                subdirectory: "PocketLinux"
            ) else {
                throw RuntimeError.missingResource("Pocket Linux root filesystem (rootfs.ext2)")
            }

            let qemuURL = Bundle.main.bundleURL
                .appendingPathComponent("Frameworks", isDirectory: true)
                .appendingPathComponent("qemu-aarch64-softmmu.framework", isDirectory: true)
                .appendingPathComponent("qemu-aarch64-softmmu", isDirectory: false)

            guard FileManager.default.fileExists(atPath: qemuURL.path) else {
                throw RuntimeError.missingResource("QEMU ARM64 engine framework")
            }

            let arguments = [
                "qemu-system-aarch64",
                "-machine", "virt",
                "-cpu", "cortex-a57",
                "-accel", "tcg,thread=multi",
                "-smp", "2",
                "-m", "512M",
                "-kernel", kernelURL.path,
                "-drive", "if=none,file=\(diskURL.path),format=raw,id=pocketdisk",
                "-device", "virtio-blk-device,drive=pocketdisk",
                "-append", "console=ttyAMA0 root=/dev/vda rw",
                "-display", "none",
                "-monitor", "none",
                "-serial", "stdio",
                "-no-reboot"
            ]

            var cArguments = arguments.map { strdup($0) }
            defer {
                for argument in cArguments {
                    free(argument)
                }
            }

            let argv = UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>.allocate(capacity: cArguments.count)
            defer { argv.deallocate() }
            for index in cArguments.indices {
                argv[index] = cArguments[index]
            }

            var inputFD: Int32 = -1
            var outputFD: Int32 = -1
            let process = qemuURL.path.withCString { qemuPath in
                PEQEMUStart(qemuPath, Int32(cArguments.count), argv, &inputFD, &outputFD)
            }

            guard process > 0 else {
                throw RuntimeError.launchFailed(String(cString: strerror(errno)))
            }

            childPID = process
            guestInputFD = inputFD
            isRunning = true
            lastError = nil
            appendConsole("\n[QEMU] Starting Pocket Linux…\n")

            let source = DispatchSource.makeReadSource(
                fileDescriptor: outputFD,
                queue: DispatchQueue.global(qos: .userInitiated)
            )
            source.setEventHandler { [weak self] in
                var buffer = [UInt8](repeating: 0, count: 4096)

                while true {
                    let count = read(outputFD, &buffer, buffer.count)
                    if count > 0 {
                        let text = String(decoding: buffer[0..<count], as: UTF8.self)
                        Task { @MainActor [weak self] in
                            self?.appendConsole(text)
                        }
                        continue
                    }

                    if count == 0 {
                        Task { @MainActor [weak self] in
                            self?.handleGuestExit()
                        }
                        return
                    }

                    if errno == EAGAIN || errno == EWOULDBLOCK {
                        return
                    }
                    if errno == EINTR {
                        continue
                    }

                    let message = String(cString: strerror(errno))
                    Task { @MainActor [weak self] in
                        self?.lastError = "QEMU console read failed: \(message)"
                        self?.handleGuestExit()
                    }
                    return
                }
            }
            source.setCancelHandler {
                close(outputFD)
            }
            outputSource = source
            source.resume()
        } catch {
            lastError = error.localizedDescription
            appendConsole("\n[ERROR] \(error.localizedDescription)\n")
        }
    }

    func sendCommand(_ command: String) {
        guard isRunning, guestInputFD >= 0 else { return }
        let data = Data((command + "\n").utf8)
        data.withUnsafeBytes { bytes in
            guard let baseAddress = bytes.baseAddress else { return }
            _ = write(guestInputFD, baseAddress, data.count)
        }
    }

    func stop() {
        guard childPID > 0 else { return }
        let process = childPID
        childPID = 0

        _ = PEQEMUStop(process)
        if guestInputFD >= 0 {
            close(guestInputFD)
            guestInputFD = -1
        }
        outputSource?.cancel()
        outputSource = nil
        isRunning = false
        appendConsole("\n[QEMU] Virtual machine stopped.\n")
    }

    private func handleGuestExit() {
        if guestInputFD >= 0 {
            close(guestInputFD)
            guestInputFD = -1
        }
        childPID = 0
        outputSource?.cancel()
        outputSource = nil
        isRunning = false
        appendConsole("\n[QEMU] Guest process exited.\n")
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
                return "Could not start QEMU: \(message)."
            }
        }
    }
}
