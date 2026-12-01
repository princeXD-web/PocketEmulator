import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @State private var guestFiles: [URL] = []
    @State private var isImporterPresented = false
    @State private var statusMessage: String?
    @State private var isShowingStatus = false

    private let store = GuestImageStore()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    hero

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Your virtual machine", subtitle: "Dedicated guest: Pocket Linux ARM64")

                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 12) {
                                Image(systemName: "desktopcomputer")
                                    .font(.system(size: 25, weight: .semibold))
                                    .foregroundStyle(.cyan)
                                    .frame(width: 54, height: 54)
                                    .background(.cyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Pocket Linux")
                                        .font(.headline)
                                    Text("AArch64 · Buildroot guest")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text("GUEST")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .tracking(1)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(.blue.opacity(0.12), in: Capsule())
                                    .foregroundStyle(.blue)
                            }

                            Divider()

                            Label("Guest image import and local storage are available.", systemImage: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.green)

                            Label("The QEMU execution runtime is not integrated yet.", systemImage: "clock")
                                .font(.subheadline)
                                .foregroundStyle(.orange)

                            Text("This build does not claim to boot a VM yet. The next milestone is connecting the iOS QEMU runtime to this native interface.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(18)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Guest files", subtitle: "Import a Linux image or disk for the next runtime milestone")

                        Button {
                            isImporterPresented = true
                        } label: {
                            Label("Import ISO / disk image", systemImage: "square.and.arrow.down")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)

                        if guestFiles.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "externaldrive")
                                    .font(.system(size: 30))
                                    .foregroundStyle(.secondary)
                                Text("No guest files yet")
                                    .font(.headline)
                                Text("Import an .iso, .img, .qcow2 or other guest file. Files are copied into Pocket Emulator's private storage.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                            .padding(.horizontal, 20)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                        } else {
                            VStack(spacing: 0) {
                                ForEach(guestFiles, id: \.absoluteString) { file in
                                    HStack(spacing: 12) {
                                        Image(systemName: "doc.zipper")
                                            .foregroundStyle(.cyan)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(file.lastPathComponent)
                                                .font(.subheadline.weight(.medium))
                                                .lineLimit(1)
                                            Text(store.formattedSize(of: file))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.green)
                                    }
                                    .padding(.vertical, 12)
                                    if file != guestFiles.last {
                                        Divider()
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        sectionTitle("Runtime status", subtitle: "What this build can currently do")
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Circle().fill(.green).frame(width: 8, height: 8)
                                Text("QEMU guest target configured")
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Text("v0.1")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Divider()
                            Text("QEMU system target")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("qemu-system-aarch64")
                                .font(.system(.caption, design: .monospaced))
                            Text("-machine virt  -cpu cortex-a57  -m 512M")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Text("Linux guest is built for this QEMU profile. The iPad app still needs the embedded QEMU/TCI runtime and display bridge before it can start a VM locally.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(15)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding(20)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(
                isPresented: $isImporterPresented,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false,
                onCompletion: handleImport
            )
            .alert("Pocket Emulator", isPresented: $isShowingStatus) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(statusMessage ?? "")
            }
            .task {
                refreshFiles()
            }
        }
        .preferredColorScheme(.dark)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "cpu")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.cyan)
                Text("POCKET EMULATOR")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.cyan)
                Spacer()
                Text("iPad edition")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
            }

            Text("Your Linux VM.\nIn your pocket.")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .tracking(-1.2)
                .foregroundStyle(.white)

            Text("A native SwiftUI control center for the dedicated Pocket Linux virtual machine.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.22, blue: 0.34), Color(red: 0.08, green: 0.10, blue: 0.20)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 26)
        )
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.bold())
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        do {
            guard let source = try result.get().first else { return }
            let copied = try store.importFile(from: source)
            refreshFiles()
            statusMessage = "Imported \(copied.lastPathComponent). It is stored locally. VM booting will be enabled after the QEMU runtime is integrated."
        } catch {
            statusMessage = "Import failed: \(error.localizedDescription)"
        }
        isShowingStatus = true
    }

    private func refreshFiles() {
        guestFiles = store.listFiles()
    }
}
