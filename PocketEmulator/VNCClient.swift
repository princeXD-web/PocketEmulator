import Foundation
import Combine
import CoreGraphics
import Network
import UIKit

/// Minimal RFB 3.8 client for the local QEMU VNC server.
/// Requests raw 32-bit pixels so no image codec or external library is needed.
final class VNCClient: ObservableObject {
    @Published private(set) var image: UIImage?
    @Published private(set) var status = "Waiting for Linux desktop…"
    @Published private(set) var framebufferSize = CGSize.zero

    private let queue = DispatchQueue(label: "com.princexd.pocketemulator.vnc")
    private var connection: NWConnection?
    private var input = Data()
    private var width = 0
    private var height = 0
    private var pixels = [UInt8]()
    private var connected = false
    private var retryCount = 0

    func connect() {
        retryCount = 0
        connected = false
        connection?.cancel()
        connection = nil
        input.removeAll(keepingCapacity: true)
        openConnection()
    }

    private func openConnection() {
        setStatus("Connecting to Pocket Linux display…")
        guard let port = NWEndpoint.Port(rawValue: 5900) else {
            setStatus("Invalid local display port")
            return
        }
        let client = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        connection = client
        client.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.setStatus("Negotiating display…")
                self.readExactly(12) { data in
                    guard let data else { self.fail("The display server closed the connection."); return }
                    self.negotiateVersion(data)
                }
            case .failed(let error):
                self.retryConnection("Waiting for Linux desktop… \(error.localizedDescription)")
            case .cancelled:
                break
            default:
                break
            }
        }
        client.start(queue: queue)
    }

    func disconnect() {
        retryCount = 100
        connected = false
        connection?.cancel()
        connection = nil
        setStatus("Display disconnected")
    }

    private func retryConnection(_ message: String) {
        connected = false
        connection?.cancel()
        connection = nil
        guard retryCount < 180 else {
            fail("Could not connect to the Linux desktop. Check that the guest X session started.")
            return
        }
        retryCount += 1
        setStatus(message)
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.retryCount < 180 else { return }
            self.openConnection()
        }
    }

    func sendPointer(x: Int, y: Int, buttons: UInt8) {
        guard connected, width > 0, height > 0 else { return }
        let px = UInt16(max(0, min(width - 1, x)))
        let py = UInt16(max(0, min(height - 1, y)))
        send(Data([5, buttons, UInt8(px >> 8), UInt8(px & 255), UInt8(py >> 8), UInt8(py & 255)]))
    }

    func sendText(_ text: String) {
        guard connected else { return }
        for scalar in text.unicodeScalars {
            let value = scalar.value
            let keysym: UInt32
            if value == 10 || value == 13 {
                keysym = 0xff0d
            } else if value == 8 {
                keysym = 0xff08
            } else if value >= 32 && value <= 126 {
                keysym = value
            } else {
                continue
            }
            sendKey(keysym, down: true)
            sendKey(keysym, down: false)
        }
    }

    private func sendKey(_ key: UInt32, down: Bool) {
        send(Data([4, down ? 1 : 0, 0, 0,
                   UInt8((key >> 24) & 255), UInt8((key >> 16) & 255),
                   UInt8((key >> 8) & 255), UInt8(key & 255)]))
    }

    private func negotiateVersion(_ serverVersion: Data) {
        guard String(data: serverVersion, encoding: .ascii)?.hasPrefix("RFB ") == true else {
            fail("The guest returned an invalid RFB handshake.")
            return
        }
        send(Data("RFB 003.008\n".utf8))
        readExactly(1) { [weak self] countData in
            guard let self, let countData else { self?.fail("Missing RFB security types."); return }
            let count = Int(countData[0])
            guard count > 0 else { self.fail("The VNC server rejected the connection."); return }
            self.readExactly(count) { types in
                guard let types, types.contains(1) else {
                    self.fail("The VNC server does not offer the supported local no-password mode.")
                    return
                }
                self.send(Data([1])) // SecurityTypeNone
                self.readExactly(4) { result in
                    guard let result, self.readU32(result, 0) == 0 else {
                        self.fail("VNC security negotiation failed.")
                        return
                    }
                    self.send(Data([1])) // shared desktop
                    self.readServerInit()
                }
            }
        }
    }

    private func readServerInit() {
        readExactly(24) { [weak self] header in
            guard let self, let header else { self?.fail("Missing VNC framebuffer information."); return }
            let w = Int(self.readU16(header, 0))
            let h = Int(self.readU16(header, 2))
            let nameLength = Int(self.readU32(header, 20))
            guard w > 0, h > 0, w <= 4096, h <= 4096, nameLength <= 4096 else {
                self.fail("The guest returned an unsupported framebuffer size.")
                return
            }
            self.width = w
            self.height = h
            self.pixels = [UInt8](repeating: 0, count: w * h * 4)
            DispatchQueue.main.async {
                self.framebufferSize = CGSize(width: w, height: h)
                self.status = "Linux display connected · \(w) × \(h)"
            }
            self.readExactly(nameLength) { _ in
                self.configurePixelFormat()
            }
        }
    }

    private func configurePixelFormat() {
        // 32-bit little-endian true-colour; BGRA byte layout.
        send(Data([0, 0, 0, 0, 32, 24, 0, 1,
                   0, 255, 0, 255, 0, 255, 16, 8, 0, 0, 0, 0]))
        // Raw rectangles only. This keeps the decoder small and predictable.
        send(Data([2, 0, 0, 1, 0, 0, 0, 0]))
        connected = true
        retryCount = 0
        setStatus("Linux desktop connected")
        requestUpdate(incremental: false)
        readServerMessage()
    }

    private func readServerMessage() {
        readExactly(1) { [weak self] typeData in
            guard let self, let typeData else { self?.fail("The guest display stopped responding."); return }
            switch typeData[0] {
            case 0: // FramebufferUpdate
                self.readExactly(3) { header in
                    guard let header else { self.fail("Incomplete framebuffer update."); return }
                    let count = Int(self.readU16(header, 1))
                    self.readRectangles(count) {
                        self.publishFrame()
                        self.requestUpdate(incremental: true)
                        self.readServerMessage()
                    }
                }
            case 2: // Bell
                self.readServerMessage()
            case 3: // ServerCutText
                self.readExactly(7) { header in
                    guard let header else { self.fail("Incomplete clipboard message."); return }
                    let length = Int(self.readU32(header, 3))
                    guard length <= 1_048_576 else { self.fail("Clipboard message is too large."); return }
                    self.readExactly(length) { _ in self.readServerMessage() }
                }
            default:
                self.fail("Unsupported VNC server message type \(typeData[0]).")
            }
        }
    }

    private func readRectangles(_ remaining: Int, completion: @escaping () -> Void) {
        guard remaining > 0 else { completion(); return }
        readExactly(12) { [weak self] header in
            guard let self, let header else { self?.fail("Incomplete display rectangle."); return }
            let x = Int(self.readU16(header, 0))
            let y = Int(self.readU16(header, 2))
            let w = Int(self.readU16(header, 4))
            let h = Int(self.readU16(header, 6))
            let encoding = Int32(bitPattern: self.readU32(header, 8))
            guard w > 0, h > 0, x + w <= self.width, y + h <= self.height else {
                self.fail("The guest sent an invalid display rectangle.")
                return
            }
            if encoding == 0 { // Raw
                let byteCount = w * h * 4
                self.readExactly(byteCount) { raw in
                    guard let raw else { self.fail("Incomplete framebuffer pixels."); return }
                    self.applyRaw(raw, x: x, y: y, width: w, height: h)
                    self.readRectangles(remaining - 1, completion: completion)
                }
            } else if encoding == 1 { // CopyRect
                self.readExactly(4) { source in
                    guard let source else { self.fail("Incomplete framebuffer copy."); return }
                    self.applyCopy(sourceX: Int(self.readU16(source, 0)),
                                   sourceY: Int(self.readU16(source, 2)),
                                   x: x, y: y, width: w, height: h)
                    self.readRectangles(remaining - 1, completion: completion)
                }
            } else {
                self.fail("Unsupported VNC rectangle encoding \(encoding).")
            }
        }
    }

    private func applyRaw(_ raw: Data, x: Int, y: Int, width w: Int, height h: Int) {
        let bytes = [UInt8](raw)
        for row in 0..<h {
            let sourceStart = row * w * 4
            let destinationStart = ((y + row) * width + x) * 4
            for column in 0..<w {
                let s = sourceStart + column * 4
                let d = destinationStart + column * 4
                pixels[d] = bytes[s]
                pixels[d + 1] = bytes[s + 1]
                pixels[d + 2] = bytes[s + 2]
                pixels[d + 3] = 255
            }
        }
    }

    private func applyCopy(sourceX: Int, sourceY: Int, x: Int, y: Int, width w: Int, height h: Int) {
        guard sourceX + w <= width, sourceY + h <= height else { return }
        let rowBytes = w * 4
        var copy = [UInt8](repeating: 0, count: rowBytes * h)
        for row in 0..<h {
            let source = ((sourceY + row) * width + sourceX) * 4
            copy.replaceSubrange((row * rowBytes)..<((row + 1) * rowBytes),
                                 with: pixels[source..<(source + rowBytes)])
        }
        for row in 0..<h {
            let destination = ((y + row) * width + x) * 4
            pixels.replaceSubrange(destination..<(destination + rowBytes),
                                   with: copy[(row * rowBytes)..<((row + 1) * rowBytes)])
        }
    }

    private func publishFrame() {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData),
              let cgImage = CGImage(width: width, height: height,
                                    bitsPerComponent: 8, bitsPerPixel: 32,
                                    bytesPerRow: width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)),
                                    provider: provider, decode: nil,
                                    shouldInterpolate: false, intent: .defaultIntent) else { return }
        let frame = UIImage(cgImage: cgImage)
        DispatchQueue.main.async { self.image = frame }
    }

    private func requestUpdate(incremental: Bool) {
        guard width > 0, height > 0 else { return }
        let w = UInt16(width)
        let h = UInt16(height)
        // RFB FramebufferUpdateRequest: type, incremental, x(2), y(2), width(2), height(2).
        send(Data([3, incremental ? 1 : 0, 0, 0, 0, 0,
                   UInt8(w >> 8), UInt8(w & 255),
                   UInt8(h >> 8), UInt8(h & 255)]))
    }

    private func readExactly(_ count: Int, completion: @escaping (Data?) -> Void) {
        guard count >= 0 else { completion(nil); return }
        if input.count >= count {
            let result = input.prefix(count)
            input.removeFirst(count)
            completion(Data(result))
            return
        }
        guard let connection else { completion(nil); return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: max(4096, count - input.count)) { [weak self] data, _, complete, error in
            guard let self else { completion(nil); return }
            if let data, !data.isEmpty { self.input.append(data) }
            if self.input.count >= count {
                let result = self.input.prefix(count)
                self.input.removeFirst(count)
                completion(Data(result))
            } else if complete || error != nil {
                completion(nil)
            } else {
                self.readExactly(count, completion: completion)
            }
        }
    }

    private func send(_ data: Data) {
        connection?.send(content: data, completion: .contentProcessed { [weak self] error in
            if let error { self?.fail("Display input failed: \(error.localizedDescription)") }
        })
    }

    private func readU16(_ data: Data, _ offset: Int) -> UInt16 {
        (UInt16(data[offset]) << 8) | UInt16(data[offset + 1])
    }

    private func readU32(_ data: Data, _ offset: Int) -> UInt32 {
        (UInt32(data[offset]) << 24) | (UInt32(data[offset + 1]) << 16) |
        (UInt32(data[offset + 2]) << 8) | UInt32(data[offset + 3])
    }

    private func setStatus(_ value: String) {
        DispatchQueue.main.async { self.status = value }
    }

    private func fail(_ message: String) {
        connected = false
        setStatus(message)
        DispatchQueue.main.async { self.image = nil }
    }
}
