import SwiftUI

struct ContentView: View {
    @StateObject private var runtime = QEMURuntime()
    @StateObject private var display = VNCClient()
    @State private var selectedScreen = "Desktop"
    @State private var command = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero

                    HStack(spacing: 12) {
                        Image(systemName: "cpu")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.cyan)
                            .frame(width: 48, height: 48)
                            .background(.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Pocket Linux")
                                .font(.headline)
                            Text("ARM64 · Buildroot · QEMU virt")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Circle()
                            .fill(runtime.isRunning ? .green : .secondary)
                            .frame(width: 9, height: 9)
                        Text(runtime.isRunning ? "RUNNING" : "STOPPED")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(1)
                            .foregroundStyle(runtime.isRunning ? .green : .secondary)
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))

                    HStack(spacing: 12) {
                        Button {
                            runtime.bootPocketLinux()
                            display.connect()
                        } label: {
                            Label(runtime.hasStarted ? "Restart app to boot again" : "Boot Pocket Linux", systemImage: runtime.hasStarted ? "arrow.clockwise" : "play.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                        .disabled(runtime.isRunning || runtime.hasStarted)

                        Button {
                            runtime.stop()
                            display.disconnect()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.headline)
                                .frame(width: 54, height: 52)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!runtime.isRunning)
                        .accessibilityLabel("Stop virtual machine")
                    }

                    if let error = runtime.lastError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                    }

                    Picker("Screen", selection: $selectedScreen) {
                        Text("Desktop").tag("Desktop")
                        Text("Console").tag("Console")
                    }
                    .pickerStyle(.segmented)

                    if selectedScreen == "Desktop" {
                        DesktopView(display: display)
                            .padding(12)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("QEMU serial console", systemImage: "terminal")
                                    .font(.headline)
                                Spacer()
                                Text("TCI")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .tracking(1)
                                    .foregroundStyle(.cyan)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(.cyan.opacity(0.12), in: Capsule())
                            }

                            ScrollViewReader { proxy in
                                ScrollView {
                                    Text(runtime.consoleOutput)
                                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                                        .foregroundStyle(Color.green.opacity(0.95))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(14)
                                        .id("console-bottom")
                                }
                                .frame(minHeight: 300, maxHeight: 460)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 16))
                                .onChange(of: runtime.consoleOutput) { _ in
                                    proxy.scrollTo("console-bottom", anchor: .bottom)
                                }
                            }

                            HStack(spacing: 8) {
                                TextField("Enter a Linux command…", text: $command)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .font(.system(.body, design: .monospaced))
                                    .padding(12)
                                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                                    .onSubmit(sendCommand)

                                Button(action: sendCommand) {
                                    Image(systemName: "arrow.up")
                                        .font(.headline)
                                        .frame(width: 46, height: 46)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.cyan)
                                .disabled(!runtime.isRunning || command.isEmpty)
                            }
                            .disabled(!runtime.isRunning)
                        }
                    }

                    VStack(alignment: .leading, spacing: 7) {
                        Text("About this build")
                            .font(.headline)
                        Text("Pocket Emulator runs a Matchbox graphical Linux desktop through QEMU virtio graphics and a local VNC framebuffer. Use touch for pointer input and the text field for keyboard input. QEMU currently supports one VM launch per app session, so restart the app before booting again.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(18)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "cpu")
                    .font(.system(size: 18, weight: .bold))
                Text("POCKET EMULATOR")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(2)
                Spacer()
                Text("iPad edition")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
            }
            .foregroundStyle(.cyan)

            Text("Your Linux VM.\nReady when you are.")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .tracking(-1.1)
                .foregroundStyle(.white)

            Text("A native SwiftUI interface powered by the QEMU ARM64 engine.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(red: 0.03, green: 0.28, blue: 0.39), Color(red: 0.07, green: 0.10, blue: 0.19)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 25)
        )
    }

    private func sendCommand() {
        guard !command.isEmpty else { return }
        runtime.sendCommand(command)
        command = ""
    }
}
