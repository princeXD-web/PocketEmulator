import SwiftUI

struct DesktopView: View {
    @ObservedObject var display: VNCClient
    @State private var typedText = ""

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Circle().fill(display.image == nil ? Color.orange : Color.green).frame(width: 8, height: 8)
                Text(display.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button {
                    display.connect()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Reconnect desktop")
            }

            GeometryReader { geometry in
                ZStack {
                    Color.black
                    if let image = display.image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "display")
                                .font(.system(size: 38))
                            Text("Pocket Linux desktop")
                                .font(.headline)
                            Text("Boot Pocket Linux to start the graphical session.")
                                .font(.caption)
                                .multilineTextAlignment(.center)
                        }
                        .foregroundStyle(.white.opacity(0.7))
                        .padding()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let size = display.framebufferSize
                            guard size.width > 0, size.height > 0 else { return }
                            guard let point = framebufferPoint(
                                at: value.location,
                                in: geometry.size,
                                framebuffer: size
                            ) else { return }
                            display.sendPointer(x: point.0, y: point.1, buttons: 1)
                        }
                        .onEnded { value in
                            let size = display.framebufferSize
                            guard size.width > 0, size.height > 0 else { return }
                            guard let point = framebufferPoint(
                                at: value.location,
                                in: geometry.size,
                                framebuffer: size
                            ) else { return }
                            display.sendPointer(x: point.0, y: point.1, buttons: 0)
                        }
                )
            }
            .frame(minHeight: 300, idealHeight: 440, maxHeight: 520)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 14))

            HStack(spacing: 8) {
                TextField("Type into Linux…", text: $typedText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))
                    .padding(11)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 11))
                    .onSubmit(sendText)
                Button(action: sendText) {
                    Image(systemName: "paperplane.fill")
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
                .disabled(typedText.isEmpty)
            }
            Text("Tap or drag to use the mouse. Use the text field to send keyboard input.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    /// Maps touch coordinates through SwiftUI's scaledToFit letterboxing.
    private func framebufferPoint(
        at location: CGPoint,
        in container: CGSize,
        framebuffer: CGSize
    ) -> (Int, Int)? {
        guard container.width > 0, container.height > 0,
              framebuffer.width > 0, framebuffer.height > 0 else { return nil }
        let scale = min(
            container.width / framebuffer.width,
            container.height / framebuffer.height
        )
        let rendered = CGSize(
            width: framebuffer.width * scale,
            height: framebuffer.height * scale
        )
        let origin = CGPoint(
            x: (container.width - rendered.width) / 2,
            y: (container.height - rendered.height) / 2
        )
        let x = min(max(location.x - origin.x, 0), rendered.width)
        let y = min(max(location.y - origin.y, 0), rendered.height)
        return (
            Int(x / rendered.width * framebuffer.width),
            Int(y / rendered.height * framebuffer.height)
        )
    }

    private func sendText() {
        guard !typedText.isEmpty else { return }
        display.sendText(typedText + "\n")
        typedText = ""
    }
}
